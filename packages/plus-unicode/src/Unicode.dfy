// Plus.Unicode: normal forms, case folding, small letters, and what a character is, as Unicode 17.0 says. Pure and verified.
//
//   Unicode.Nfc("e\U{301}") == "é"          Unicode.Fold("Straße") == "strasse"
//   Unicode.Nfd("é") == "e\U{301}"          Unicode.SameFold("ÑU", "ñu")
module Plus.Unicode {
  import opened Std.BoundedInts
  import opened Buffers
  import Tables = UnicodeTables
  import Forms = UnicodeForms

  // ---------------------------------------------------------------- normal forms

  // Each character taken apart as far as it goes, and the marks behind a letter in their order (NFD).
  function Nfd(s: string): string { Forms.Nfd(s) }

  // The same, with what belongs together in one character again (NFC): the usual form of texts.
  function Nfc(s: string): string { Forms.Nfc(s) }

  // The combining class: 0 for letters and all else that is no mark, 230 for most accents. NFD sorts marks by it.
  function CombiningClass(c: char): uint8 { Forms.ClassOf(c) }

  // All characters that c is in NFD before they are sorted; [c] for most.
  function Decomposed(c: char): string { Forms.Decomposed(c) }

  // ---------------------------------------------------------------- capital and small letters

  // One character in small letters, as one character: 'É' to 'é'.
  function LowerOf(c: char): char {
    if c < '\U{80}' then if 'A' <= c <= 'Z' then (c as uint32 + 32) as char else c
    else Tables.Lower(c as uint32) as char
  }

  // The character that stands for c and all that differ from it only in being a capital or small letter: 'k' for 'K', 'k' and the sign for kelvin.
  function FoldOf(c: char): char {
    if c < '\U{80}' then if 'A' <= c <= 'Z' then (c as uint32 + 32) as char else c
    else Tables.FoldSimple(c as uint32) as char
  }

  // The same in full: "ss" for 'ß'.
  function FullFoldOf(c: char): string {
    var one := FullFoldAsOne(c);
    if one == '\0' && c != '\0' then Tables.FoldLong(c as uint32) else [one]
  }

  // '\0': it becomes several.
  function FullFoldAsOne(c: char): char {
    if c < '\U{80}' then if 'A' <= c <= 'Z' then (c as uint32 + 32) as char else c
    else Tables.FoldFull(c as uint32) as char
  }

  // For comparing texts: without the difference of capital and small letters. "Straße" becomes "strasse". No normal form: for
  // texts from different sources, Fold(Nfd(s)).
  function Fold(s: string): string {
    if |s| == 0 then "" else Fold(s[..|s| - 1]) + FullFoldOf(s[|s| - 1])
  } by method {
    hide Fold, FullFoldOf;
    var n := Size(s);
    var i: uint32 := 0;
    assert Fold(s[..0]) == "" by { reveal Fold; }
    while i < n && FullFoldAsOne(s[i]) == s[i]
      invariant i <= n && Fold(s[..i]) == s[..i]
    {
      FoldLast(s, i as nat);
      assert FullFoldOf(s[i]) == [s[i]] by { reveal FullFoldOf; }
      i := i + 1;
    }
    assert s[..n] == s;
    if i == n { return s; }
    var all := FoldFrom(s, i, n);
    return all;
  }

  // s[..from] stays as it is.
  method FoldFrom(s: string, from: uint32, n: uint32) returns (all: string)
    requires from as int <= n as int == |s| <= Most && Fold(s[..from]) == s[..from]
    ensures all == Fold(s)
  {
    hide Fold, FullFoldOf;
    var out := new Buffer<char>(32);
    out.PutPart(s, 0, from);
    assert s[0..from] == s[..from];
    for i: uint32 := from to n
      invariant out.Valid() && fresh(out.Own()) && out.all == Fold(s[..i])
    {
      FoldLast(s, i as nat);
      PutFolded(out, s[i]);
    }
    assert s[..n] == s;
    all := out.Contents();
  }

