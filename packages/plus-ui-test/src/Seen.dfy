// Plus.Seen: what a page shows, as a tree, and how to find something there as people do. Plus.PageTest uses it with a browser and without one, so what
// "Add" means is said once.
module Plus.Seen {
  import opened Std.Wrappers
  import Format
  import Text

  datatype Seen =
    | Letters(text: string)
    // `value` is what is in a field. `isVisible` is only known in a browser; without one everything counts as visible. `hasFocus`: it gets the keys.
    | Element(name: string, attributes: seq<(string, string)>, value: string, isTicked: bool, isVisible: bool, hasFocus: bool, children: seq<Seen>)
  {
    function Attribute(which: string): Option<string> { if Letters? then None else Lookup(attributes, which) }
    // The computed value of this property of CSS, in a browser and for a check that names it in its `styles`. It comes as an attribute "computed color":
    // no attribute of a page has a space in its name.
    function Style(property: string): Option<string> { Attribute("computed " + property) }
    predicate Has(which: string) { Attribute(which).Some? }
    function Child(i: nat): Seen { if Element? && i < |children| then children[i] else this }
    predicate IsOff() { Has("disabled") }
  }

  // From an element to one inside of it: the number of a child, and so on.
  type Path = seq<nat>

  function Lookup(all: seq<(string, string)>, name: string): Option<string> {
    if all == [] then None else if all[0].0 == name then Some(all[0].1) else Lookup(all[1..], name)
  }

  predicate IsPath(root: Seen, path: Path) {
    path == [] || (root.Element? && path[0] < |root.children| && IsPath(root.children[path[0]], path[1..]))
  }

  function At(root: Seen, path: Path): Seen
    decreases |path|
  {
    if path == [] then root else At(root.Child(path[0]), path[1..])
  }

  // ---------------------------------------------------------------- words

  // What can be read, with one space between the words, and one between the elements.
  function Words(node: Seen): string { Text.Join(Text.Words(AllLetters(node, " ")), " ") }

  // The same without one between the elements: in "Hello <b>Ana</b>!" nobody sees a space before the "!".
  function Together(node: Seen): string { Text.Join(Text.Words(AllLetters(node, "")), " ") }

  function AllLetters(node: Seen, between: string): string
    decreases node, 0
  {
    match node
    case Letters(text) => text
    case Element(_, _, _, _, isVisible, _, children) => if isVisible then LettersOf(children, between) else ""
  }

  function LettersOf(nodes: seq<Seen>, between: string): string
    decreases nodes, 0
  {
    if nodes == [] then "" else AllLetters(nodes[0], between) + between + LettersOf(nodes[1..], between)
  }

  predicate Reads(node: Seen, text: string) { Words(node) == text || Together(node) == text }

  // The text is there, and not as a part of longer words or numbers: "1 left" is not in "11 left".
  predicate Says(node: Seen, text: string) { IsIn(text, Words(node), 0) || IsIn(text, Together(node), 0) }

  predicate IsIn(part: string, all: string, i: nat)
    requires i <= |all|
    decreases |all| - i
  {
    match Text.Find(all, part, i)
    case None => false
    case Some(at) =>
      var end := at + |part|;
      || (part != "" && (at == 0 || !IsWordy(part[0]) || !IsWordy(all[at - 1])) && (end >= |all| || !IsWordy(part[|part| - 1]) || !IsWordy(all[end])))
      || (i <= at < |all| && IsIn(part, all, at + 1))
  }

  // Letters of other alphabets as well.
  predicate IsWordy(c: char) { '0' <= c <= '9' || 'A' <= c <= 'Z' || 'a' <= c <= 'z' || c > '\U{bf}' }

  // ---------------------------------------------------------------- what an element is

  // What people who hear a page are told that it is: ARIA's role. "" when it is nothing special.
  function Role(node: Seen): string {
    if node.Letters? then ""
    else match node.Attribute("role")
      case Some(role) => role
      case None =>
        match node.name
        case "a" => if node.Has("href") then "link" else ""
        case "button" => "button" case "summary" => "button"
        case "h1" => "heading" case "h2" => "heading" case "h3" => "heading" case "h4" => "heading" case "h5" => "heading" case "h6" => "heading"
        case "ul" => "list" case "ol" => "list" case "li" => "listitem"
        case "table" => "table" case "tr" => "row" case "td" => "cell" case "th" => "columnheader"
        case "textarea" => "textbox"
        case "select" => if node.Has("multiple") then "listbox" else "combobox"
        case "option" => "option" case "form" => "form" case "img" => "img" case "nav" => "navigation" case "main" => "main" case "dialog" => "dialog"
        case "header" => "banner" case "footer" => "contentinfo" case "progress" => "progressbar" case "p" => "paragraph" case "article" => "article"
        case "input" => InputRole(node.Attribute("type").GetOr("text"))
        case _ => ""
  }

