module PlusGlobTests {
  import Plus.Glob
  import Plus.Text

  // As bash finds them with globstar.
  method {:test} MatchesAsAShell() {
    var cases := [
      ("*.dfy", "a.dfy", true), ("*.dfy", "src/a.dfy", false), ("**/*.dfy", "a.dfy", true), ("**/*.dfy", "src/x/a.dfy", true), ("src/**", "src/x/a.dfy", true), ("src/**", "srcs/a", false),
      ("src/**/a.dfy", "src/a.dfy", true), ("src/**/a.dfy", "src/xa.dfy", false), ("a**b", "a/b", false), ("a**b", "axb", true), ("?.md", "a.md", true), ("?.md", ".md", false), ("a?b", "a/b", false),
      ("[a-c]x", "bx", true), ("[a-c]x", "dx", false), ("[!a-c]x", "dx", true), ("[^a-c]x", "ax", false), ("a[/]b", "a/b", false), ("[]]", "]", true), ("[a-]", "-", true), ("[\\]]", "]", true), ("[\\]]", "\\", false), ("a[\\-z]", "a-", true), ("a[+\\-z]", "ab", false), ("[a\\-c]", "b", false), ("[\\a-c]", "b", true), ("[ab\\]", "[ab]", true), ("[[:digit:]]", ":]", true), ("x[ab", "x[ab", true),
      ("*.{dfy,md}", "a.md", true), ("*.{dfy,md}", "a.cs", false), ("{a,b{1,2}}", "b2", true), ("{a}", "{a}", true), ("{a", "{a", true), ("a{,b}", "a", true), ("a{,b}", "ab", true),
      ("{a{b,c}", "{ab", true), ("{x,{a,b}", "{x,a", true), ("{{a,b},c}d", "ad", true), ("{{a,b},c}d", "cd", true), ("{a}{b,c}", "{a}c", true), ("{a\\,b,c}", "a,b", true), ("},{a,b}", "},b", true), ("{,}", "", true),
      ("\\*", "*", true), ("\\*", "a", false), ("\\{a,b\\}", "{a,b}", true), ("", "", true), ("", "a", false), ("*", "", true), ("**", "a/b", true), ("é*", "était", true)];
    for i := 0 to |cases| { expect Glob.Matches(cases[i].0, cases[i].1) == cases[i].2, cases[i].0; }
  }

  // Patterns that take others for ever.
  method {:test} EndsSoon() {
    var long := seq(3000, _ => 'a');
    expect !Glob.Matches("*a*a*a*a*a*a*a*a*a*b", long);
    expect |Glob.Parse("{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}{a,b}")| <= 1000;
    var tokens := Glob.Parse(Text.Join(seq(1500, _ => "{a,b}"), ""));
    expect 100 <= |tokens| <= 1000;
    tokens := Glob.Parse(seq(100_000, _ => '['));
    expect |tokens| == 1;
    tokens := Glob.Parse(seq(100_000, i => if i % 2 == 0 then '{' else ','));
    expect |tokens| == 1;
    tokens := Glob.Parse("{" + seq(40_000, _ => ',') + "}");
    expect |tokens| == 1000;
    tokens := Glob.Parse(Text.Join(seq(100_000, _ => "{a,b}"), ""));
    expect |tokens| == 1;
    // Long ones: fewer, so that they are not too many letters together.
    tokens := Glob.Parse(seq(40_000, _ => 'a') + "{b,c}{b,c}{b,c}{b,c}{b,c}{b,c}{b,c}{b,c}");
    expect 1 < |tokens| < 100;
  }
}
