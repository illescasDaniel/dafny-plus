// Nearly everything that Dafny has, printed: .NET and the browser have to say the same. See scripts/page-live.sh.
module LiveValues {
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Json
  import Plus.Parse
  import Plus.Sort
  import Plus.Text
  newtype uint32 = x: int | 0 <= x < 0x1_0000_0000
  newtype int8 = x: int | -128 <= x < 128
  newtype uint64 = x: int | 0 <= x < 0x1_0000_0000_0000_0000
  datatype Color = Red | Green(value: int, name: string)
  codatatype Stream = More(head: int, tail: Stream)
  function From(n: int): Stream { More(n, From(n + 1)) }
  trait Animal { method Say() returns (s: string) function Legs(): nat { 4 } }
  class Dog extends Animal { var name: string const age: nat constructor(n: string) { name := n; age := 3; } method Say() returns (s: string) { return "wuff " + name; } }
  iterator Up(n: nat) yields (x: nat) { var i := 0; while i < n { yield i; i := i + 1; } }
  function Large(x: real): int { (x * 1000000000000.0).Floor }

  // Functions that keep two values, and call others with them: what these say must not be taken for the same each time.
  function Add(a: int, b: int): int { a + b }
  function Adders(a: int, b: int): seq<int -> int> { [x => x + Add(a, b), x => x * Add(b, a)] }
  function Table(xs: seq<int>, d: int): seq<seq<int>> { seq(|xs|, i requires 0 <= i < |xs| => seq(2, j => Add(d, d) + xs[i] + j)) }