  function InputRole(kind: string): string {
    match kind
    case "checkbox" => "checkbox" case "radio" => "radio" case "range" => "slider" case "number" => "spinbutton" case "search" => "searchbox"
    case "button" => "button" case "submit" => "button" case "reset" => "button" case "image" => "button" case _ => "textbox"
  }

  predicate IsField(node: Seen) { node.Element? && node.name in ["input", "select", "textarea"] }
  predicate IsTickBox(node: Seen) { IsField(node) && Role(node) in ["checkbox", "radio"] }
  // Something that takes letters.
  predicate IsForText(node: Seen) { node.Element? && (node.name == "textarea" || (node.name == "input" && Role(node) !in ["checkbox", "radio", "button"])) }
  // A click on something inside of it is a click on it.
  predicate IsForClicks(node: Seen) { Role(node) in ["button", "link"] }

  // ---------------------------------------------------------------- finding

  // Something on the page: "Add", "#total", and within what it is, and which role it has, when that is not enough.
  // `isArea`: not the thing itself, but the part of the page where it is, see AreaOf.
  datatype What = What(name: string, within: Option<What> := None, role: string := "", isArea: bool := false)
  {
    function Inside(name: string): What { this.(within := Some(match within case Some(it) => it.Inside(name) case None => What(name))) }

    function Describe(): string {
      (if role == "" then "" else role + " ") + "\"" + name + "\"" + match within case Some(it) => " inside " + it.Describe() case None => ""
    }
  }

  // Its label, its words, its hint, its title, its name in a form; "#x" is an id or a data-testid.
  predicate IsCalled(root: Seen, path: Path, name: string) {
    var it := At(root, path);
    && it.Element?
    && if |name| > 1 && name[0] == '#' then it.Attribute("id") == Some(name[1..]) || it.Attribute("data-testid") == Some(name[1..])
       else
         || (exists which <- ["aria-label", "placeholder", "title", "alt", "name"] :: it.Attribute(which) == Some(name))
         || (IsField(it) && LabelOf(root, path) == name)
         || (it.name == "input" && Role(it) == "button" && it.value == name)
         || Reads(it, name)
  }

  // The words of the label of a field: the one around it, or the one that is for its id.
  function LabelOf(root: Seen, path: Path): string {
    match LabelAround(root, path)
    case Some(tag) => Words(At(root, tag))
    case None =>
      match At(root, path).Attribute("id")
      case Some(id) => (match FirstPath(root, (node: Seen) => node.Element? && node.name == "label" && node.Attribute("for") == Some(id)) case Some(tag) => Words(At(root, tag)) case None => "")
      case None => ""
  }

  function LabelAround(root: Seen, path: Path): Option<Path>
    decreases |path|
  {
    if path == [] then None
    else
      var up := path[..|path| - 1];
      var it := At(root, up);
      if it.Element? && it.name == "label" then Some(up) else LabelAround(root, up)
  }

  function FirstPath(root: Seen, isIt: Seen -> bool): Option<Path> {
    var all := AllPaths(root, isIt);
    if all == [] then None else Some(all[0])
  }

  // All elements like this, in the order of the page.
  function AllPaths(root: Seen, isIt: Seen -> bool): (all: seq<Path>)
    ensures forall path <- all :: IsPath(root, path) && isIt(At(root, path))
    decreases root, 1, 0
  {
    if root.Letters? then []
    else (if isIt(root) then [[]] else []) + PathsIn(root, isIt, 0)
  }

  function PathsIn(root: Seen, isIt: Seen -> bool, i: nat): (all: seq<Path>)
    requires root.Element? && i <= |root.children|
    ensures forall path <- all :: IsPath(root, path) && isIt(At(root, path))
    decreases root, 0, |root.children| - i
  {
    if i == |root.children| then []
    else
      var inside := AllPaths(root.children[i], isIt);
      seq(|inside|, k requires 0 <= k < |inside| => [i as nat] + inside[k]) + PathsIn(root, isIt, i + 1)
  }

