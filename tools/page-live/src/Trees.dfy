// Pages that a number makes, one after the other: each is what the browser has to show after the change from the one before.
module LiveTrees {
  import opened Plus.Ui
  import H = Plus.Html
  import Plus.Sort
  import Plus.Text

  function Next(seed: nat): nat { (seed * 48271 + 11) % 2147483647 }

  function {:tailrecursion} After(seed: nat, steps: nat): nat decreases steps { if steps == 0 then seed else After(Next(seed), steps - 1) }

  // Numbers for one place: 0 .. most.
  function Pick(seed: nat, place: nat, most: nat): nat
    requires most > 0
  {
    (After(seed * 131 + place * 7919 + 1, 3) / 64) % most
  }

  const Names := ["div", "p", "ul", "span", "section"]
  const Words := ["", "one", "two & three", "<b>", "\U{1F600} smile", "caf\U{e9}"]

  function Tree(seed: nat, place: nat, depth: nat): H.Node<Do>
    decreases depth, 1
  {
    var kind := Pick(seed, place, 10);
    if depth == 0 || kind < 3 then H.Text(Words[Pick(seed, place + 1, |Words|)])
    else
      var children := Children(seed, place * 11 + 5, depth, Pick(seed, place + 2, 6), kind >= 7);
      H.Tag(if kind == 5 then "input" else Names[Pick(seed, place + 3, |Names|)], "", Attributes(seed, place, kind == 5), [], if kind == 5 then [] else children)
  }

  // With keys, in another order each time, or without.
  function Children(seed: nat, place: nat, depth: nat, count: nat, hasKeys: bool): seq<H.Node<Do>>
    requires depth > 0
    decreases depth, 0
  {
    if hasKeys then
      var keys: seq<nat> := Sort.Distinct<nat>(seq<nat>(count + 3, i requires 0 <= i => Pick(seed, place + i, 12)));
      seq(|keys|, i requires 0 <= i < |keys| =>
        H.Tag("li", "k" + Str(keys[i]), Attributes(seed, place + keys[i], false), [], [Tree(seed / 2, place + keys[i], depth - 1)]))
    else seq(count, i requires 0 <= i => Tree(seed / (1 + i % 3), place + i, depth - 1))
  }

  function Attributes(seed: nat, place: nat, isInput: bool): seq<H.Attribute> {
    var kind := Pick(seed, place + 4, 8);
    (if kind % 2 == 1 then [H.Attribute("class", "c" + Str(Pick(seed, place + 5, 3)))] else [])
    + (if kind >= 4 then [H.Style("data-look", Style(Pick(seed, place + 6, 3)))] else [])
    + (if kind in {2, 3, 6} then [H.Attribute("title", Words[Pick(seed, place + 7, |Words|)])] else [])
    + (if kind in {1, 6} then [H.Flag("hidden", kind == 1)] else [])
    + (if isInput then [H.Property("value", "v" + Str(Pick(seed, place + 8, 4)))] else [])
  }

  // Values that look as if they could swallow what comes after them: half of them have an address, and most have brackets and quotes only.
  const Begins := ["", "", "", "(", "url(", "url(", "URL(", "src(", "/* url("]
  const Few := ["(", ")", "[", "]", "'", "\"", " ", "a"]
  const Many := Few + ["url(", "/", "*", ",", "@x", "!", "#", "--", "u", "rl(", "red"]
  // For url(a')') and its like.
  const Fewest := [")", "'", "a'", "')"]

  // `count` pieces, each from the next random number.
  function Sum(pieces: seq<string>, seed: nat, count: nat): string
    requires pieces != []
    decreases count
  {
    if count == 0 then "" else pieces[(seed / 4096) % |pieces|] + Sum(pieces, Next(seed), count - 1)
  }

  function ValueOf(i: nat): string {
    var seed := After(i + 1, 5);
    Sum(Begins, seed, 1) + Sum(if i % 4 == 0 then Many else if i % 4 == 1 then Few else Fewest, After(seed, 2), 1 + (Next(seed) / 4096) % 6)
  }

  function Style(i: nat): string { "\U{01}{margin:" + Str(i) + "px}" }

  // As LiveExterns.js says it of what it finds in the page.
  function Said(node: H.Node<Do>): string
    decreases node, 1
  {
    match node
    case Text(text) => "'" + text + "'"
    case Tag(name, _, attributes, _, children) => name + "{" + Text.Join(Sort.Sorted(SaidOf(attributes), Sort.Texts()), ";") + "}[" + All(children) + "]"
  }

  function All(nodes: seq<H.Node<Do>>): string {
    if nodes == [] then "" else Said(nodes[0]) + All(nodes[1..])
  }

  function SaidOf(attributes: seq<H.Attribute>): seq<string> {
    if attributes == [] then []
    else (match attributes[0]
          case Flag(name, on) => if on then [name] else []
          case Style(name, text) => [name + "=" + text]
          case _ => [attributes[0].name + "=" + attributes[0].value]) + SaidOf(attributes[1..])
  }
}