  method PutFolded(out: Buffer<char>, c: char)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + FullFoldOf(c)
  {
    var one := FullFoldAsOne(c);
    if one == '\0' && c != '\0' { out.PutAll(Tables.FoldLong(c as uint32)); } else { out.Put(one); }
  }

  lemma FoldLast(s: string, i: nat)
    requires i < |s|
    ensures Fold(s[..i + 1]) == Fold(s[..i]) + FullFoldOf(s[i]) && s[..i + 1] == s[..i] + [s[i]]
  { assert s[..i + 1][..i] == s[..i]; }

  // In small letters, character by character: what is long in capital letters stays as long.
  function Lower(s: string): (r: string)
    ensures |r| == |s| && forall i | 0 <= i < |s| :: r[i] == LowerOf(s[i])
  {
    if |s| == 0 then "" else Lower(s[..|s| - 1]) + [LowerOf(s[|s| - 1])]
  } by method {
    var n := Size(s);
    var i: uint32 := 0;
    while i < n && LowerOf(s[i]) == s[i]
      invariant i <= n && forall k | 0 <= k < i :: LowerOf(s[k]) == s[k]
    { i := i + 1; }
    if i == n { assert s == Lower(s); return s; }
    var a := new char[n];
    for k: uint32 := 0 to i
      invariant a[..k] == s[..k]
    { a[k] := s[k]; }
    assert forall k | 0 <= k < i :: a[k] == a[..i][k] == s[k];
    for k: uint32 := i to n
      invariant forall m | 0 <= m < k :: a[m] == LowerOf(s[m])
    { a[k] := LowerOf(s[k]); }
    assert a[..n] == Lower(s);
    return a[..n];
  }

  // Equal but for capital and small letters, character by character: 'ß' and "ss" are not. For those compare Fold of both.
  predicate SameFold(a: string, b: string) {
    |a| == |b| && forall i | 0 <= i < |a| :: FoldOf(a[i]) == FoldOf(b[i])
  } by method {
    var n := Size(a);
    var ofB := Size(b);
    if n != ofB { return false; }
    for i: uint32 := 0 to n
      invariant forall k | 0 <= k < i :: FoldOf(a[k]) == FoldOf(b[k])
    { if a[i] != b[i] && FoldOf(a[i]) != FoldOf(b[i]) { return false; } }
    return true;
  }

  // ---------------------------------------------------------------- what a character is

  // White space: ' ', a line end, a tab, and what is like them in other scripts, as the space that does not break (White_Space).
  predicate IsSpace(c: char) { if c < '\U{80}' then c == ' ' || '\t' <= c <= '\r' else Tables.IsSpace(c as uint32) }

  // A control character: U+0000 to U+001F, and U+007F to U+009F (category Cc).
  predicate IsControl(c: char) { c < ' ' || '\U{7F}' <= c < '\U{A0}' }

  // A mark that is drawn with the character before it: accents, points of Hebrew (category Mn).
  predicate IsMark(c: char) { c >= '\U{300}' && Tables.IsMark(c as uint32) }

  // '.', '-', '(', '«' ... (categories P*). Not '+', '$' or '^', which are signs.
  predicate IsPunctuation(c: char) { Tables.IsPunctuation(c as uint32) }

  // A letter of any script (categories L*).
  predicate IsLetter(c: char) { if c < '\U{80}' then 'a' <= c <= 'z' || 'A' <= c <= 'Z' else Tables.IsLetter(c as uint32) }

  // A capital letter (category Lu).
  predicate IsUpper(c: char) { if c < '\U{80}' then 'A' <= c <= 'Z' else Tables.IsUpper(c as uint32) }

  // A small letter (category Ll).
  predicate IsLower(c: char) { if c < '\U{80}' then 'a' <= c <= 'z' else Tables.IsLower(c as uint32) }

  // A digit from 0 to 9 in any script (category Nd).
  predicate IsDigit(c: char) { if c < '\U{80}' then '0' <= c <= '9' else Tables.IsDigit(c as uint32) }

  // ---------------------------------------------------------------- proved

  ghost predicate IsAscii(s: string) { forall c | c in s :: c < '\U{80}' }

