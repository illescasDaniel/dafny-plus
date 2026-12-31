module PlusXmlTests {
  import opened Plus.Xml
  import opened Std.Wrappers

  function Read(text: string): string { match Parse(text) case Success(x) => Write(x) case Failure(message) => message }

  method {:test} ReadsElements() {
    var rss := "<?xml version='1.0' encoding=\"UTF-8\"?>\n<!-- news -->\n<rss version='2.0'>\n <channel>\n  <title>All &amp; more</title>\n  <item id = \"1\"><title>One</title></item>\n  <item id='2'><title><![CDATA[<Two>]]></title><g:x xmlns:g=\"u\"/></item>\n </channel>\n</rss>\n";
    var root :- expect Parse(rss);
    var channel :- expect root.Child("channel");
    var items := channel.All("item");
    expect |items| == 2 && items[1].Attribute("id") == Some("2") && items[1].Attribute("no") == None;
    var title :- expect items[1].Child("title");
    expect title.Content() == "<Two>" && |items[1].Elements()| == 2 && items[1].Elements()[1].name == "g:x";
    expect channel.Child("title").value.Content() == "All & more" && channel.Child("link") == None && root.Content() != "";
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
    expect Write(x) == "<a href=\"/?a=1&amp;b=&quot;2&quot;&#10;\">one &lt; two<br/><p>&#13;</p></a>", Write(x);
    expect Parse(Write(x)) == Success(x);
    expect Parse(Document(x)) == Success(x);
    expect Write(Element("div", [], [Element("p"), Element("br")]), true) == "<div><p></p><br/></div>";
  }
}
