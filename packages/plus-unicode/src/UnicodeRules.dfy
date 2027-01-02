// The rules for single characters on which Plus.UnicodeForms is built: the tables and, by calculation, the syllables of Hangul.
// Characters are numbers here, and 0 means that there is none: no character of the tables has to do with U+0000.
module Plus.UnicodeRules {
  import opened Std.BoundedInts
  import opened UnicodeTables

  predicate IsScalar(c: uint32) { c < 0xD800 || 0xE000 <= c < 0x11_0000 }

  // The 11,172 syllables of Hangul, each one of 19 first letters, 21 vowels, and one of 27 last letters or none.
  predicate IsSyllable(c: uint32) { 0xAC00 <= c < 0xD7A4 }

  opaque function SyllableFirst(c: uint32): uint32
    requires IsSyllable(c)
  {
    var i := c - 0xAC00;
    if i % 28 != 0 then c - i % 28 else 0x1100 + i / 588
  }

  opaque function SyllableSecond(c: uint32): uint32
    requires IsSyllable(c)
  {
    var i := c - 0xAC00;
    if i % 28 != 0 then 0x11A7 + i % 28 else 0x1161 + i % 588 / 28
  }

  // One step of the canonical decomposition. 0: c has none.
  function FirstOf(c: uint32): uint32 { if IsSyllable(c) then SyllableFirst(c) else First(c) }

  // The second character of it. 0 when only one takes the place of c.
  function SecondOf(c: uint32): uint32 { if IsSyllable(c) then SyllableSecond(c) else Second(c) }

  // The character that a and b become. 0: they stay two.
  function Composite(a: uint32, b: uint32): uint32 {
    if b < 0x300 then 0
    else if 0x1161 <= b < 0x11C3 then
      if b < 0x1176 then if 0x1100 <= a < 0x1113 then 0xAC00 + (a - 0x1100) * 588 + (b - 0x1161) * 28 else 0
      else if b > 0x11A7 && IsSyllable(a) && (a - 0xAC00) % 28 == 0 then a + (b - 0x11A7) else 0
    else CompositeOf(a, b)
  }

  // The combining class (Canonical_Combining_Class). Marks with different ones do not touch each other: above, below.
  function Class(c: uint32): uint8 { var kind := Kind(c); if kind < 256 then kind as uint8 else 0 }

  // It starts anew, whatever is before it, and stays as it is in NFC.
  predicate IsSteady(c: uint32) { Kind(c) == 0 }

  // ---------------------------------------------------------------- what the tables keep

  // The first one is smaller than c, or has no parts itself, or only such: so each step has a lower rank.
  ghost function Rank(c: uint32): nat {
    if FirstOf(c) == 0 then 0 else if FirstOf(FirstOf(c)) == 0 then 1 else c as nat + 2
  }

  ghost predicate Holds(c: uint32) { LeadsOn(c) && ComesTogether(c) && IsInOrder(c) }

  // A step leads to characters, and not in a circle; the second one has no step of its own.
  ghost predicate LeadsOn(c: uint32) {
    var a, b := FirstOf(c), SecondOf(c);
    a != 0 ==> IsScalar(a) && IsScalar(b) && (b != 0 ==> FirstOf(b) == 0) && (FirstOf(a) == 0 || a < c || FirstOf(FirstOf(a)) == 0)
  }

  // For most it is only down, which is easier to see.
  ghost predicate LeadsDown(c: uint32) {
    var a, b := FirstOf(c), SecondOf(c);
    a != 0 ==> IsScalar(a) && IsScalar(b) && (b != 0 ==> FirstOf(b) == 0) && (FirstOf(a) == 0 || a < c)
  }

  // What is steady becomes itself again from its parts.
  ghost predicate ComesTogether(c: uint32) {
    var a, b := FirstOf(c), SecondOf(c);
    a != 0 && IsSteady(c) ==> b != 0 && IsSteady(a) && Composite(a, b) == c
  }

  // Its marks are in order.
  ghost predicate IsInOrder(c: uint32) {
    var a, b := FirstOf(c), SecondOf(c);
    a != 0 && IsSteady(c) ==> FirstOf(a) == 0 || Class(b) == 0 || Class(SecondOf(a)) <= Class(b)
  }

  // What a and b become has them as its parts, and b is not steady.
  ghost predicate Joins(a: uint32, b: uint32, both: uint32) {
    both != 0 ==> IsScalar(both) && a != 0 && FirstOf(both) == a && SecondOf(both) == b && !IsSteady(b)
  }
}
