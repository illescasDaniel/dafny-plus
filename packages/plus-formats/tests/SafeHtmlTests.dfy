module PlusSafeHtmlTests {
  import opened Std.Wrappers
  import opened Plus.SafeHtml
  import Plus.Dom
  import Plain = Plus.Text
  import X = Plus.Xml

  method {:test} Cleans() {
    var cases := [
      ("Hello <b>world</b>", "Hello <b>world</b>"), ("a < b & c > d", "a &lt; b &amp; c &gt; d"), ("<p>one<p>two", "<p>one</p><p>two</p>"), ("<b>open", "<b>open</b>"), ("</div>x", "x"),
      ("<h1>T</h1><ul><li>1<li>2</ul>", "<h1>T</h1><ul><li>1</li><li>2</li></ul>"), ("<table><tr><th scope=col colspan=2>1<td>2</table>", "<table><tbody><tr><th scope=\"col\" colspan=\"2\">1</th><td>2</td></tr></tbody></table>"),
      ("<pre>\n\n\nx</pre>", "<pre>\n\n\nx</pre>"), ("<pre>\n\n</pre>", "<pre>\n\n</pre>"), ("<pre>\nx</pre>", "<pre>x</pre>"), ("<pre>\n<b>\n\nx</b></pre>", "<pre><b>\n\nx</b></pre>"), ("<a href='https://e.com/?a=1&b=2' target=_blank rel=opener>x</a>", "<a href=\"https://e.com/?a=1&amp;b=2\" rel=\"nofollow noopener noreferrer\">x</a>"),
      ("<a href=/x>x</a>", "<a href=\"/x\" rel=\"nofollow noopener noreferrer\">x</a>"), ("<a>x</a>", "<a>x</a>"), ("<a name=top>x</a>", "<a>x</a>"),
      ("<img src=/a.png alt='A \"b\"' width=20 height=9999999>", "<img src=\"/a.png\" alt=\"A &quot;b&quot;\" width=\"20\">"), ("<img alt=x>", ""), ("<img src=x onerror=alert(1)>", "<img src=\"x\">"),
      ("<script>alert(1)</script>x", "x"), ("<SCRIPT SRC=//e.com/x.js></SCRIPT>x", "x"), ("<style>*{display:none}</style>x", "x"), ("<iframe src=//e.com>no</iframe>x", "x"), ("<object data=x><b>y</b></object>x", "x"),
      ("<svg onload=alert(1)><a href=x>y</a></svg>x", "x"), ("<math><mi>x</mi></math>y", "y"), ("<form action=//e.com><input name=q><button>Go</button></form>", "Go\n"), ("<font color=red>x</font>", "x"),
      ("<div onclick=alert(1) style='position:fixed' id=app class='admin language-js'>x</div>", "<div class=\"language-js\">x</div>"), ("<video src=x><b>y</b></video>z", "z"), ("<a href='javascript:alert(1)'>x</a>", "<a>x</a>"),
      ("<a href=' JaVa\nScRiPt:alert(1)'>x</a>", "<a>x</a>"), ("<a href='&#106;avascript:alert(1)'>x</a>", "<a>x</a>"), ("<a href='jav&Tab;ascript&colon;alert(1)'>x</a>", "<a>x</a>"),
      ("<a href='\U{1}javascript:alert(1)'>x</a>", "<a href=\"%01javascript:alert(1)\" rel=\"nofollow noopener noreferrer\">x</a>"), ("<a href='data:text/html,<script>alert(1)</script>'>x</a>", "<a>x</a>"),
      ("<a href='vbscript:x'>x</a>", "<a>x</a>"), ("<img src='data:image/svg+xml,x'>", ""), ("<math><mtext><table><mglyph><style><!--</style><img title=\"--&gt;&lt;img src=1 onerror=alert(1)&gt;\">", ""),
      ("<form><math><mtext></form><form><mglyph><style></math><img src onerror=alert(1)>", ""), ("<noscript><p title=\"</noscript><img src=x onerror=alert(1)>\">", ""),
      ("<svg></p><style><a id=\"</style><img src=1 onerror=alert(1)>\">", "<p></p><img src=\"1\">\"&gt;"), ("<p title='</p><script>alert(1)</script>'>x</p>", "<p title=\"&lt;/p&gt;&lt;script&gt;alert(1)&lt;/script&gt;\">x</p>"),
      ("<p title='--><img src=x onerror=alert(1)>'>x</p>", "<p title=\"--&gt;&lt;img src=x onerror=alert(1)&gt;\">x</p>"), ("<img src=\"x`><script>alert(1)</script>\"` >", "<img src=\"x%60%3E%3Cscript%3Ealert(1)%3C/script%3E\">"),
      ("<b <script>alert(1)</script>", "<b>alert(1)</b>"), ("<x-y><b>z</b></x-y>", "<b>z</b>"), ("<!-- <b>no</b> -->x", "x"), ("<!doctype html><html><head><title>t</title></head><body class=x>y", "y"),
      ("&lt;script&gt;alert(1)&lt;/script&gt;", "&lt;script&gt;alert(1)&lt;/script&gt;"), ("a\0b\rc", "ab\nc"), ("<details open><summary>S</summary>x</details>", "<details open=\"\"><summary>S</summary>x</details>"),
      ("<ol start=3 type=a><li value=5>x</ol>", "<ol start=\"3\" type=\"a\"><li value=\"5\">x</li></ol>"), ("<td>1<td>2", "12"), ("<template><b>x</b></template>y", "y"), ("<plaintext><b>x", "&lt;b&gt;x"),
      ("<textarea><b>x</b></textarea>y", "y"), ("<select><option>1</select>y", "y"), ("<del cite='javascript:x' datetime=2026>x</del>", "<del datetime=\"2026\">x</del>"), ("<p lang='en\" x' dir=up>x</p>", "<p>x</p>")];
    for i := 0 to |cases| {
      var got := Clean(cases[i].0);
      expect got == cases[i].1, cases[i].0 + " => " + got;
      LooksHarmless(got);
      var twice := Clean(got);
      expect twice == got, got + " => " + twice;
    }
  }

  method {:test} KeepsAddresses() {
    var cases := [("http://[::1]/a[1]", "http://[::1]/a%5B1%5D"), ("HTTPS://[2001:db8::1]:8080/", "HTTPS://[2001:db8::1]:8080/"), ("//[::ffff:1.2.3.4]", "//[::ffff:1.2.3.4]"), ("http://[x]/", "http://%5Bx%5D/"), ("http://me@[::1]/", "http://me@[::1]/"), ("http://[me@[::1]/", "http://%5Bme@%5B::1%5D/"), ("http://x/@[::1]/", "http://x/@%5B::1%5D/"), ("http://[::1", "http://%5B::1"), ("/[::1]/", "/%5B::1%5D/"),
                  ("a\\b", "a/b"), ("http:\\\\e.com\\x?a\\b#c\\d", "http://e.com/x?a%5Cb#c%5Cd"), ("mailto:a\\b@e.com", "mailto:a%5Cb@e.com"), ("\\\\e.com", "//e.com")];
    for i := 0 to |cases| {
      var got := Clean("<a href=\"" + cases[i].0 + "\">x</a>");
      expect got == "<a href=\"" + cases[i].1 + "\" rel=\"nofollow noopener noreferrer\">x</a>", got;
      expect Clean(got) == got, got;
    }
    expect Clean("<a href='java\\script:alert(1)'>x</a>") == "<a href=\"java/script:alert(1)\" rel=\"nofollow noopener noreferrer\">x</a>";
    expect Clean("<a href='\\javascript:alert(1)'>x</a>") == "<a href=\"/javascript:alert(1)\" rel=\"nofollow noopener noreferrer\">x</a>";
  }

  method {:test} KeepsValuesAsTheyMayBe() {
    var same := ["<ol start=\"-1\"><li value=\"-20\">x</li></ol>", "<p dir=\"RTL\" align=\"Center\">x</p>", "<p dir=\"auto\">x</p>"];
    for i := 0 to |same| { var got := Clean(same[i]); expect got == same[i], got; }
    expect Clean("<ol start=\"--1\"><li value=\"-\">x</li></ol><p dir=\"up\">y</p>") == "<ol><li>x</li></ol><p>y</p>";
  }

  // Looked at in another way than the proof does: as a tree, with selectors.
  method LooksHarmless(html: string) {
    var items := Dom.Fragment(html);
    var all := X.Element("div", [], items);
    var bad := Dom.Find(all, "script, style, svg, math, iframe, object, form, input, [style], [onclick], [onerror], [onload], [href^='javascript' i], [src^='data' i], [id], [name], .admin");
    expect bad == Success([]), html;
  }

  // Each of these many times in others, so that what is left out never makes something of what is around it.
  method {:test} CleansWhatIsPutTogether() {
    var parts := ["<scr", "<script>", "ipt>", "</script>", "alert(1)", "<img src=x onerror=alert(1)>", "<svg>", "</svg>", "<math>", "<mtext>", "<table>", "</table>", "<style>", "</style>", "<!--", "-->", "<a href=javascript:alert(1)>", "\"", "'", ">", "<p title=\"", "<title>",
      "</title>", "<select>", "<template>", "</template>", "<![CDATA[", "]]>", "<b", "&lt;", "\0", "<noscript>", "</noscript>"];
    var seed := 7;
    for i := 0 to 400 {
      var text := "";
      for k := 0 to 12 {
        seed := (seed * 48271) % 2147483647;
        text := text + parts[(seed / 7) % |parts|];
      }
      var got := Clean(text);
      LooksHarmless(got);
    }
  }

  method {:test} FollowsTheRules() {
    var html := "<h1 id=a class='x btn'>T</h1><p>a <a href=/x target=_blank data-n=1>b</a> <img src=/y><b>c</b></p>";
    var rel := " rel=\"nofollow noopener noreferrer\"";
    var cases := [
      (Simple, "T\n<p>a <a href=\"/x\"" + rel + ">b</a> <b>c</b></p>"),
      (NoTags, "T\na b c\n"),
      (Usual.Without({"img", "b"}), "<h1>T</h1><p>a <a href=\"/x\"" + rel + ">b</a> c</p>"),
      (Usual.(rel := ""), "<h1>T</h1><p>a <a href=\"/x\">b</a> <img src=\"/y\"><b>c</b></p>"),
      (Usual.(classes := ["btn"]), "<h1 class=\"btn\">T</h1><p>a <a href=\"/x\"" + rel + ">b</a> <img src=\"/y\"><b>c</b></p>"),
      (Simple.Allow("a", "target").Allow("*", "data-n"), "T\n<p>a <a href=\"/x\" target=\"_blank\" data-n=\"1\"" + rel + ">b</a> <b>c</b></p>")];
    for i := 0 to |cases| {
      var got := Clean(html, cases[i].0);
      expect got == cases[i].1, got;
    }
  }

  // Not even when the rules say so.
  method {:test} NeverAllowsWhatRuns() {
    var rules := Usual.With({"script", "style", "iframe", "svg", "form", "base", "B", "x y", "", "video"}).Allow("*", "onclick").Allow("*", "style").Allow("a", "ping").Allow("video", "poster").Allow("video", "src").Allow("*", "x\"y").(rel := "a\0b");
    var html := "<script>1</script><style>2</style><iframe src=x></iframe><svg></svg><form action=x>3</form><base href=//e.com><b onclick=x style=y>4</b><a href=x ping=y>5</a><video src='javascript:x' poster=/p>6</video>";
    var got := Clean(html, rules);
    expect got == "3\n<b>4</b><a href=\"x\">5</a><video poster=\"/p\">6</video>", got;
  }

  method {:test} KeepsTrees() {
    var tree := Filter(Dom.Fragment("a<!-- -->b<i>c</i>"));
    expect tree == [X.Text("ab"), X.Element("i", [], [X.Text("c")])];
    var some := Filter([X.Element("p", [("title", "a\0\r")], [X.Text("<b>"), X.Text("\r"), X.Element("script", [], [X.Text("x")]), X.Text("y")])]);
    expect some == [X.Element("p", [("title", "a\U{FFFD}\n")], [X.Text("<b>\ny")])];
  }

  // What needs something around it is only text without that, or it would end or open something of the page that the result is put in.
  method {:test} StaysWhereItIsPut() {
    var parts := ["<li>x", "<dd>x", "<dt>x", "<td>x", "<tr><td>x", "<caption>x", "<tbody>x", "<li><div><table><li>x</table></div>y <a href=https://e.com/>link</a>", "<li><div><button><li>a</li></button></div>y</li>",
      "<dd><div><table><dd>x</table></div>y", "<h1><table><h1>x</table></h1>y", "<p><table><p>x", "<a href=/a>1<table><a href=/b>2</table>", "<table><b><tr><td><a><p>", "<ul><li>1</ul><li>2", "</div></div></p></ul>x"];
    for i := 0 to |parts| {
      var got := Clean(parts[i]);
      var page := Dom.Fragment("<div id=c>" + got + "</div><i>end</i>");
      expect |page| == 2 && page[0].Element? && page[0].children == Dom.Fragment(got) && page[1] == X.Element("i", [], [X.Text("end")]), parts[i] + " => " + got;
    }
    for i := 0 to 7 { expect '<' !in Clean(parts[i]), parts[i]; }
    expect Clean("<li>1<li>2") == "1\n2\n", Clean("<li>1<li>2");
  }

  // A function, so an endpoint of Plus.Web and a page of Plus.Ui can call it.
  function Comment(html: string): string { "<div class=\"comment\">" + Clean(html, Simple) + "</div>" }

  // What the module proves can be used in proofs of your own.
  lemma CommentIsClean(html: string)
    requires Clean(html, Simple) != ""
    ensures AreGood(Simple, Dom.Fragment(Clean(html, Simple)))
  {}

  method {:test} IsAFunction() {
    expect Comment("<b>x</b><script>y</script>") == "<div class=\"comment\"><b>x</b></div>";
    expect Write([X.Element("p", [("onclick", "x")], [X.Text("<b>")])]) == "<p>&lt;b&gt;</p>";
  }

  // Attributes of forms send what was typed elsewhere, even when the rules name them.
  method {:test} NeverChangesForms() {
    var rules := Usual.With({"button"}).Allow("*", "formaction").Allow("*", "form").Allow("a", "attributionsrc").Allow("a", "referrerpolicy");
    var got := Clean("<button formaction=//e.com form=f>x</button><a href=/ attributionsrc=//e.com referrerpolicy=unsafe-url>y</a>", rules);
    expect got == "<button>x</button><a href=\"/\" rel=\"nofollow noopener noreferrer\">y</a>", got;
  }

  // `classes` decides which classes stay, whatever else is allowed.
  method {:test} KeepsOnlyTheClassesOfTheRules() {
    var html := "<b class='x hl-1 y'>z</b>";
    expect Clean(html, Usual.Allow("*", "class")) == "<b>z</b>" && Clean(html, Usual.(classes := ["hl-*"])) == "<b class=\"hl-1\">z</b>";
    expect Clean(html, Usual.(classes := ["*"])) == "<b class=\"x hl-1 y\">z</b>";
  }

  method {:test} StaysSmall() {
    var html := "<p><b title=\"" + Plain.Join(seq(40_000, _ => "a"), "") + "\">x</p>" + Plain.Join(seq(5000, _ => "<p>y</p>"), "");
    expect |Clean(html)| < 8 * |html|;
  }
}
