// All characters, and 200,000 texts made at random, next to golang.org/x/text and the packages unicode and strings of Go: not each result is here, but a sum
// of them, in which the order counts. Where one is different, scripts/unicode-live.sh says which result.
module UnicodeSums {
  import opened Std.BoundedInts
  import opened Plus.Buffers
  import Plus.Unicode

  datatype Sums = Sums(nfd: uint64, nfc: uint64, fold: uint64, lower: uint64, kinds: uint64, same: uint64)

  // What `go run . sums` in tools/unicode-live/go prints.
  const OfCharacters: Sums := Sums(nfd := 951323772, nfc := 810116800, fold := 3345059094, lower := 3144850432, kinds := 200754179, same := 2243872294)
  const OfTexts: Sums := Sums(nfd := 2356343381, nfc := 2474440655, fold := 3434667514, lower := 1388103352, kinds := 1817198244, same := 1245704912)

  const Prime: uint64 := 4294967291

  function More(sum: uint64, x: uint64): (r: uint64)
    requires sum < Prime && x <= 0x11_0000
    ensures r < Prime
  { (sum * 65537 + x + 1) % 4294967291 }

  method Text(sum: uint64, s: string) returns (r: uint64)
    requires sum < Prime
    ensures r < Prime
  {
    r := sum;
    var n := Size(s);
    for i: uint32 := 0 to n
      invariant r < Prime
    { r := More(r, s[i] as uint64); }
    r := More(r, 0x11_0000);
  }

  class Sum {
    var nfd: uint64, nfc: uint64, fold: uint64, lower: uint64, kinds: uint64, same: uint64

    predicate Valid() reads this { nfd < Prime && nfc < Prime && fold < Prime && lower < Prime && kinds < Prime && same < Prime }

    constructor () ensures Valid() { nfd, nfc, fold, lower, kinds, same := 0, 0, 0, 0, 0, 0; }

    method Forms(s: string) requires Valid() modifies this ensures Valid() {
      var d, c, f, l := Unicode.Nfd(s), Unicode.Nfc(s), Unicode.Fold(s), Unicode.Lower(s);
      nfd := Text(nfd, d);
      nfc := Text(nfc, c);
      fold := Text(fold, f);
      lower := Text(lower, l);
      // And what is not for Go to say.
      expect Unicode.Fold(f) == f && Unicode.Lower(l) == l, "twice is another";
    }

    method Same(x: uint64) requires Valid() && x <= 0x11_0000 modifies this ensures Valid() { same := More(same, x); }
    method Kind(x: uint64) requires Valid() && x <= 0x11_0000 modifies this ensures Valid() { kinds := More(kinds, x); }

    method Compare(should: Sums) {
      expect nfd == should.nfd, "Nfd"; expect nfc == should.nfc, "Nfc"; expect fold == should.fold, "Fold"; expect lower == should.lower, "Lower";
      expect kinds == should.kinds, "IsLetter and the like, or CombiningClass"; expect same == should.same, "SameFold";
    }
  }

  function Flags(c: char): (r: uint64)
    ensures r < 256
  {
    (if Unicode.IsSpace(c) then 1 else 0) + (if Unicode.IsControl(c) then 2 else 0) + (if Unicode.IsMark(c) then 4 else 0) + (if Unicode.IsPunctuation(c) then 8 else 0)
    + (if Unicode.IsLetter(c) then 16 else 0) + (if Unicode.IsUpper(c) then 32 else 0) + (if Unicode.IsLower(c) then 64 else 0) + (if Unicode.IsDigit(c) then 128 else 0)
  }

  method {:test} EveryCharacterIsAsInGo() {
    var sum := new Sum();
    var least: map<char, char> := map[];      // the smallest one that folds to this one
    for n: uint32 := 0 to 0x11_0000
      invariant sum.Valid() && fresh(sum)
    {
      if 0xD800 <= n < 0xE000 { continue; }
      var c := n as char;
      sum.Forms([c]);
      sum.Kind(Flags(c));
      sum.Kind(Unicode.CombiningClass(c) as uint64);
      var folded := Unicode.FoldOf(c);
      if folded > c && folded !in least { least := least[folded := c]; }
      sum.Same((if folded in least then least[folded] else folded) as uint64);
    }
    sum.Compare(OfCharacters);
  }

  // Where characters are that do something: marks, Hangul, scripts whose letters come together, and all.
  const Places: seq<(uint32, uint32)> := [
    (0x41, 0x5B), (0x61, 0x7B), (0xC0, 0x250), (0x300, 0x350), (0x300, 0x350), (0x300, 0x330), (0x370, 0x460), (0x591, 0x5EB), (0x610, 0x660), (0x900, 0xE50),
    (0x1100, 0x1113), (0x1161, 0x1176), (0x11A7, 0x11C3), (0xAC00, 0xD7A4), (0x1DC0, 0x1E00), (0x1E00, 0x2000), (0x20D0, 0x2130), (0x3040, 0x3100), (0x3099, 0x309B),
    (0xFB00, 0xFB50), (0x11100, 0x11400), (0x1D150, 0x1D1F0), (0x0, 0xD800), (0xE000, 0x110000)]

  // The same numbers as in main.go.
  class Dice {
    var seed: uint64

    constructor () ensures seed < 0x8000_0000 { seed := 1; }

    method Next(below: uint32) returns (r: uint32)
      requires below > 0 && seed < 0x8000_0000
      modifies this
      ensures seed < 0x8000_0000 && r < below
    {
      seed := (seed * 1103515245 + 12345) % 0x8000_0000;
      r := (seed / 256 % below as uint64) as uint32;
    }
  }

  method {:test} TextsAreAsInGo() {
    var sum := new Sum();
    var dice := new Dice();
    var places := Places;
    for k := 0 to 200_000
      invariant sum.Valid() && fresh(sum) && fresh(dice) && dice.seed < 0x8000_0000
    {
      var n := dice.Next(12);
      var s, t := "", "";
      for i := 0 to n + 1
        invariant sum.Valid() && dice.seed < 0x8000_0000
      {
        var place := dice.Next(24);
        var (from, to) := places[place];
        expect from < to && (to <= 0xD800 || 0xE000 <= from < to <= 0x11_0000);
        var more := dice.Next(to - from);
        s := s + [(from + more) as char];
      }
      sum.Forms(s);
      expect |s| < 100;
      sum.Kind(|s| as uint64);
      for i := 0 to |s|
        invariant sum.Valid() && dice.seed < 0x8000_0000
      {
        var lower := dice.Next(2);
        t := t + [if lower == 0 then Unicode.LowerOf(s[i]) else s[i]];
      }
      sum.Same(if Unicode.SameFold(s, t) then 1 else 0);
    }
    sum.Compare(OfTexts);
  }
}
