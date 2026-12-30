// Plus.PageRules: what a browser does by itself with fields, forms and links. Plus.PageScreen does the same without one.
module Plus.PageRules {
  import opened Std.Wrappers
  import opened Seen
  import Format
  import Parse
  import Text

  // From this element outwards, the first one that is it.
  function Outwards(root: Seen, path: Path, isIt: Seen -> bool): Option<Path>
    decreases |path|
  {
    if isIt(At(root, path)) then Some(path) else if path == [] then None else Outwards(root, path[..|path| - 1], isIt)
  }

  predicate IsForm(node: Seen) { node.Element? && node.name == "form" }
  predicate IsAnchor(node: Seen) { node.Element? && node.name == "a" && node.Has("href") }
  function KindOf(node: Seen): string { if node.Element? && node.name == "input" then node.Attribute("type").GetOr("text") else "" }

  // A button that sends its form.
  predicate Submits(node: Seen) {
    node.Element? && ((node.name == "button" && node.Attribute("type").GetOr("submit") == "submit") || KindOf(node) in ["submit", "image"])
  }

  // A click there gives it the keys.
  predicate TakesFocus(node: Seen) {
    node.Element? && !node.IsOff() && (node.name in ["button", "input", "select", "textarea", "summary"] || IsAnchor(node) || node.Has("tabindex") || node.Has("contenteditable"))
  }

  // Enter in it sends the form. A form without a button is only sent from a line of text, and only when it has no other one.
  predicate IsLine(node: Seen) { KindOf(node) in ["text", "search", "url", "tel", "email", "password", "number"] }
  predicate SendsWithEnter(node: Seen) { IsLine(node) || IsTickBox(node) }

  // Fields that have no letters to write one by one: they tell of the whole value at once.
  predicate IsPicked(node: Seen) { KindOf(node) in ["color", "date", "time", "datetime-local", "month", "range", "week"] }

  // What a field takes of this text.
  function Taken(node: Seen, text: string): string {
    match node.Attribute("maxlength")
    case None => text
    case Some(most) => (match Parse.Nat(most) case Success(n) => if |text| > n then text[..n] else text case Failure(_) => text)
  }

  // Why nobody can write this there.
  function CannotWrite(node: Seen, text: string): Option<string> {
    if !IsForText(node) then Some("takes no letters")
    else if node.Has("readonly") then Some("is there to read only")
    else if KindOf(node) == "file" then Some("takes a file, which these tests do not have")
    else if KindOf(node) == "number" && exists c <- text :: c !in "0123456789+-.eE" then Some("takes only a number")
    else None
  }

  // ---------------------------------------------------------------- what stops a form

  // `OnlyBrowser`: there is a rule for it that is not here.
  datatype Fit = Fits | DoesNot | OnlyBrowser

  function FitOf(form: Seen, path: Path): Fit {
    var node := At(form, path);
    if !IsField(node) || IsOffAt(form, path) || KindOf(node) in ["submit", "button", "reset", "image", "hidden"] || (node.Has("readonly") && IsForText(node)) then Fits
    else if IsTickBox(node) then
      if !node.Has("required") || node.isTicked || (Role(node) == "radio" && IsOneTicked(form, node.Attribute("name"))) then Fits else DoesNot
    else if node.value == "" then (if node.Has("required") then DoesNot else Fits)
    else if node.Has("pattern") || node.Has("minlength") || KindOf(node) == "url" || (KindOf(node) == "email" && node.Has("multiple")) then OnlyBrowser
    else if KindOf(node) == "email" then (if IsEmail(node.value) then Fits else DoesNot)
    else if KindOf(node) == "number" then NumberFit(node)
    else if IsPicked(node) && (node.Has("min") || node.Has("max") || node.Has("step")) then OnlyBrowser
    else Fits
  }

  predicate IsOneTicked(form: Seen, name: Option<string>) {
    name.Some? && AllPaths(form, (node: Seen) => Role(node) == "radio" && node.Element? && node.isTicked && node.Attribute("name") == name) != []
  }

  // Whole numbers, with their limits.
  function NumberFit(node: Seen): Fit
    requires node.Element?
  {
    if node.Has("step") then OnlyBrowser
    else match Parse.Int(node.value)
      case Failure(_) => if '.' in node.value && !('e' in node.value || 'E' in node.value) then DoesNot else OnlyBrowser
      case Success(n) =>
        match (Limit(node, "min"), Limit(node, "max"))
        case (Success(least), Success(most)) => if n < least.GetOr(n) || n > most.GetOr(n) then DoesNot else Fits
        case _ => OnlyBrowser
  }

  function Limit(node: Seen, name: string): Result<Option<int>, ()> {
    match node.Attribute(name)
    case None => Success(None)
    case Some(text) => (match Parse.Int(text) case Success(n) => Success(Some(n)) case Failure(_) => Failure(()))
  }

  // As browsers see it: https://html.spec.whatwg.org/multipage/input.html#valid-e-mail-address
  predicate IsEmail(text: string) {
    match Text.Find(text, "@")
    case None => false
    case Some(at) =>
      var before, parts := text[..at], Text.Split(text[at + 1..], '.');
      before != "" && (forall c <- before :: IsPlain(c) || c in ".!#$%&'*+/=?^_`{|}~-")
      && (forall part <- parts :: 0 < |part| <= 63 && IsPlain(part[0]) && IsPlain(part[|part| - 1]) && forall c <- part :: IsPlain(c) || c == '-')
  }
  predicate IsPlain(c: char) { '0' <= c <= '9' || 'A' <= c <= 'Z' || 'a' <= c <= 'z' }

  // The first field that stops the form, or why that is not known here.
  function Stops(form: Seen, fields: seq<Path>): Result<Option<Path>, string>
    decreases |fields|
  {
    if fields == [] then Success(None)
    else match FitOf(form, fields[0])
      case Fits => Stops(form, fields[1..])
      case DoesNot => Success(Some(fields[0]))
      case OnlyBrowser => Failure("only a browser knows whether " + Naming(form, fields[0]) + " takes " + "\"" + Shortly(At(form, fields[0]).value) + "\"")
  }
}
