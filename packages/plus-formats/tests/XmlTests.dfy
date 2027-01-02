module PlusXmlTests {
  import opened Plus.Xml
  import opened Std.Wrappers
  import Plain = Plus.Text

  function Read(text: string): string { match Parse(text) case Success(x) => Written(x, false) case Failure(message) => message }

  method {:test} ReadsElements() {
    var rss := "<?xml version='1.0' encoding=\"UTF-8\"?>\n<!-- news -->\n<rss version='2.0'>\n <channel>\n  <title>All &amp; more</title>\n  <item id = \"1\"><title>One</title></item>\n  <item id='2'><title><![CDATA[<Two>]]></title><g:x xmlns:g=\"u\"/></item>\n </channel>\n</rss>\n";
    var root :- expect Parse(rss);
    var channel :- expect root.Child("channel");
    var name :- expect channel.Child("title");
    expect name.Content() == "All & more" && channel.Child("link") == None && root.Content() != "";
    ReadsItems(channel.All("item"));
  }

  method ReadsItems(items: seq<Xml>)
    requires forall x <- items :: x.Element?
  {
    expect |items| == 2;
    var second := items[1];
    expect second.Attribute("id") == Some("2") && second.Attribute("no") == None;
    var title :- expect second.Child("title");
    expect title.Content() == "<Two>";
    var inside := second.Elements();
    expect |inside| == 2 && inside[1].name == "g:x";
  }

  datatype Reader = Reader(isIn: bool, found: seq<string>)

  function Enter(x: Xml, r: Reader): (Reader, bool) {
    if x.Text? then (r, false)
    else if x.name == "h2" then (r.(isIn := x.Content() == "Notes"), false)
    else if x.name == "p" && r.isIn then (r.(found := r.found + [x.Content()]), false)
    else (r, true)
  }

  // Also what is deeper, and what an element says when everything in it was seen.
  method {:test} WalksFromStartToEnd() {
    var page :- expect Parse("<body><p>a</p><h2>Notes</h2><p>b</p><div><p>c <b>d</b></p>x<i/></div><h2>More</h2><p>e</p></body>");
    expect Walk(page, Reader(false, []), Enter, (x: Xml, r: Reader) => r).found == ["b", "c d"];
    var nested := Walk(page, "", (x: Xml, so: string) => if x.Text? then (so + x.text, false) else (so + "<" + x.name + ">", x.name != "h2"), (x: Xml, so: string) => so + "</>");
    expect nested == "<body><p>a</><h2><p>b</><div><p>c <b>d</></>x<i></></><h2><p>e</></>", nested;
  }

  method {:test} ReadsTexts() {
    var cases := [
      ("<a/>", "<a/>"), ("<a></a>", "<a/>"), ("<a >x</a >", "<a>x</a>"), ("<a b='\"' c=\"'\"/>", "<a b=\"&quot;\" c=\"'\"/>"), ("<a>&#233;&#xE9;&lt;</a>", "<a>éé&lt;</a>"), ("<a>x\r\ny\rz</a>", "<a>x\ny\nz</a>"), ("<a b='x\n\ty'/>", "<a b=\"x  y\"/>"),
      ("<!DOCTYPE html><a><!-- no --><?pi no?>x</a>", "<a>x</a>"), ("\U{FEFF}<a/>", "<a/>")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, cases[i].0 + " => " + got; }
  }

  method {:test} SaysWhatIsWrong() {
    var cases := [
      ("", "line 1: expected an element"), ("<a>", "line 1: an element is not closed"), ("<a>\n<b></a>", "line 2: expected </b>"), ("<a b=1/>", "line 1: a value needs quotes"), ("<a b/>", "line 1: an attribute is name=\"value\""), ("<a b='1' b='2'/>", "line 1: b is there twice"),
      ("<a>&nbsp;</a>", "line 1: only &lt; &gt; &amp; &quot; &apos; and numbers as &#233; are known; a & is written &amp;"), ("<a>&#0;</a>", "line 1: there is no character with this number"), ("<a/><b/>", "line 1: expected the end: there is one element around all others"), ("<a>\U{1}</a>", "line 1: a character that XML does not have"),
      ("<!DOCTYPE a [<!ENTITY b SYSTEM \"file:///etc/passwd\">]><a>&b;</a>", "line 1: a <!DOCTYPE that declares something is not read: that is how XML reaches files and fills memory")];
    for i := 0 to |cases| { var got := Read(cases[i].0); expect got == cases[i].1, cases[i].0 + " => " + got; }
    var deep := "<a>";
    for i := 0 to 10 { deep := deep + deep; }
    expect Read(deep) == "line 1: elements are in each other too often", Read(deep);
  }

  method {:test} Writes() {
    var x := Element("a", [("href", "/?a=1&b=\"2\"\n")], [Text("one < two"), Element("br"), Element("p", [], [Text("\r")])]);
    var text :- expect Write(x);
    expect text == "<a href=\"/?a=1&amp;b=&quot;2&quot;&#10;\">one &lt; two<br/><p>&#13;</p></a>", text;
    expect Parse(text) == Success(x);
    var document :- expect Document(x);
    expect Parse(document) == Success(x);
    expect Write(Element("div", [], [Element("p"), Element("br"), Element("BR")]), true) == Success("<div><p></p><br/><BR/></div>");
  }

  // No text can say these, so nothing is written.
  method {:test} RefusesNamesThatAreNone() {
    var many := Element("a", seq(251, i requires 0 <= i < 251 => (['a' + (i / 26) as char, 'a' + (i % 26) as char], "")));
    var deep := Element("a");
    for i := 0 to 500 { deep := Element("a", [], [deep]); }
    var fits := Element("a");
    for i := 0 to 499 { fits := Element("a", [], [fits]); }
    var cases := [
      (Element("a b"), "the name a b is not possible"), (Element("a><script>"), "the name a><script> is not possible"), (Element(""), "the name  is not possible"), (Element("a", [("on click", "")]), "the name on click is not possible"),
      (Element("a", [("b", "1"), ("b", "2")]), "an attribute is there twice"), (Element("a", [("b", "\0")]), "a value has a character that XML does not have"), (Element("a", [], [Text("\U{1}")]), "a text has a character that XML does not have"),
      (many, "an element has more than 250 attributes"), (deep, "elements are in each other too often")];
    for i := 0 to |cases| { expect Write(cases[i].0) == Failure(cases[i].1), cases[i].1; }
    expect Write(many.(attributes := many.attributes[..250])).Success? && Write(fits).Success?;
    // What a page would read as something else.
    var script := Element("script", [], [Text("if (a < b) f()")]);
    expect Write(script).Success? && Write(script, true) == Failure("a page has no way to write <, >, & or \\r in a <script>");
    expect Write(Element("script", [], [Text("a = 1;\r\nb = 2;")]), true).Failure?;
    expect Write(Element("style", [], [Text("p { color: red }")]), true) == Success("<style>p { color: red }</style>");
    expect Write(Element("br", [], [Text("a")]), true) == Failure("nothing can be in a <br> of a page") && Write(Element("br", [], [Text("a")])).Success?;
  }

  // A browser leaves out the first line end of a <pre> and a <textarea>.
  method {:test} KeepsFirstLinesOfPages() {
    var x := Element("div", [], [Element("textarea", [], [Text("\nx")]), Element("PRE", [], [Text("\n\n"), Element("b", [], [Text("\ny")])]), Element("pre", [], [Text("z\n")]), Element("p", [], [Text("\n")])]);
    expect Write(x, true) == Success("<div><textarea>\n\nx</textarea><PRE>\n\n\n<b>\ny</b></PRE><pre>z\n</pre><p>\n</p></div>");
    var written :- expect Write(x);
    expect Parse(written) == Success(x);
    expect Write(Element("pre", [], [Text(""), Text("\nx")]), true) == Success("<pre>\n\nx</pre>") && Write(Element("pre", [], [Text(""), Text("x\n")]), true) == Success("<pre>x\n</pre>");
  }

  method {:test} KnowsLinesAndCharactersOfRemarks() {
    expect Parse("<a>\r<b></a>") == Failure("line 2: expected </b>") && Parse("<a>\r\n\n\r<b></a>") == Failure("line 4: expected </b>");
    expect Parse("<a><!--\0--></a>") == Failure("line 1: a comment has a character that XML does not have") && Parse("<a><?p \U{B}?></a>") == Failure("line 1: a <? ?> has a character that XML does not have");
    expect Parse("<a><!-- \U{1F600}\t --><?p \r?></a>").Success?;
  }

  method {:test} TakesLongTexts() {
    var parts := ["<a>", "<a/>", "x", "&amp;", " ", "<!-- a -->", "<", "]", "<a b='1' ", "\r"];
    for i := 0 to |parts| {
      var many := Plain.Join(seq(100_000, _ => parts[i]), "");
      var got := Parse("<a>" + many + "</a>");
      expect got.Success? || Plain.StartsWith(got.error, "line "), parts[i];
      if got.Success? { var text :- expect Write(got.value); expect Parse(text) == got; }
      var also := Parse(many);
      expect also.Failure?;
    }
  }
}