  // Nothing of ASCII changes in the normal forms.
  lemma AsciiStays(s: string)
    requires IsAscii(s)
    ensures Nfd(s) == s && Nfc(s) == s
  { Forms.LatinStays(s); }

  // The short answers for ASCII are those of the tables.
  lemma AsciiIsAsInTables(c: char)
    requires c < '\U{80}'
    ensures var n := c as uint32;
            && LowerOf(c) as uint32 == Tables.Lower(n) && FoldOf(c) as uint32 == Tables.FoldSimple(n) && FullFoldAsOne(c) as uint32 == Tables.FoldFull(n)
            && IsSpace(c) == Tables.IsSpace(n) && !Tables.IsMark(n) && IsLetter(c) == Tables.IsLetter(n)
            && IsUpper(c) == Tables.IsUpper(n) && IsLower(c) == Tables.IsLower(n) && IsDigit(c) == Tables.IsDigit(n)
  {}

  // And there, folding and small letters are the same.
  lemma AsciiFolds(s: string)
    requires IsAscii(s)
    ensures Fold(s) == Lower(s) && IsAscii(Lower(s))
  {
    if |s| > 0 {
      var before := s[..|s| - 1];
      forall c | c in before ensures c < '\U{80}' { assert c in s; }
      AsciiFolds(before);
      assert s[|s| - 1] in s;
    }
  }

  // The marks behind each letter are in order: a class is never above the next one, unless that is 0.
  lemma NfdIsOrdered(s: string)
    ensures var r := Nfd(s); forall i | 0 < i < |r| :: CombiningClass(r[i]) == 0 || CombiningClass(r[i - 1]) <= CombiningClass(r[i])
  {
    Forms.OrderedIsOrdered(Forms.Decompose(s));
    var r := Nfd(s);
    forall i | 0 < i < |r| ensures CombiningClass(r[i]) == 0 || CombiningClass(r[i - 1]) <= CombiningClass(r[i]) { assert Forms.Stays(r[i - 1], r[i]); }
  }

  // Sorting loses nothing, and adds nothing.
  lemma NfdHasAll(s: string)
    ensures multiset(Nfd(s)) == multiset(Forms.Decompose(s))
  { Forms.OrderedKeepsAll(Forms.Decompose(s)); }

  // Marks of one class stay in their order, and behind their letter.
  lemma NfdIsStable(s: string, class_: uint8)
    ensures Forms.Only(Nfd(s), class_) == Forms.Only(Forms.Decompose(s), class_)
  { Forms.OrderedIsStable(Forms.Decompose(s), class_); }

  lemma NfdTwice(s: string)
    ensures Nfd(Nfd(s)) == Nfd(s)
  { Forms.NfdTwice(s); }

  lemma NfcTwice(s: string)
    ensures Nfc(Nfc(s)) == Nfc(s)
  { Forms.NfcTwice(s); }

  // NFC only writes the same in another way, and it does not matter which of the two forms was first.
  lemma NfcKeepsMeaning(s: string)
    ensures Nfd(Nfc(s)) == Nfd(s) && Nfc(Nfd(s)) == Nfc(s)
  {
    Forms.NfcKeepsMeaning(s);
    Forms.NfdTwice(s);
  }

  // So texts can be compared in either of them.
  lemma SameInBoth(a: string, b: string)
    ensures Nfd(a) == Nfd(b) <==> Nfc(a) == Nfc(b)
  { Forms.SameInBoth(a, b); }

  // A syllable of Hangul is one character in NFC, and its two or three letters in NFD.
  lemma Hangul(c: char)
    requires '\U{AC00}' <= c < '\U{D7A4}'
    ensures Nfc([c]) == [c]
    ensures var i := c as int - 0xAC00; var first, vowel := (0x1100 + i / 588) as char, (0x1161 + i % 588 / 28) as char;
            && Nfd([c]) == [first, vowel] + (if i % 28 == 0 then "" else [(0x11A7 + i % 28) as char])
            && Nfc(Nfd([c])) == [c]
  { Forms.Hangul(c); }
}