  predicate IsWithin(path: Path, around: Path) { |around| < |path| && path[..|around|] == around }

  // All that `what` can mean. The innermost ones, and of those that people can see, if there are any.
  function Called(root: Seen, what: What): seq<Path>
    decreases what, 0
  {
    var all := Where(AllPaths(root, (node: Seen) => true), (path: Path) => IsCalled(root, path, what.name) && (what.role == "" || Role(At(root, path)) == what.role));
    var here := match what.within
      case None => all
      case Some(around) => var areas := Areas(root, around); Where(all, (path: Path) => exists area <- areas :: IsWithin(path, area));
    var inner := Where(here, (path: Path) => !exists other <- here :: IsWithin(other, path));
    var seen := Where(inner, (path: Path) => IsShown(root, path));
    OnePerMeaning(root, if seen == [] then inner else seen)
  }

  // Where to look for something inside of `around`: in it when it is called so by a label or an id, and otherwise in the list item, the row, the card,
  // the section or the form where its words are.
  function Areas(root: Seen, around: What): seq<Path>
    decreases around, 1
  {
    var places := Called(root, around);
    var found := if places != [] || around.role != "" then places
      else
        var sayIt := AllPaths(root, (node: Seen) => node.Element? && Says(node, around.name));
        Where(sayIt, (path: Path) => !exists other <- sayIt :: IsWithin(other, path));
    Distinct(Mapped(found, (path: Path) => AreaOf(root, path)))
  }

  function AreaOf(root: Seen, path: Path): Path
    decreases |path|
  {
    if path == [] || IsArea(At(root, path)) then path else AreaOf(root, path[..|path| - 1])
  }

  predicate IsArea(node: Seen) {
    node.Element? && (node.name in ["li", "tr", "article", "section", "form", "fieldset", "dialog", "nav", "aside", "table", "header", "footer", "details"]
                      || node.Attribute("role") in [Some("group"), Some("region"), Some("listitem"), Some("row"), Some("dialog"), Some("tabpanel")]
                      || (node.children != [] && (node.Has("aria-label") || node.Has("id") || node.Has("data-testid"))))
  }

  // The first of those that mean the same: the words of a label, and its field.
  function OnePerMeaning(root: Seen, all: seq<Path>): seq<Path>
    decreases |all|
  {
    if all == [] then []
    else [all[0]] + OnePerMeaning(root, Where(all[1..], (path: Path) => Meant(root, path) != Meant(root, all[0])))
  }

  // The words of a button are the button, and those of a label are the field that it is for.
  function Meant(root: Seen, path: Path): Path {
    match LabelFor(root, path)
    case Some(field) => field
    case None => Lifted(root, path, path)
  }

  function Lifted(root: Seen, path: Path, otherwise: Path): Path
    decreases |path|
  {
    if IsForClicks(At(root, path)) then path else if path == [] then otherwise else Lifted(root, path[..|path| - 1], otherwise)
  }

  function LabelFor(root: Seen, path: Path): Option<Path> {
    if IsField(At(root, path)) then None
    else
      var tag := if At(root, path).Element? && At(root, path).name == "label" then Some(path) else LabelAround(root, path);
      match tag
      case None => None
      case Some(tag) =>
        match At(root, tag).Attribute("for")
        case Some(id) => FirstPath(root, (node: Seen) => node.Attribute("id") == Some(id))
        case None => (match FirstPath(At(root, tag), IsField) case Some(more) => Some(tag + more) case None => None)
  }

  predicate IsShown(root: Seen, path: Path) { At(root, path).Element? && At(root, path).isVisible }

  // It, or something around it, does not take anything from people now.
  predicate IsOffAt(root: Seen, path: Path)
    decreases |path|
  {
    (At(root, path).IsOff() && At(root, path).name in ["button", "input", "select", "textarea", "fieldset", "option"]) || (path != [] && IsOffAt(root, path[..|path| - 1]))
  }

