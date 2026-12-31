// Plus.Markdown: CommonMark (https://commonmark.org) with tables and ~~struck~~ text, as a value and as HTML that no text can break out of.
module Plus.Markdown {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Marks = MarkdownText
  import Lines = MarkdownBlocks
  import Spans = MarkdownInline
  import Html = MarkdownHtml
  import Xml

  type Block = Marks.Block
  type Inline = Marks.Inline
  type Side = Marks.Side

  // Any text is Markdown, so nothing can fail.
  function Parse(text: string): seq<Block> {
    var (blocks, references) := Lines.Read(text);
    Spans.ReadAll(blocks, Spans.Usable(references, Spans.MostOf(text)))
  }

  // For a page. HTML in the text is shown and not used, and links go to http, https, mailto, tel or a place without a scheme: see the lemma Safe.
  function ToHtml(text: string): string { Html.Write(Html.Tree(Parse(text))) }

  // The same as a tree, to change it before it is written with HtmlOf.
  function Tree(text: string): seq<Xml.Xml> { Html.Tree(Parse(text)) }

  // Failure("the name a b is not possible"): see Xml.Write.
  function HtmlOf(tree: seq<Xml.Xml>): Result<string, string> { Html.WriteChecked(tree) }

  // The words without any marks.
  function Words(inside: seq<Inline>): string { Marks.Words(inside) }

  // All headings, also those in quotes and lists, for a table of contents.
  function Headings(blocks: seq<Block>): seq<(nat, string)> { Marks.Headings(blocks) }

  // Whatever the text is: reading the HTML gives exactly the tree, so no text became a tag or an attribute, and the tree has only elements and addresses that do nothing.
  lemma Safe(text: string)
    requires |Xml.Written(Xml.Element("div", [], Tree(text)), true)| < 0x7FFF_FFF0
    ensures Xml.Written(Xml.Element("div", [], Tree(text)), true) == "<div>" + ToHtml(text) + "</div>"
    ensures Xml.Parse("<div>" + ToHtml(text) + "</div>") == Success(Xml.Element("div", [], Tree(text)))
    ensures forall x <- Tree(text) :: Html.IsSafe(x)
  { Html.Safe(Parse(text)); }
}