  method Show()
    decreases *
  {
    var c := 'a'; var d := (c as int + 1) as char; var e := c as uint32; var b := c < d; var b2 := c <= d;
    print c, d, e, b, b2, (e + 1) as char, 'z' - c, "\n";
    var s := "h\U{1F600}llo" + [c]; print s, |s|, s[1], s[1..], s[..2], s[1 := 'x'], "\n";
    print 5 / 2, -5 / 2, -5 % 3, 123456789012345678901234567890 * 2, 1.5 + 2.25, (7.5).Floor, "\n";
    var u: uint32 := 4000000000; var i8: int8 := -5; var u64: uint64 := 0xFFFF_FFFF_FFFF_FFFF; print u / 3, u % 7, i8 / 2, i8 % 3, u64, u64 / 3, u as int + u64 as int, "\n";
    var bv: bv32 := 0xF0F0F0F0; print bv & 0xFF, bv << 4, bv >> 4, !bv, bv.RotateLeft(4), bv as int, "\n";
    var bw: bv64 := 0xF0F0F0F0F0F0; print bw & 0xFF, bw | 1, bw ^ 3, !bw, bw << 30, "\n";
    var a := new int[5](i => i * i); var a2 := new int[2, 3]; var a3 := new Color[2]; var a4: array<char> := new char[3] (i => 'q'); a[1] := 7; a2[1, 2] := 4; print a[..], a[1..3], a.Length, a2[1, 2], a2.Length1, a3.Length, a4[..], a4[1..], a4[..1], "\n";
    // A text of one character looks like the character in a browser: see UiRuntime.js.
    var m := map["aa" := 1, "bb" := 2]; print m["aa"], "c" in m, m["aa" := 3] - {"bb"}, m + map["zz" := 9], |m|, m.Keys == {"aa", "bb"}, m.Values, m.Items == {("aa", 1), ("bb", 2)}, "\n";
    var st := set x | 0 <= x < 10 && x % 2 == 0 :: x * x; print |st|, 16 in st, st + {1} == {1, 0, 4, 16, 36, 64}, st * {4}, (st - {4}) == {0, 16, 36, 64}, {4} <= st, st !! {3}, "\n";
    var mm := map x | 0 <= x < 5 :: x := x * 2; print mm[3], "\n";
    var ms := multiset{1, 1, 2} + multiset([3, 3]); print ms[1], |ms|, 2 in ms, ms[1 := 5][1], "\n";
    var g := Green(3, "x"); var h := g.(value := 4); print g == Green(3, "x"), g == h, h, h.value, g.Red?, "\n";
    match g { case Red => print "red"; case Green(value, name) => print value, name; }
    match (g, 2) { case (Green(3, _), 2) => print "yes"; case _ => print "no"; }
    print From(3).tail.tail.head, "\n";
    var dog := new Dog("rex"); var t: Animal := dog; var say := t.Say(); print say, t.Legs(), t is Dog, dog.age, "\n";
    var up := new Up(3); while true invariant up.Valid() && fresh(up._new) && fresh(up) decreases * { var more := up.MoveNext(); if !more { break; } print up.x; }
    var q := seq(4, i => i * 2); print q, 4 in q, q == [0, 2, 4, 6], q[1 := 5], forall x | x in q :: x < 9, exists i | 0 <= i < |q| :: q[i] == 4, "\n";
    var f := (x: int, y: int) => x + y; print f(1, 2), "\n";
    assert q == [0, 2, 4, 6] && 6 in q; var w :| w in q && w > 3 && w != 4; print w, [1] < [1, 2], [1] <= [1], "\n";
    var tup := (1, "a", 'b'); print tup.0, tup.1, tup == (1, "a", 'b'), var (x, y) := (1, 2); x + y, "\n";
    for i := 3 downto 0 { print i; } var z: real := 1.0 / 3.0; print z, z < 0.5, "\n";
    label L: for i := 0 to 3 { for j := 0 to 3 { if j == 1 { continue L; } if i == 2 { break L; } print i, j; } }
    print "\n";
    // Around 2^53, 2^63 and 2^64, where numbers of JavaScript end.
    var edges := [0, 1, -1, 7, -7, 0x1F_FFFF_FFFF_FFFF, 0x20_0000_0000_0000, 0x20_0000_0000_0001, -0x20_0000_0000_0001, -0x1F_FFFF_FFFF_FFFF, 5, -5, 261449, 0x7FFF_FFFF_FFFF_FFFF, 0x1_0000_0000_0000_0000,
                  -0x1_0000_0000_0000_0001, 123456789012345678901234567890];
    for i := 0 to |edges| {
      for j := 0 to |edges| {
        var x, y := edges[i], edges[j];
        print x + y, " ", x - y, " ", x * y, " ", x < y, x <= y, x == y, " ";
        if y != 0 { print x / y, " ", x % y, " "; }
      }
      print Format.Int(edges[i]), " ", Parse.Int(Format.Int(edges[i])), "\n";
    }
    var u64s: seq<uint64> := [0, 1, 7, 0x1F_FFFF_FFFF_FFFF, 0x20_0000_0000_0001, 0x7FFF_FFFF_FFFF_FFFF, 0x8000_0000_0000_0000, 0xFFFF_FFFF_FFFF_FFFF];
    for i := 0 to |u64s| {
      for j := 0 to |u64s| {
        var x, y := u64s[i], u64s[j];
        print x < y, x == y, " "; if x <= y { print y - x, " "; } if y != 0 { print x / y, " ", x % y, " "; }
      }
      print "\n";
    }
    var reals := [0.0, 1.0, -1.0, 0.1, -2.5, 1.0 / 3.0, 1000000.0, 0.000001, 22.0 / 7.0];
    for i := 0 to |reals| {
      // How a fraction is written can differ, so not the fractions themselves.
      print reals[i].Floor, " ", Large(reals[i] + 0.2), " ", Large(reals[i] * reals[i]), " ", reals[i] < 0.3, reals[i] == 22.0 / 7.0, " ";
      if reals[i] != 0.0 { print Large(1.0 / reals[i]); }
      print "\n";
    }
    var text := "a\U{1F600}b\U{e9}\n\t\"'\\";
    print text, |text|, [text], Text.ToUpperAscii(text), Text.Split("aa,bb,,cc", ','), Text.Trim("  x "), Text.Replace("aXbX", "X", "--"), text == "a", "\n";
    print Sort.Sorted(["bb", "aa", "\U{1F600}\U{1F600}", "\U{e9}a", ""], Sort.Texts()), Sort.Distinct([3, 1, 3, 2]), "\n";
    var json := Json.Parse("{\"a\": [1, 2.50, -3e2, \"\\u00e9\\ud83d\\ude00\", null, true], \"b\": {}}");
    print json.Success?, json.Success? && json.value.Object?, "\n";
    if json.Success? { print Json.Write(json.value), "\n"; }
    var some: Option<int> := Some(3);
    var nested := map[some := [Green(1, "x"), Red], None := []];
    print some, nested[some], |nested|, |{(1, 'a'), (1, 'a'), (1, 'b')}|, multiset{'a', 'a'}, "\n";
    var lines := new array<int>[2]; lines[0] := new int[2](i => i); lines[1] := lines[0]; lines[1][0] := 9; print lines[0][..], lines[0] == lines[1], "\n";
    print Adders(1, 2)[0](10), " ", Adders(5, 6)[0](10), " ", Adders(5, 6)[1](10), " ", Table([1, 2], 3), Table([1, 2], 4), "\n";
    var byte: bv8 := 200; print byte + 100, " ", byte * 3, " ", byte - 201, " ", byte / 7, " ", byte % 7, " ", byte as int, " ", (300 % 256) as bv8, "\n";
  }
}