  // The one that `what` means, or what is wrong with it.
  function Find(root: Seen, what: What): Result<Path, string> {
    var all := if what.isArea then Areas(root, what) else Called(root, what);
    if |all| == 1 then Success(all[0])
    else if all == [] then
      Failure("there is no " + what.Describe() + (match what.within case Some(around) => (if Called(root, around) == [] then ", because there is no " + around.Describe() else "") case None => "")
        + ". There is: " + Inventory(root))
    else Failure("there are " + Format.Nat(|all|) + " of " + what.Describe() + ": " + Text.Join(Mapped(FirstOf(all, 5), (path: Path) => Place(root, path)), "; ")
      + ". Say which one with .Inside(\"...\") or .Role(\"...\")")
  }

  // ---------------------------------------------------------------- for people

  function Name(root: Seen, path: Path): string {
    var it := At(root, path);
    if it.Has("aria-label") then it.Attribute("aria-label").value
    else if IsField(it) && LabelOf(root, path) != "" then LabelOf(root, path)
    else if it.Has("placeholder") then it.Attribute("placeholder").value
    else if Words(it) != "" then Words(it)
    else if it.Has("title") then it.Attribute("title").value
    else if it.Has("alt") then it.Attribute("alt").value
    else if it.Has("id") then "#" + it.Attribute("id").value
    else it.Attribute("name").GetOr("")
  }

  function Naming(root: Seen, path: Path): string {
    var it := At(root, path);
    var role := Role(it);
    (if role == "" && it.Element? then it.name else role) + " \"" + Shortly(Name(root, path)) + "\""
  }

  // An element, and in what it is.
  function Place(root: Seen, path: Path): string { Naming(root, path) + Around(root, path, Name(root, path)) }

  function Around(root: Seen, path: Path, name: string): string
    decreases |path|
  {
    if |path| <= 1 then ""
    else
      var up := path[..|path| - 1];
      if Role(At(root, up)) in ["", "main"] || Name(root, up) in ["", name] then Around(root, up, name) else " in " + Naming(root, up)
  }

  // Everything that has a role and a name, but not what is only around others: at most 30 things.
  function Inventory(root: Seen): string {
    var all := AllPaths(root, (node: Seen) => node.Element? && node.isVisible && (IsForClicks(node) || IsField(node) || Role(node) in ["heading", "alert", "status", "img", "cell", "paragraph"] || IsText(node)));
    var inner := Where(all, (path: Path) => !exists other <- all :: IsWithin(path, other) && Role(At(root, other)) != "");
    if inner == [] then "nothing"
    else Text.Join(Mapped(FirstOf(inner, 30), (path: Path) => Naming(root, path) + (if At(root, path).IsOff() then " (off)" else "")), ", ") + if |inner| > 30 then ", ..." else ""
  }

  // It has letters of its own.
  predicate IsText(node: Seen) { node.Element? && exists child <- node.children :: child.Letters? && Text.Trim(child.text) != "" }

  function Shortly(text: string): string { if |text| <= 60 then text else text[..60] + "..." }

  // ---------------------------------------------------------------- lists

  function Where<T>(all: seq<T>, isIt: T -> bool): (some: seq<T>)
    ensures forall one <- some :: one in all && isIt(one)
    ensures |some| <= |all|
  {
    if all == [] then [] else (if isIt(all[0]) then [all[0]] else []) + Where(all[1..], isIt)
  }

  function Mapped<A, B>(all: seq<A>, f: A -> B): seq<B> { seq(|all|, i requires 0 <= i < |all| => f(all[i])) }

  function Distinct<T(==)>(all: seq<T>): seq<T> {
    if all == [] then [] else (if all[0] in all[1..] then [] else [all[0]]) + Distinct(all[1..])
  }

  // Which element it is when all are counted from 0, in the order of the page.
  function NumberOf(root: Seen, path: Path): nat
    decreases |path|
  {
    if path == [] || root.Letters? || path[0] >= |root.children| then 0
    else 1 + CountAll(root.children[..path[0]]) + NumberOf(root.children[path[0]], path[1..])
  }

  function CountAll(nodes: seq<Seen>): nat
    decreases nodes
  {
    if nodes == [] then 0
    else (match nodes[0] case Letters(_) => 0 case Element(_, _, _, _, _, _, children) => 1 + CountAll(children)) + CountAll(nodes[1..])
  }

  function FirstOf<T>(all: seq<T>, n: nat): seq<T> { if |all| <= n then all else all[..n] }
}
