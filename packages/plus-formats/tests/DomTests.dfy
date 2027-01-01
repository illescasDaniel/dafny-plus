module PlusDomTests {
  import opened Plus.Dom
  import opened Std.Wrappers
  import N = Plus.HtmlNames
  import Selectors = Plus.Selectors
  import Plus.Format
  import Plain = Plus.Text
  import X = Plus.Xml

  // The table of names is a tree that a script writes: each name has a number of its own.
  method {:test} KnowsTheNames() {
    var names := [
      ("a", N.A), ("abbr", N.Abbr), ("address", N.Address), ("applet", N.Applet), ("area", N.Area), ("article", N.Article), ("aside", N.Aside), ("audio", N.Audio),
      ("b", N.B), ("base", N.Base), ("basefont", N.Basefont), ("bdi", N.Bdi), ("bdo", N.Bdo), ("bgsound", N.Bgsound), ("big", N.Big), ("blockquote", N.Blockquote),
      ("body", N.Body), ("br", N.Br), ("button", N.Button), ("caption", N.Caption), ("center", N.Center), ("cite", N.Cite), ("code", N.Code), ("col", N.Col),
      ("colgroup", N.Colgroup), ("data", N.Data), ("datalist", N.Datalist), ("dd", N.Dd), ("del", N.Del), ("details", N.Details), ("dfn", N.Dfn), ("dialog", N.Dialog),
      ("dir", N.Dir), ("div", N.Div), ("dl", N.Dl), ("dt", N.Dt), ("em", N.Em), ("embed", N.Embed), ("fieldset", N.Fieldset), ("figcaption", N.Figcaption),
      ("figure", N.Figure), ("font", N.Font), ("footer", N.Footer), ("form", N.Form), ("frame", N.Frame), ("frameset", N.Frameset), ("h1", N.H1), ("h2", N.H2),
      ("h3", N.H3), ("h4", N.H4), ("h5", N.H5), ("h6", N.H6), ("head", N.Head), ("header", N.Header), ("hgroup", N.Hgroup), ("hr", N.Hr), ("html", N.Html), ("i", N.I),
      ("iframe", N.Iframe), ("image", N.Image), ("img", N.Img), ("input", N.Input), ("ins", N.Ins), ("kbd", N.Kbd), ("keygen", N.Keygen), ("legend", N.Legend),
      ("li", N.Li), ("link", N.Link), ("listing", N.Listing), ("main", N.Main), ("map", N.Map), ("mark", N.Mark), ("marquee", N.Marquee), ("math", N.Math),
      ("menu", N.Menu), ("meta", N.Meta), ("nav", N.Nav), ("nobr", N.Nobr), ("noembed", N.Noembed), ("noframes", N.Noframes), ("noscript", N.Noscript),
      ("object", N.Object), ("ol", N.Ol), ("optgroup", N.Optgroup), ("option", N.OptionTag), ("p", N.P), ("param", N.Param), ("plaintext", N.Plaintext), ("pre", N.Pre),
      ("q", N.Q), ("rb", N.Rb), ("rp", N.Rp), ("rt", N.Rt), ("rtc", N.Rtc), ("ruby", N.Ruby), ("s", N.S), ("samp", N.Samp), ("script", N.Script), ("search", N.Search),
      ("section", N.Section), ("select", N.Select), ("small", N.Small), ("source", N.SourceTag), ("span", N.Span), ("strike", N.Strike), ("strong", N.Strong),
      ("style", N.Style), ("sub", N.Sub), ("summary", N.Summary), ("sup", N.Sup), ("svg", N.Svg), ("table", N.Table), ("tbody", N.Tbody), ("td", N.Td),
      ("template", N.Template), ("textarea", N.Textarea), ("tfoot", N.Tfoot), ("th", N.Th), ("thead", N.Thead), ("time", N.Time), ("title", N.Title), ("tr", N.Tr),
      ("track", N.Track), ("tt", N.Tt), ("u", N.U), ("ul", N.Ul), ("var", N.Var), ("video", N.Video), ("wbr", N.Wbr), ("xmp", N.Xmp)];
    for i := 0 to |names| {
      var got := N.TagOf(names[i].0);
      expect got == names[i].1, names[i].0;
    }
    for i := 1 to |names| { expect names[i].1 != names[i - 1].1; }
    var others := ["", "x", "dive", "di", "DIV", "h7", "h", "x-div", "-a", "a-", "di v", "\0p", "tablee", "blockquotes12"];
    for i := 0 to |others| { for k := 0 to |names| { expect N.TagOf(others[i]) != names[k].1, others[i] + " is " + names[k].0; } }
  }

  // The second text is what parse5, the reader of jsdom and many tools, writes for the first. Only an empty line at the start of a <pre> gets one more here, so that it is read again.
  method {:test} ReadsAsBrowsersDo() {
    var cases := [
      ("one", "<html><head></head><body>one</body></html>"), ("<p>one<p>two", "<html><head></head><body><p>one</p><p>two</p></body></html>"),
      ("<ul><li>1<li>2<ul><li>3</ul><li>4</ul>", "<html><head></head><body><ul><li>1</li><li>2<ul><li>3</li></ul></li><li>4</li></ul></body></html>"),
      ("<dl><dt>a<dd>b<dt>c</dl>", "<html><head></head><body><dl><dt>a</dt><dd>b</dd><dt>c</dt></dl></body></html>"), ("<b>1<p>2</b>3</p>", "<html><head></head><body><b>1</b><p><b>2</b>3</p></body></html>"),
      ("<b><i>1</b>2</i>3", "<html><head></head><body><b><i>1</i></b><i>2</i>3</body></html>"), ("<a href=1>x<a href=2>y", "<html><head></head><body><a href=\"1\">x</a><a href=\"2\">y</a></body></html>"),
      ("<p>1<b>2<i>3<u>4</p>5", "<html><head></head><body><p>1<b>2<i>3<u>4</u></i></b></p><b><i><u>5</u></i></b></body></html>"),
      ("<table><tr><td>1<td>2<tr><td>3</table>", "<html><head></head><body><table><tbody><tr><td>1</td><td>2</td></tr><tr><td>3</td></tr></tbody></table></body></html>"),
      ("<table>lost<tr><td>1</table>", "<html><head></head><body>lost<table><tbody><tr><td>1</td></tr></tbody></table></body></html>"),
      ("<table><b>lost<tr><td>1</b></table>x", "<html><head></head><body><b>lost</b><table><tbody><tr><td>1</td></tr></tbody></table><b>x</b></body></html>"),
      ("<table><td>1<table><td>2</table></table>", "<html><head></head><body><table><tbody><tr><td>1<table><tbody><tr><td>2</td></tr></tbody></table></td></tr></tbody></table></body></html>"),
      ("<table><caption>c<tr><th>1</table>", "<html><head></head><body><table><caption>c</caption><tbody><tr><th>1</th></tr></tbody></table></body></html>"),
      ("<select><option>1<option>2<optgroup><option>3</select>", "<html><head></head><body><select><option>1</option><option>2</option><optgroup><option>3</option></optgroup></select></body></html>"),
      ("<select><b>1</b><option>2</select>", "<html><head></head><body><select>1<option>2</option></select></body></html>"), ("<h1>1<h2>2</h1>3", "<html><head></head><body><h1>1</h1><h2>2</h2>3</body></html>"),
      ("</p>", "<html><head></head><body></body></html>"), ("</br>", "<html><head></head><body><br></body></html>"), ("</div>x</span>", "<html><head></head><body>x</body></html>"),
      ("<br/><hr/><img/>x", "<html><head></head><body><br><hr><img>x</body></html>"), ("<div/>x", "<html><head></head><body><div>x</div></body></html>"),
      ("<button>1<button>2", "<html><head></head><body><button>1</button><button>2</button></body></html>"), ("<form><form>x</form>y</form>", "<html><head></head><body><form>x</form>y</body></html>"),
      ("<pre>\n\n1</pre>", "<html><head></head><body><pre>\n\n1</pre></body></html>"), ("<textarea>\n<b>&amp;</b></textarea>", "<html><head></head><body><textarea>&lt;b&gt;&amp;&lt;/b&gt;</textarea></body></html>"),
      ("<script>if (a < b && c) { x('</' + 'p>') }</script>", "<html><head><script>if (a < b && c) { x('</' + 'p>') }</script></head><body></body></html>"),
      ("<style>a > b {}</style>", "<html><head><style>a > b {}</style></head><body></body></html>"), ("<!-- no --><p><!--> --> x", "<html><head></head><body><p> --&gt; x</p></body></html>"),
      ("<!doctype html><p>x", "<html><head></head><body><p>x</p></body></html>"), ("<image src=x>", "<html><head></head><body><img src=\"x\"></body></html>"),
      ("a &amp; b &lt; &eacute; &copy &notit; &notin; &#233; &#xE9; &#128; &#0; &#x110000; &nope; &", "<html><head></head><body>a &amp; b &lt; é © ¬it; ∉ é é € � � &amp;nope; &amp;</body></html>"),
      ("<a title='&lt;&copy=1&copy;'>", "<html><head></head><body><a title=\"&lt;&amp;copy=1©\"></a></body></html>"),
      ("<p class=a class=b ID=c title = \"x y\" checked>", "<html><head></head><body><p class=\"a\" id=\"c\" title=\"x y\" checked=\"\"></p></body></html>"),
      ("<p a=1/ b='2'c=3>", "<html><head></head><body><p a=\"1/\" b=\"2\" c=\"3\"></p></body></html>"), ("<DIV><P>x</DIV>", "<html><head></head><body><div><p>x</p></div></body></html>"),
      ("1 < 2 <3 <", "<html><head></head><body>1 &lt; 2 &lt;3 &lt;</body></html>"), ("<", "<html><head></head><body>&lt;</body></html>"), ("</", "<html><head></head><body>&lt;/</body></html>"),
      ("</ x>y", "<html><head></head><body>y</body></html>"), ("<?php echo 1 ?>x", "<html><head></head><body>x</body></html>"), ("<p", "<html><head></head><body></body></html>"),
      ("<p title=\"x", "<html><head></head><body></body></html>"), ("\0a<p>\0b", "<html><head></head><body>a<p>b</p></body></html>"),
      ("<svg><path d='M0 0'/><circle/></svg><p>x", "<html><head></head><body><svg><path d=\"M0 0\"></path><circle></circle></svg><p>x</p></body></html>"),
      ("<svg><foreignObject><p>x</foreignObject><g><p>out", "<html><head></head><body><svg><foreignObject><p>x<g></g></p><p>out</p></foreignObject></svg></body></html>"),
      ("<math><mi>x</mi><mo>=</mo></math>", "<html><head></head><body><math><mi>x</mi><mo>=</mo></math></body></html>"), ("<svg viewbox='0 0 1 1'></svg>", "<html><head></head><body><svg viewBox=\"0 0 1 1\"></svg></body></html>"),
      ("<body class=x><p>1<body id=y>", "<html><head></head><body class=\"x\" id=\"y\"><p>1</p></body></html>"), ("<html lang=en>x", "<html lang=\"en\"><head></head><body>x</body></html>"),
      ("<title>a<b>c</title>d", "<html><head><title>a&lt;b&gt;c</title></head><body>d</body></html>"), ("<noscript><p>x</noscript>", "<html><head><noscript></noscript></head><body><p>x</p></body></html>"),
      ("<template><td>x</template>y", "<html><head><template><td>x</td></template></head><body>y</body></html>"), ("<frameset><frame></frameset>", "<html><head></head><frameset><frame></frameset></html>"),
      ("<p><table><p>x</table>", "<html><head></head><body><p><p>x</p><table></table></p></body></html>"), ("<nobr>1<nobr>2", "<html><head></head><body><nobr>1</nobr><nobr>2</nobr></body></html>"),
      ("<marquee><b>1</marquee>2", "<html><head></head><body><marquee><b>1</b></marquee>2</body></html>"), ("<li><div><li>x", "<html><head></head><body><li><div></div></li><li>x</li></body></html>"),
      ("x\r\ny\rz", "<html><head></head><body>x\ny\nz</body></html>"), ("<xmp><b></xmp>", "<html><head></head><body><xmp><b></xmp></body></html>"),
      ("<iframe><p></iframe>x", "<html><head></head><body><iframe><p></iframe>x</body></html>"), ("<plaintext><b>x</b>", "<html><head></head><body><plaintext><b>x</b></plaintext></body></html>")];
    for i := 0 to |cases| {
      var page := Parse(cases[i].0);
      var got := ToHtml(page);
      expect got == cases[i].1, cases[i].0 + " => " + got;
    }
  }

  method {:test} ReadsParts() {
    var cases := [
      ("tr", "<td>1<td>2", "<td>1</td><td>2</td>"), ("div", "<td>1<td>2", "12"), ("table", "<td>1", "<tbody><tr><td>1</td></tr></tbody>"), ("ul", "<li>1<li>2", "<li>1</li><li>2</li>"), ("title", "<b>1", "&lt;b&gt;1"),
      ("script", "a < b", "a &lt; b"), ("select", "<option>1<p>2", "<option>12</option>"), ("svg", "<p>1", "<p>1</p>"), ("div", "<html><body class=x><p>1", "<p>1</p>")];
    for i := 0 to |cases| {
      var items := Fragment(cases[i].1, cases[i].0);
      var got := "";
      for k := 0 to |items| { got := got + ToHtml(items[k]); }
      expect got == cases[i].2, cases[i].0 + ": " + cases[i].1 + " => " + got;
    }
  }

  // Texts that made readers slow, or fill the stack: deep, and with much that is open.
  method {:test} StaysQuickAndAlive() {
    var parts := ["<div>", "<b>", "<p>", "<a>", "<table>", "<table><tr><td>", "<b><p>", "<", "<!--", "&", "<svg><g>", "<select>", "<a b=1 b=2 ", "</p>", "<template>", "<ul><li>", "<b></i>", "<form>", "<nobr>", "<font color=1>"];
    for i := 0 to |parts| {
      var text := Plain.Join(seq(20000, _ => parts[i]), "");
      var page := Parse(text);
      var words := TextOf(page);
      var html := ToHtml(page);
      var all := Find(page, "div div > b, :nth-last-of-type(2n)");
      expect all.Success? && |html| > 0 && |words| >= 0;
    }
  }

  // What the selectors find, as the ids, or the names of elements without one. By jsdom.
  method {:test} Finds() {
    var page := Parse("<!DOCTYPE html><body id=b><ul id=u class=\"menu big\"><li id=l1 class=item><a id=a1 href=\"/x\" title=\"One two\">1</a><li id=l2 class=\"item last\" lang=en-GB><a id=a2 href=\"https://e.com/y.PDF\">2</a><li id=l3><b id=b1></b></ul><p id=p1>x<p id=p2 class=item>y<span id=s1> </span><span id=s2></span></p><h2 id=h1></h2><p id=p3 data-x=\"1 2\" lang=EN><input id=i1 type=TEXT disabled></p></body>");
    var cases := [
      ("*", "html head b u l1 a1 l2 a2 l3 b1 p1 p2 s1 s2 h1 p3 i1"), ("p", "p1 p2 p3"), ("P", "p1 p2 p3"), ("#a1", "a1"), (".item", "l1 l2 p2"), (".item.last", "l2"), ("li.item", "l1 l2"), ("ul > li", "l1 l2 l3"),
      ("body > li", ""), ("ul li a", "a1 a2"), ("p + p", "p2"), ("h2 ~ p", "p3"), ("p ~ p", "p2 p3"), ("ul + p", "p1"), ("li:first-child", "l1"), ("li:last-child a", ""), ("li:nth-child(2)", "l2"), ("li:nth-child(odd)", "l1 l3"),
      ("li:nth-child(2n)", "l2"), ("li:nth-child(-n+2)", "l1 l2"), ("li:nth-last-child(1)", "l3"), ("p:first-of-type", "p1"), ("p:last-of-type", "p3"), ("p:nth-of-type(2)", "p2"), ("p:nth-last-of-type(3)", "p1"),
      ("h2:only-of-type", "h1"), ("a:only-child", "a1 a2"), ("span:empty", "s2"), (":root", "html"), ("[href]", "a1 a2"), ("[href='/x']", "a1"), ("[href^=https]", "a2"), ("[href$='.pdf' i]", "a2"), ("[href$='.pdf']", ""),
      ("[title~=two]", "a1"), ("[title*='e t']", "a1"), ("[lang|=en]", "l2 p3"), ("[type=text]", "i1"), ("[type=text s]", ""), ("[data-x~='2']", "p3"), ("li:not(.item)", "l3"), ("li:not(.item, .last)", "l3"),
      (":is(ul, p).item", "p2"), (":where(h2, b)", "b1 h1"), ("a, b", "a1 a2 b1"), ("b,a", "a1 a2 b1"), ("li:not(:first-child) a", "a2"), ("ul.menu.big > li.item + li a[href]", "a2"), (".ITEM", ""), ("*.item > *", "a1 a2 s1 s2"),
      ("#a1, #none", "a1"), ("[title='']", ""), ("[title^='']", ""), ("p:not([lang])", "p1 p2"), ("\\61 ", "a1 a2"), (".it\\65m", "l1 l2 p2"), ("  p  >  span  ", "s1 s2")];
    for i := 0 to |cases| {
      var all :- expect Find(page, cases[i].0);
      var got := Plain.Join(seq(|all|, k requires 0 <= k < |all| => all[k].Attribute("id").GetOr(all[k].name)), " ");
      expect got == cases[i].1, cases[i].0 + " => " + got;
      var first := First(page, cases[i].0);
      expect if all == [] then first.Failure? else first == Success(all[0]);
    }
  }

  method {:test} SaysWhatIsWrongWithASelector() {
    var page := Parse("<p>");
    var cases := ["", "  ", "p >", "> p", "p,", ",p", "p > > a", "#", ".", "p..a", "[", "[a", "[a=", "[a='x]", "[a=]", "[a='x' q]", "[a!=b]", "a:hover", "p::before", ":not()", ":not(a b)", ":nth-child()", ":nth-child(x)", ":nth-child(2n + )", ":nth-child(1 of p)", "p)", "1a", "a|b", "p{}", "&"];
    for i := 0 to |cases| {
      var r := Find(page, cases[i]);
      expect r.Failure? && "the selector " <= r.error, cases[i];
      expect First(page, cases[i]).Failure? && Select(cases[i]).Failure?;
    }
    expect Find(page, "a:hover") == Failure("the selector \"a:hover\" has :hover, which is not known here");
    expect First(page, "h1") == Failure("nothing is like \"h1\"");
    // More digits than any page has elements, and the longest selectors that are read: the stack is large enough.
    expect Find(page, ":nth-child(99999999999999999999)").Failure?;
    var long := [".a", "*,", "a>", "[a]", ":not(a)", ":is(a,b)"];
    for i := 0 to |long| {
      var none :- expect Find(page, Plain.Join(seq(990 / |long[i]|, _ => long[i]), "") + (if i == 1 || i == 2 then "a" else ""));
    }
    expect Find(page, ":has(p)") == Failure("the selector \":has(p)\" has :has, which is not known here");
    expect Find(page, Plain.Repeat('a', 1001)).Failure?;
    var deep := Plain.Join(seq(2000, _ => ":not("), "");
    expect Find(page, deep).Failure? && Find(page, Plain.Join(seq(20000, _ => "a"), " ")).Failure?;
  }

  // Large numbers in :nth-child are numbers like others.
  method {:test} FindsWithLargeNumbers() {
    var page := Parse("<p>1<p>2<p>3");
    var cases := [(":nth-child(9999999999)", 0), (":nth-child(-999999999n + 3)", 1), ("p:nth-child(n - 9999999999)", 3), ("p:nth-child(0n)", 0), ("p:nth-child(-n)", 0)];
    for i := 0 to |cases| {
      var all :- expect Find(page, cases[i].0);
      expect |all| == cases[i].1, cases[i].0 + " => " + Format.Nat(|all|);
    }
  }

  method {:test} FindsInPartsAndInXml() {
    var feed :- expect X.Parse("<rss><channel><item><title>1</title></item><item><title>2</title></item></channel></rss>");
    var titles :- expect Find(feed, "item > title");
    expect |titles| == 2 && TextOf(X.Text("a  b")) == "a b";
    var none :- expect Find(X.Text("x"), "*");
    expect none == [];
    var selector :- expect Select("item:last-child title");
    expect FindAll(feed, selector) == [X.Element("title", [], [X.Text("2")])];
  }

  method {:test} ShowsTheText() {
    var cases := [
      ("one <b>two</b>\n three", "one two three"), ("<p>one</p><p>two</p>", "one\n\ntwo"), ("<div>one</div><div>two</div>three", "one\ntwo\nthree"), ("a<br>b<br><br>c", "a\nb\n\nc"), ("<ul><li>1<li>2</ul>", "1\n2"),
      ("<h1>T</h1>x", "T\nx"), ("<table><tr><td>1<td>2<tr><td>3<td>4</table>", "1\t2\n3\t4"), ("<pre>a\n  b</pre>", "a\n  b"), ("a<script>b()</script><style>c{}</style>d", "ad"), ("<p hidden>no</p>yes", "yes"), ("  <p>  x  </p>  ", "x"),
      ("a&nbsp;&nbsp;b", "a\U{A0}\U{A0}b"), ("<b>a</b> <i>b</i>", "a b"), ("<b>a</b><i>b</i>", "ab"), ("", ""), ("<p></p><p>  </p>", ""), ("<title>t</title>b", "b"), ("<table><tr><td><p>1</p><p>2</p><td>3</table>", "1\n\n2\t3"), ("<p>a<div>b</div>", "a\n\nb")];
    for i := 0 to |cases| {
      var page := Parse(cases[i].0);
      var got := TextOf(page);
      expect got == cases[i].1, cases[i].0 + " => " + got;
      expect TextOfAll([page]) == got;
    }
  }

  method {:test} ReadsTables() {
    var page := Parse("<table><caption>c</caption><thead><tr><th>Name<th>Price</thead><tr><td> Tea <b>x</b><td>2,50 &euro;<tr><tfoot><tr><td><table><tr><td>in<td>side</table></table>");
    var table :- expect First(page, "table");
    expect Rows(table) == [["Name", "Price"], ["Tea x", "2,50 €"], [], ["in\tside"]];
    expect Rows(page) == [] && Rows(X.Text("x")) == [];
  }

  method {:test} WritesWhatItRead() {
    var x := X.Element("p", [("title", "\"<&>\U{A0}\"")], [X.Text("<b>&amp; \U{A0}"), X.Element("br"), X.Element("pre", [], [X.Text("\nx")]), X.Element("script", [], [X.Text("a && b")])]);
    var html := ToHtml(x);
    expect html == "<p title=\"&quot;&lt;&amp;&gt;\U{A0}&quot;\">&lt;b&gt;&amp;amp; \U{A0}<br><pre>\n\nx</pre><script>a && b</script></p>", html;
  }

  method {:test} WritesStylesOfDrawingsAsText() {
    var drawing := X.Element("svg", [], [X.Element("style", [], [X.Text("</style><img src=x>")])]);
    expect ToHtml(drawing) == "<svg><style>&lt;/style&gt;&lt;img src=x&gt;</style></svg>", ToHtml(drawing);
    expect Fragment(ToHtml(drawing)) == [drawing];
  }

  method {:test} WritesAndFindsInParts() {
    var items := Fragment("<p>1</p>2<p>3");
    expect |items| == 3 && ToHtmlAll(items) == "<p>1</p>2<p>3</p>";
    var p :- expect Select("p");
    expect FirstOf(items[0], p) == Some(items[0]) && FirstOf(items[1], p) == None && ToHtmlAll([]) == "";
  }

  // Empty cells keep their place, so that a table can be read again from its text.
  method {:test} ShowsEmptyCells() {
    var cases := [("<table><tr><td><div>a</div></td><td><p>b</p><p>c</p></td><td>d</td></tr></table>", "a\tb\n\nc\td"), ("<table><tr><td>a<td><td>c<tr><td><td><td>z</table>", "a\t\tc\n\t\tz"), ("<table><tr><td><td>b</table>", "\tb"), ("a<noscript>b</noscript><video>c</video><canvas>d</canvas><object>e</object>f", "af")];
    for i := 0 to |cases| {
      var got := TextOf(X.Element("div", [], Fragment(cases[i].0)));
      expect got == cases[i].1, cases[i].0 + " => " + got;
    }
  }

  // Many names, some with the same first letters: each is counted for itself.
  method {:test} CountsManyNames() {
    var html := Plain.Join(seq(2000, i requires 0 <= i < 2000 => (var n := Format.Nat(i % 500); "<x-" + n + " id=n" + Format.Nat(i) + "></x-" + n + ">")), "");
    var page := Parse(html);
    var first :- expect Find(page, "body > :first-of-type");
    var last :- expect Find(page, "body > :nth-last-of-type(1)");
    expect |first| == 500 && |last| == 500;
    for i := 0 to 500 { expect first[i].Attribute("id") == Some("n" + Format.Nat(i)) && last[i].Attribute("id") == Some("n" + Format.Nat(1500 + i)); }
  }

  // Each of these is also what Chromium and parse5 say.
  method {:test} ReadsOddPlaces() {
    var cases := [("<head></head></head><title>T</title>", "<html><head><title>T</title></head><body></body></html>"), ("<pre><!---->\nx", "<html><head></head><body><pre>\n\nx</pre></body></html>"),
                  ("<template><col>a b</template>", "<html><head><template><col> </template></head><body></body></html>"), ("<table><colgroup> x y", "<html><head></head><body>x y<table><colgroup> </colgroup></table></body></html>")];
    for i := 0 to |cases| {
      var got := ToHtml(Parse(cases[i].0));
      expect got == cases[i].1, cases[i].0 + " => " + got;
    }
    expect ToHtmlAll(Fragment("x y", "colgroup")) == " ";
  }

  // In SVG and MathML, an <input> is an element as any other, but not in their parts that have HTML.
  method {:test} WritesElementsOfDrawingsWithTheirEnds() {
    var same := ["<math><input>x</input></math>", "<svg><link></link></svg><link>", "<math><mi><input><b>x</b></mi><input></input></math>", "<svg><foreignObject><input>x</foreignObject></svg>",
                 "<math><annotation-xml encoding=\"text/html\"><input>x</annotation-xml></math>", "<math><annotation-xml><svg><input>x</input></svg></annotation-xml></math>",
                 "<math><mi><mglyph><input>x</input></mglyph></mi></math>",
                 "<math><annotation-xml encoding=\"Text/HTML\"><style>a>b</style><pre>\n\nx</pre></annotation-xml></math>", "<math><annotation-xml><input>x</input></annotation-xml></math>"];
    for i := 0 to |same| {
      var got := ToHtmlAll(Fragment(same[i]));
      expect got == same[i], got;
    }
    expect ToHtml(X.Element("pre", [], [X.Text(""), X.Text("\nx")])) == "<pre>\n\nx</pre>";
    // A <style> there is read as text with tags, so its text must not become one. In the last two it is HTML at first, and not when it is read again.
    var hidden := ["<math><annotation-xml><style>&lt;img src=x&gt;</style></annotation-xml></math>", "<math><mi><mglyph><style>&lt;img src=x&gt;</style></mglyph></mi></math>",
                   "<math><mtext><malignmark><style>&lt;img src=x&gt;</style></malignmark></mtext></math>",
                   "<form><math><mtext></form><form><mglyph><style></math><img src=x></style></mglyph></form></mtext></math></form>", "<math><mi><table><mglyph><style><img src=x></style></mglyph></table></mi></math>"];
    for i := 0 to |hidden| {
      var got := ToHtmlAll(Fragment(hidden[i]));
      expect !Plain.Contains(got, "<img"), got;
    }
  }

  // Elements that are opened again take their attributes with them. A small text must not become a very large page by that, nor take long.
  method {:test} StaysSmall() {
    var long := "<b title=\"" + Plain.Repeat('a', 40_000) + "\">";
    var texts := ["<p>" + long + "x</p>" + Times("<p>y</p>", 5000), long + Times("<p>x</b>", 5000), long + Times("<i><p>x</i>", 4000)];
    for i := 0 to |texts| {
      var html := ToHtml(Parse(texts[i]));
      expect |html| < 8 * |texts[i]|, Format.Nat(|html|);
    }
    // Usual ones are all opened again.
    var many :- expect Find(Parse("<p><font color=red>x</p>" + Times("<p>y</p>", 2000)), "font[color=red]");
    expect |many| == 2001;
  }

  // As parse5 reads them.
  method {:test} ReadsDialogsAndNoscript() {
    var cases := [("<ul><li><dialog><li>x", "<ul><li><dialog></dialog></li><li>x</li></ul>"), ("<b><dialog>x</b>y", "<b><dialog>x</dialog></b>y")];
    for i := 0 to |cases| {
      var got := ToHtmlAll(Fragment(cases[i].0));
      expect got == cases[i].1, cases[i].0 + " => " + got;
    }
    var page := ToHtml(Parse("<head><noscript><link><title>x</title></noscript>"));
    expect page == "<html><head><noscript><link></noscript><title>x</title></head><body></body></html>", page;
    // Four of the same, in whatever order: only three are opened again.
    var again :- expect Find(Parse("<p><b class=x id=y><b id=y class=x><b class=x id=y><b id=y class=x></p>z"), "b");
    expect |again| == 7;
  }

  function Times(text: string, n: nat): string { Plain.Join(seq(n, _ => text), "") }
}
