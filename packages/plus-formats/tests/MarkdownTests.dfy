module PlusMarkdownTests {
  import Plus.Markdown
  import Plus.MarkdownHtml
  import opened Plus.MarkdownText
  import Plus.Xml
  import Plain = Plus.Text
  import opened Std.Wrappers

  method Check(cases: seq<(string, string)>) {
    for i := 0 to |cases| { var got := Markdown.ToHtml(cases[i].0); expect got == cases[i].1, cases[i].0 + " => " + got; }
  }

  method {:test} Blocks() {
    Check([
      ("", ""), ("one\n  two\n\nthree", "<p>one\ntwo</p>\n<p>three</p>\n"), ("# One #\n## Two\n#no\n####### no", "<h1>One</h1>\n<h2>Two</h2>\n<p>#no\n####### no</p>\n"), ("One\n===\nTwo\n---\n---", "<h1>One</h1>\n<h2>Two</h2>\n<hr/>\n"),
      ("> a\nb\n> > c\n\nd", "<blockquote>\n<p>a\nb</p>\n<blockquote>\n<p>c</p>\n</blockquote>\n</blockquote>\n<p>d</p>\n"),
      ("- a\n- b\n  - c\n    d\n\ne", "<ul>\n<li>a</li>\n<li>b\n<ul>\n<li>c\nd</li>\n</ul>\n</li>\n</ul>\n<p>e</p>\n"), ("- a\n\n- b", "<ul>\n<li>\n<p>a</p>\n</li>\n<li>\n<p>b</p>\n</li>\n</ul>\n"), ("3. a\n4. b\n5) c", "<ol start=\"3\">\n<li>a</li>\n<li>b</li>\n</ol>\n<ol start=\"5\">\n<li>c</li>\n</ol>\n"), ("a\n2. b", "<p>a\n2. b</p>\n"),
      ("```js x\nif (a < b) {\n\n  c;\n```\nd", "<pre><code class=\"language-js\">if (a &lt; b) {\n\n  c;\n</code></pre>\n<p>d</p>\n"), ("    a\n\n      b\nc", "<pre><code>a\n\n  b\n</code></pre>\n<p>c</p>\n"), ("- ~~~\n  a\n  ~~~\n\tb", "<ul>\n<li>\n<pre><code>a\n</code></pre>\nb</li>\n</ul>\n"),
      ("| a | b |\n|:--|--:|\n| 1 | 2 \\| 3 |\n| 4\n\nc", "<table>\n<thead>\n<tr>\n<th align=\"left\">a</th>\n<th align=\"right\">b</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td align=\"left\">1</td>\n<td align=\"right\">2 | 3</td>\n</tr>\n<tr>\n<td align=\"left\">4</td>\n<td align=\"right\"></td>\n</tr>\n</tbody>\n</table>\n<p>c</p>\n")]);
  }

  method {:test} WordsInBlocks() {
    Check([
      ("*a* **b** ***c*** _d_ __e__ a_b_c 2*3*4 ~~f~~", "<p><em>a</em> <strong>b</strong> <em><strong>c</strong></em> <em>d</em> <strong>e</strong> a_b_c 2<em>3</em>4 <del>f</del></p>\n"), ("**a *b** c*", "<p><em><em>a <em>b</em></em> c</em></p>\n"), ("* a *", "<ul>\n<li>a *</li>\n</ul>\n"),
      ("`a*b*` `` ` ``", "<p><code>a*b*</code> <code>`</code></p>\n"), ("a  \nb\\\nc \nd", "<p>a<br/>\nb<br/>\nc\nd</p>\n"), ("\\*a\\* &copy; &#233; &no; &", "<p>*a* © é &amp;no; &amp;</p>\n"),
      ("[a *b*](/c \"d\") [e](<f g>) ![h *i*](j.png)", "<p><a href=\"/c\" title=\"d\">a <em>b</em></a> <a href=\"f%20g\">e</a> <img src=\"j.png\" alt=\"h i\"/></p>\n"),
      ("[a][x] [X] [y]\n\n[x]: /u 'v'\n[X]: /w", "<p><a href=\"/u\" title=\"v\">a</a> <a href=\"/u\" title=\"v\">X</a> [y]</p>\n"), ("<https://a.b/?c&d> <ana@a.b>", "<p><a href=\"https://a.b/?c&amp;d\">https://a.b/?c&amp;d</a> <a href=\"mailto:ana@a.b\">ana@a.b</a></p>\n")]);
  }

  // The same texts that get through other libraries.
  method {:test} NothingGetsOut() {
    Check([
      ("<script>alert(1)</script>", "<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>\n"), ("a <img src=x onerror=alert(1)>", "<p>a &lt;img src=x onerror=alert(1)&gt;</p>\n"),
      ("[a](javascript:alert(1)) [b](JaVaScRiPt:x) [c](&#106;avascript:x) [d](java\\script:x) [e](<java\tscript:x>) [f](data:text/html,x) [g](vbscript:x)", "<p>a b c <a href=\"java%5Cscript:x\">d</a> <a href=\"java%09script:x\">e</a> f g</p>\n"),
      ("![a](javascript:x) <javascript:x>\n\n[b]\n\n[b]: javascript:x", "<p>a javascript:x</p>\n<p>b</p>\n"), ("[a](\"onmouseover=x)", "<p><a href=\"%22onmouseover=x\">a</a></p>\n"), ("[a](/b \"\\\"onclick=x\")", "<p><a href=\"/b\" title=\"&quot;onclick=x\">a</a></p>\n"),
      ("```\"onclick=x\n```", "<pre><code class=\"language-&quot;onclick=x\"></code></pre>\n"), ("a\U{0}b", "<p>a\U{FFFD}b</p>\n")]);
  }

  method {:test} AreValues() {
    var blocks := Markdown.Parse("# A *b*\n\n> ## C\n\n- # D\n");
    expect Markdown.Headings(blocks) == [(1, "A b"), (2, "C"), (1, "D")];
    expect blocks[0] == Heading(1, [Text("A "), Emphasis([Text("b")])]);
    var tree := Markdown.Tree("[a](https://b.c)");
    expect |tree| == 2 && tree[0].Element? && |tree[0].Elements()| == 1 && tree[0].Elements()[0].Attribute("href") == Some("https://b.c");
    expect Xml.Parse("<div>" + Markdown.ToHtml("a & <b>") + "</div>") == Success(Xml.Element("div", [], Markdown.Tree("a & <b>")));
  }

  // One class for the language, no address in an address, and a tree that was changed is looked at again.
  method {:test} StaysWhatItIs() {
    Check([
      ("```js&#32;admin&#10;x\n```", "<pre><code class=\"language-js\"></code></pre>\n"), ("``` &#32;a\n```", "<pre><code></code></pre>\n"),
      ("[a <https://b.c> d](/e)", "<p>[a <a href=\"https://b.c\">https://b.c</a> d](/e)</p>\n"), ("![a <https://b.c>](/e)", "<p><img src=\"/e\" alt=\"a https://b.c\"/></p>\n")]);
    var tree := Markdown.Tree("# a");
    expect |tree| > 0 && tree[0].Element?;
    expect Markdown.HtmlOf([tree[0].(name := "h2")]) == Success("<h2>a</h2>") && Markdown.HtmlOf([tree[0].(name := "h2 onclick=\"x\"")]).Failure?;
    // A few characters cannot ask for much: neither with an address that is used often, nor with rows that are too short.
    var long := "[a]: /" + seq(20_000, _ => 'u') + "\n\n";
    expect |Markdown.ToHtml(long + "[a]")| > 20_000;
    expect |Markdown.ToHtml(long + Join(100_000, "[a] "))| < 1_000_000;
    expect |Markdown.ToHtml(Join(50, "|" + Join(1000, "a|") + "\n|" + Join(1000, "-|") + "\n" + Join(10, "|a|\n") + "\n"))| < 2_000_000;
  }

  function Join(n: nat, one: string): string { Plain.Join(seq(n, _ => one), "") }

  // Long texts, and things in each other: no loop is a recursion, and nothing takes the square of the time.
  method {:test} TakesAnyText() {
    var parts := ["[", "*a ", "a* ", "> ", "- ", "![", "`", "<", "&", "**a", "[a](", "|a", "\\", "~~a", "a\n", "[a]: b\n", "a ", "-", "*", "|-", "<a@b.", "`a` ", "\\*", "&amp;", "# a\n", "```\n", "    a\n", "<http://a.b> ", "[a](b) ", "~", "1. a\n", "\t", "\n"];
    for i := 0 to |parts| {
      var text := parts[i];
      for k := 0 to 16 { text := text + text; }
      var html := Markdown.ToHtml(text);
      expect html != "" || parts[i] in ["[a]: b\n", "\t", "\n"], parts[i];
      if parts[i] in ["-", "*", "|-", "|a", "- ", "# a\n"] { expect Markdown.ToHtml("| a |\n" + text) != "" && |Markdown.Headings(Markdown.Parse(text))| <= 65_536; }
    }
  }
}
