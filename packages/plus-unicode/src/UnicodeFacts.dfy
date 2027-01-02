// Made by scripts/make-unicode.py. Do not change it by hand.
// From the Unicode Character Database, version 17.0.0. Copyright 1991-2027 Unicode, Inc., under the Unicode License V3: https://www.unicode.org/license.txt
// What the tables have to keep, so that the theorems of Plus.UnicodeForms hold: one lemma for each piece of a table.
module Plus.UnicodeFacts {
  import opened Std.BoundedInts
  import opened UnicodeTables
  import opened UnicodeRules

  predicate IsIdeograph(c: uint32) { 0x3400 <= c < 0xA000 || 0x2_0000 <= c < 0x2_F800 }

  ghost predicate IsForIdeograph(c: uint32) { FirstOf(c) != 0 ==> SecondOf(c) == 0 && IsIdeograph(FirstOf(c)) && !IsSteady(c) }

  lemma IdeographHasNoParts(c: uint32)
    requires IsIdeograph(c)
    ensures FirstOf(c) == 0
  {
    reveal First(), FirstFrom11938(), FirstFrom30D2();
  }

  lemma LatinIsPlain(c: uint32)
    ensures c < 0x300 ==> Kind(c) == 0
    ensures c < 0xC0 ==> First(c) == 0
  {
    reveal First(), FirstFrom0000(), Kind(), KindFrom0000();
  }

  // The letters of Hangul and its syllables.
  lemma HangulIsPlain(c: uint32)
    ensures 0x1100 <= c < 0x1200 ==> FirstOf(c) == 0 && Class(c) == 0
    ensures IsSyllable(c) ==> Kind(c) == 0
  {
    reveal First(), FirstFrom0FAD(), Kind(), KindFrom1039(), KindFromA953();
  }

  lemma Leads0000(c: uint32)
    requires 0 <= c < 0xEC
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), Second(), SecondFrom0000(), SecondFrom00D7();
  }

  lemma Together0000(c: uint32)
    requires 0 <= c < 0xEC
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0000(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), With0300(),
    With0300From0000(), With0301(), With0301From0000(), With0302(), With0302From0000(), With0302From0065(), With0303(), With0303From0000(), With0308(),
    With0308From0000(), With030A(), With0327();
  }

  lemma InOrder0000(c: uint32)
    requires 0 <= c < 0xEC
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7();
  }

  lemma FirstFrom0000Holds(c: uint32)
    requires 0 <= c < 0xEC
    ensures Holds(c)
  {
    Leads0000(c); Together0000(c); InOrder0000(c);
  }

  lemma Leads00EC(c: uint32)
    requires 0xEC <= c < 0x109
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), Second(), SecondFrom00D7(), SecondFrom00F1();
  }

  lemma Together00EC(c: uint32)
    requires 0xEC <= c < 0x109
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom00EC(), Kind(), KindFrom0000(), Second(), SecondFrom00D7(), SecondFrom00F1(), With0300(),
    With0300From0000(), With0301(), With0301From0000(), With0301From0075(), With0302(), With0302From0000(), With0302From0065(), With0303(),
    With0303From0000(), With0304(), With0304From0000(), With0306(), With0306From0000(), With0308(), With0308From0000(), With0328();
  }

  lemma InOrder00EC(c: uint32)
    requires 0xEC <= c < 0x109
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), Kind(), KindFrom0000(), Second(), SecondFrom00D7(), SecondFrom00F1();
  }

  lemma FirstFrom00ECHolds(c: uint32)
    requires 0xEC <= c < 0x109
    ensures Holds(c)
  {
    Leads00EC(c); Together00EC(c); InOrder00EC(c);
  }

  lemma Leads0109(c: uint32)
    requires 0x109 <= c < 0x11B
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0109(), FirstFrom0220(), Second(), SecondFrom00F1(), SecondFrom0116();
  }

  lemma Together0109(c: uint32)
    requires 0x109 <= c < 0x11B
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0109(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(), With0302(),
    With0302From0000(), With0304(), With0304From0000(), With0306(), With0306From0000(), With0307(), With0307From0000(), With030C(), With030CFrom0000(),
    With030CFrom0064(), With0328();
  }

  lemma InOrder0109(c: uint32)
    requires 0x109 <= c < 0x11B
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0109(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116();
  }

  lemma FirstFrom0109Holds(c: uint32)
    requires 0x109 <= c < 0x11B
    ensures Holds(c)
  {
    Leads0109(c); Together0109(c); InOrder0109(c);
  }

  lemma Leads011B(c: uint32)
    requires 0x11B <= c < 0x12E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom011B(), FirstFrom0220(), Second(), SecondFrom0116();
  }

  lemma Together011B(c: uint32)
    requires 0x11B <= c < 0x12E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom011B(), Kind(), KindFrom0000(), Second(), SecondFrom0116(), With0302(),
    With0302From0000(), With0302From0065(), With0303(), With0303From0000(), With0304(), With0304From0000(), With0306(), With0306From0000(), With0307(),
    With0307From0000(), With0307From0067(), With030C(), With030CFrom0064(), With0327();
  }

  lemma InOrder011B(c: uint32)
    requires 0x11B <= c < 0x12E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom011B(), Kind(), KindFrom0000(), Second(), SecondFrom0116();
  }

  lemma FirstFrom011BHolds(c: uint32)
    requires 0x11B <= c < 0x12E
    ensures Holds(c)
  {
    Leads011B(c); Together011B(c); InOrder011B(c);
  }

  lemma Leads012E(c: uint32)
    requires 0x12E <= c < 0x144
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom012E(), FirstFrom0220(), Second(), SecondFrom0116();
  }

  lemma Together012E(c: uint32)
    requires 0x12E <= c < 0x144
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom012E(), Kind(), KindFrom0000(), Second(), SecondFrom0116(), With0301(),
    With0301From0000(), With0302(), With0302From0000(), With0302From0065(), With0307(), With0307From0000(), With030C(), With030CFrom0000(),
    With030CFrom0064(), With0327(), With0328();
  }

  lemma InOrder012E(c: uint32)
    requires 0x12E <= c < 0x144
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom012E(), Kind(), KindFrom0000(), Second(), SecondFrom0116();
  }

  lemma FirstFrom012EHolds(c: uint32)
    requires 0x12E <= c < 0x144
    ensures Holds(c)
  {
    Leads012E(c); Together012E(c); InOrder012E(c);
  }

  lemma Leads0144(c: uint32)
    requires 0x144 <= c < 0x159
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0144(), FirstFrom0220(), Second(), SecondFrom0116(), SecondFrom0147();
  }

  lemma Together0144(c: uint32)
    requires 0x144 <= c < 0x159
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0144(), Kind(), KindFrom0000(), Second(), SecondFrom0116(), SecondFrom0147(), With0301(),
    With0301From0000(), With0304(), With0304From0000(), With0306(), With0306From0000(), With030B(), With030C(), With030CFrom0000(), With030CFrom0064(),
    With0327();
  }

  lemma InOrder0144(c: uint32)
    requires 0x144 <= c < 0x159
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0144(), Kind(), KindFrom0000(), Second(), SecondFrom0116(), SecondFrom0147();
  }

  lemma FirstFrom0144Holds(c: uint32)
    requires 0x144 <= c < 0x159
    ensures Holds(c)
  {
    Leads0144(c); Together0144(c); InOrder0144(c);
  }

  lemma Leads0159(c: uint32)
    requires 0x159 <= c < 0x16B
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), FirstFrom0220(), Second(), SecondFrom0147();
  }

  lemma Together0159(c: uint32)
    requires 0x159 <= c < 0x16B
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0159(), Kind(), KindFrom0000(), Second(), SecondFrom0147(), With0301(),
    With0301From0000(), With0302(), With0302From0000(), With0302From0065(), With0303(), With0303From0000(), With0304(), With0304From0000(), With030C(),
    With030CFrom0000(), With030CFrom0064(), With0327();
  }

  lemma InOrder0159(c: uint32)
    requires 0x159 <= c < 0x16B
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), Kind(), KindFrom0000(), Second(), SecondFrom0147();
  }

  lemma FirstFrom0159Holds(c: uint32)
    requires 0x159 <= c < 0x16B
    ensures Holds(c)
  {
    Leads0159(c); Together0159(c); InOrder0159(c);
  }

  lemma Leads016B(c: uint32)
    requires 0x16B <= c < 0x17D
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom016B(), FirstFrom0220(), Second(), SecondFrom0147(), SecondFrom0179();
  }

  lemma Together016B(c: uint32)
    requires 0x16B <= c < 0x17D
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom016B(), Kind(), KindFrom0000(), Second(), SecondFrom0147(), SecondFrom0179(), With0301(),
    With0301From0000(), With0301From0075(), With0302(), With0302From0000(), With0302From0065(), With0304(), With0304From0000(), With0306(),
    With0306From0000(), With0307(), With0307From0000(), With0307From0067(), With0308(), With0308From0000(), With030A(), With030B(), With0328();
  }

  lemma InOrder016B(c: uint32)
    requires 0x16B <= c < 0x17D
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom016B(), Kind(), KindFrom0000(), Second(), SecondFrom0147(), SecondFrom0179();
  }

  lemma FirstFrom016BHolds(c: uint32)
    requires 0x16B <= c < 0x17D
    ensures Holds(c)
  {
    Leads016B(c); Together016B(c); InOrder016B(c);
  }

  lemma Leads017D(c: uint32)
    requires 0x17D <= c < 0x1D5
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom0220(), Second(), SecondFrom0179();
  }

  lemma Together017D(c: uint32)
    requires 0x17D <= c < 0x1D5
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom017D(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), With030C(),
    With030CFrom0000(), With030CFrom0064(), With031B();
  }

  lemma InOrder017D(c: uint32)
    requires 0x17D <= c < 0x1D5
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), Kind(), KindFrom0000(), Second(), SecondFrom0179();
  }

  lemma FirstFrom017DHolds(c: uint32)
    requires 0x17D <= c < 0x1D5
    ensures Holds(c)
  {
    Leads017D(c); Together017D(c); InOrder017D(c);
  }

  lemma Leads01D5(c: uint32)
    requires 0x1D5 <= c < 0x1E8
    ensures LeadsOn(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom01D5(), FirstFrom0220(), Second(), SecondFrom0179();
  }

  lemma Together01D5(c: uint32)
    requires 0x1D5 <= c < 0x1E8
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom01D5(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), With0300(),
    With0300From00CB(), With0301(), With0301From00DC(), With0304(), With0304From0000(), With0304From00E7(), With030C(), With030CFrom0000(),
    With030CFrom0064();
  }

  lemma InOrder01D5(c: uint32)
    requires 0x1D5 <= c < 0x1E8
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom01D5(), FirstFrom0220(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom00F1(), SecondFrom0179(), SecondFrom01FA();
  }

  lemma FirstFrom01D5Holds(c: uint32)
    requires 0x1D5 <= c < 0x1E8
    ensures Holds(c)
  {
    Leads01D5(c); Together01D5(c); InOrder01D5(c);
  }

  lemma Leads01E8(c: uint32)
    requires 0x1E8 <= c < 0x1FC
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom01E8(), FirstFrom0220(), Second(), SecondFrom0179(), SecondFrom01FA();
  }

  lemma Together01E8(c: uint32)
    requires 0x1E8 <= c < 0x1FC
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom01E8(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), SecondFrom01FA(), With0300(),
    With0300From0000(), With0301(), With0301From0000(), With0301From0075(), With0301From00DC(), With0304(), With0304From00E7(), With030C(),
    With030CFrom0000(), With030CFrom0064(), With0328();
  }

  lemma InOrder01E8(c: uint32)
    requires 0x1E8 <= c < 0x1FC
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom01E8(), FirstFrom0220(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom0179(), SecondFrom01FA();
  }

  lemma FirstFrom01E8Holds(c: uint32)
    requires 0x1E8 <= c < 0x1FC
    ensures Holds(c)
  {
    Leads01E8(c); Together01E8(c); InOrder01E8(c);
  }

  lemma Leads01FC(c: uint32)
    requires 0x1FC <= c < 0x20E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom01FC(), FirstFrom0220(), Second(), SecondFrom01FA();
  }

  lemma Together01FC(c: uint32)
    requires 0x1FC <= c < 0x20E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom01FC(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), With0301(),
    With0301From0075(), With0301From00DC(), With030F(), With0311();
  }

  lemma InOrder01FC(c: uint32)
    requires 0x1FC <= c < 0x20E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom01FC(), Kind(), KindFrom0000(), Second(), SecondFrom01FA();
  }

  lemma FirstFrom01FCHolds(c: uint32)
    requires 0x1FC <= c < 0x20E
    ensures Holds(c)
  {
    Leads01FC(c); Together01FC(c); InOrder01FC(c);
  }

  lemma Leads020E(c: uint32)
    requires 0x20E <= c < 0x220
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom020E(), FirstFrom0220(), Second(), SecondFrom01FA();
  }

  lemma Together020E(c: uint32)
    requires 0x20E <= c < 0x220
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom020E(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), With030C(),
    With030CFrom0000(), With030CFrom0064(), With030F(), With0311(), With0326();
  }

  lemma InOrder020E(c: uint32)
    requires 0x20E <= c < 0x220
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom020E(), Kind(), KindFrom0000(), Second(), SecondFrom01FA();
  }

  lemma FirstFrom020EHolds(c: uint32)
    requires 0x20E <= c < 0x220
    ensures Holds(c)
  {
    Leads020E(c); Together020E(c); InOrder020E(c);
  }

  lemma Leads0220(c: uint32)
    requires 0x220 <= c < 0x342
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), Second(), SecondFrom01FA();
  }

  lemma Together0220(c: uint32)
    requires 0x220 <= c < 0x342
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0220(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), With0304(),
    With0304From0000(), With0304From00E7(), With0307(), With0307From0000(), With0307From0067(), With0327();
  }

  lemma InOrder0220(c: uint32)
    requires 0x220 <= c < 0x342
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00F1(),
    SecondFrom01FA();
  }

  lemma FirstFrom0220Holds(c: uint32)
    requires 0x220 <= c < 0x342
    ensures Holds(c)
  {
    Leads0220(c); Together0220(c); InOrder0220(c);
  }

  lemma Leads0342(c: uint32)
    requires 0x342 <= c < 0x38E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), Second(), SecondFrom01FA(), SecondFrom0345();
  }

  lemma Together0342(c: uint32)
    requires 0x342 <= c < 0x38E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0342(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom01FA(),
    SecondFrom0345(), With0301(), With0301From0075(), With0301From014C();
  }

  lemma InOrder0342(c: uint32)
    requires 0x342 <= c < 0x38E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0342(), FirstFrom038E(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom01FA(), SecondFrom0345();
  }

  lemma FirstFrom0342Holds(c: uint32)
    requires 0x342 <= c < 0x38E
    ensures Holds(c)
  {
    Leads0342(c); Together0342(c); InOrder0342(c);
  }

  lemma Leads038E(c: uint32)
    requires 0x38E <= c < 0x3D3
    ensures LeadsOn(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom038E(), Second(), SecondFrom0345();
  }

  lemma Together038E(c: uint32)
    requires 0x38E <= c < 0x3D3
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom038E(), Kind(), KindFrom035B(), Second(), SecondFrom0345(), With0301(),
    With0301From014C(), With0308(), With0308From0000();
  }

  lemma InOrder038E(c: uint32)
    requires 0x38E <= c < 0x3D3
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom0345();
  }

  lemma FirstFrom038EHolds(c: uint32)
    requires 0x38E <= c < 0x3D3
    ensures Holds(c)
  {
    Leads038E(c); Together038E(c); InOrder038E(c);
  }

  lemma Leads03D3(c: uint32)
    requires 0x3D3 <= c < 0x452
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom038E(), FirstFrom03D3(), Second(), SecondFrom0345(), SecondFrom0408();
  }

  lemma Together03D3(c: uint32)
    requires 0x3D3 <= c < 0x452
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom03D3(), Kind(), KindFrom035B(), Second(), SecondFrom0345(), SecondFrom0408(), With0300(),
    With0300From03A0(), With0301(), With0301From014C(), With0306(), With0306From0399(), With0308(), With0308From03C6();
  }

  lemma InOrder03D3(c: uint32)
    requires 0x3D3 <= c < 0x452
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom03D3(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom0345(), SecondFrom0408();
  }

  lemma FirstFrom03D3Holds(c: uint32)
    requires 0x3D3 <= c < 0x452
    ensures Holds(c)
  {
    Leads03D3(c); Together03D3(c); InOrder03D3(c);
  }

  lemma Leads0452(c: uint32)
    requires 0x452 <= c < 0x4D3
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom03D3(), FirstFrom0452(), Second(), SecondFrom0408(), SecondFrom04D0();
  }

  lemma Together0452(c: uint32)
    requires 0x452 <= c < 0x4D3
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom0452(), Kind(), KindFrom035B(), Second(), SecondFrom0408(), SecondFrom04D0(), With0300(),
    With0300From03A0(), With0301(), With0301From0433(), With0306(), With0306From0399(), With0308(), With0308From03C6(), With030F();
  }

  lemma InOrder0452(c: uint32)
    requires 0x452 <= c < 0x4D3
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom03D3(), FirstFrom0452(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom0408(), SecondFrom04D0();
  }

  lemma FirstFrom0452Holds(c: uint32)
    requires 0x452 <= c < 0x4D3
    ensures Holds(c)
  {
    Leads0452(c); Together0452(c); InOrder0452(c);
  }

  lemma Leads04D3(c: uint32)
    requires 0x4D3 <= c < 0x4E7
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom03D3(), FirstFrom04D3(), Second(), SecondFrom04D0();
  }

  lemma Together04D3(c: uint32)
    requires 0x4D3 <= c < 0x4E7
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom04D3(), Kind(), KindFrom035B(), Second(), SecondFrom04D0(), With0304(),
    With0304From00E7(), With0306(), With0306From0399(), With0308(), With0308From03C6();
  }

  lemma InOrder04D3(c: uint32)
    requires 0x4D3 <= c < 0x4E7
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom03D3(), FirstFrom04D3(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom04D0();
  }

  lemma FirstFrom04D3Holds(c: uint32)
    requires 0x4D3 <= c < 0x4E7
    ensures Holds(c)
  {
    Leads04D3(c); Together04D3(c); InOrder04D3(c);
  }

  lemma Leads04E7(c: uint32)
    requires 0x4E7 <= c < 0x622
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom03D3(), FirstFrom04E7(), Second(), SecondFrom04D0();
  }

  lemma Together04E7(c: uint32)
    requires 0x4E7 <= c < 0x622
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom04E7(), Kind(), KindFrom035B(), Second(), SecondFrom04D0(), With0304(),
    With0304From00E7(), With0308(), With0308From03C6(), With030B();
  }

  lemma InOrder04E7(c: uint32)
    requires 0x4E7 <= c < 0x622
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom03D3(), FirstFrom04E7(), Kind(), KindFrom0000(), KindFrom035B(), Second(), SecondFrom04D0();
  }

  lemma FirstFrom04E7Holds(c: uint32)
    requires 0x4E7 <= c < 0x622
    ensures Holds(c)
  {
    Leads04E7(c); Together04E7(c); InOrder04E7(c);
  }

  lemma Leads0622(c: uint32)
    requires 0x622 <= c < 0x958
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0622(), Second(), SecondFrom04D0(), SecondFrom06C1();
  }

  lemma Together0622(c: uint32)
    requires 0x622 <= c < 0x958
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom0622(), Kind(), KindFrom05C5(), KindFrom0671(), KindFrom085C(), Second(),
    SecondFrom04D0(), SecondFrom06C1(), With0653(), With0654(), With0655(), With093C();
  }

  lemma InOrder0622(c: uint32)
    requires 0x622 <= c < 0x958
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0622(), Kind(), KindFrom05C5(), KindFrom0671(), KindFrom085C(), KindFrom093C(), Second(), SecondFrom04D0(), SecondFrom06C1();
  }

  lemma FirstFrom0622Holds(c: uint32)
    requires 0x622 <= c < 0x958
    ensures Holds(c)
  {
    Leads0622(c); Together0622(c); InOrder0622(c);
  }

  lemma Leads0958(c: uint32)
    requires 0x958 <= c < 0xA36
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0622(), FirstFrom0958(), FirstFrom0A36(), Second(), SecondFrom06C1();
  }

  lemma Together0958(c: uint32)
    requires 0x958 <= c < 0xA36
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom0958(), Kind(), KindFrom093C(), Second(), SecondFrom06C1(), With09BE(), With09D7();
  }

  lemma InOrder0958(c: uint32)
    requires 0x958 <= c < 0xA36
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0958(), Kind(), KindFrom093C(), Second(), SecondFrom06C1();
  }

  lemma FirstFrom0958Holds(c: uint32)
    requires 0x958 <= c < 0xA36
    ensures Holds(c)
  {
    Leads0958(c); Together0958(c); InOrder0958(c);
  }

  lemma Leads0A36(c: uint32)
    requires 0xA36 <= c < 0xBCA
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0958(), FirstFrom0A36(), FirstFrom0BCA(), Second(), SecondFrom06C1(), SecondFrom0A59();
  }

  lemma Together0A36(c: uint32)
    requires 0xA36 <= c < 0xBCA
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), CompositeOfFrom0BD7(), First(), FirstFrom0A36(), Kind(), KindFrom0A34(), Second(), SecondFrom06C1(),
    SecondFrom0A59(), With0B3E(), With0B56(), With0B57(), With0BD7();
  }

  lemma InOrder0A36(c: uint32)
    requires 0xA36 <= c < 0xBCA
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0A36(), Kind(), KindFrom0A34(), KindFrom0BBE(), Second(), SecondFrom06C1(), SecondFrom0A59();
  }

  lemma FirstFrom0A36Holds(c: uint32)
    requires 0xA36 <= c < 0xBCA
    ensures Holds(c)
  {
    Leads0A36(c); Together0A36(c); InOrder0A36(c);
  }

  lemma Leads0BCA(c: uint32)
    requires 0xBCA <= c < 0xDDB
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0A36(), FirstFrom0BCA(), Second(), SecondFrom0A59(), SecondFrom0CCB();
  }

  lemma Together0BCA(c: uint32)
    requires 0xBCA <= c < 0xDDB
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), CompositeOfFrom0BD7(), First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), KindFrom0D4D(), Second(),
    SecondFrom0A59(), SecondFrom0CCB(), With0BBE(), With0BD7(), With0C56(), With0CC2(), With0CD5(), With0CD6(), With0D3E(), With0D57(), With0DCA();
  }

  lemma InOrder0BCA(c: uint32)
    requires 0xBCA <= c < 0xDDB
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0A36(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), KindFrom0D4D(), Second(), SecondFrom0A59(), SecondFrom0CCB();
  }

  lemma FirstFrom0BCAHolds(c: uint32)
    requires 0xBCA <= c < 0xDDB
    ensures Holds(c)
  {
    Leads0BCA(c); Together0BCA(c); InOrder0BCA(c);
  }

  lemma Leads0DDB(c: uint32)
    requires 0xDDB <= c < 0xF73
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0BCA(), FirstFrom0DDB(), FirstFrom0FAD(), Second(), SecondFrom0CCB();
  }

  lemma Together0DDB(c: uint32)
    requires 0xDDB <= c < 0xF73
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom0DDB(), Kind(), KindFrom0D4D(), KindFrom0F38(), Second(), SecondFrom0CCB(), With0DCA(),
    With0DCF(), With0DDF();
  }

  lemma InOrder0DDB(c: uint32)
    requires 0xDDB <= c < 0xF73
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0BCA(), FirstFrom0DDB(), Kind(), KindFrom0D4D(), KindFrom0F38(), Second(), SecondFrom0CCB();
  }

  lemma FirstFrom0DDBHolds(c: uint32)
    requires 0xDDB <= c < 0xF73
    ensures Holds(c)
  {
    Leads0DDB(c); Together0DDB(c); InOrder0DDB(c);
  }

  lemma Leads0F73(c: uint32)
    requires 0xF73 <= c < 0xFAD
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0DDB(), FirstFrom0F73(), FirstFrom0FAD(), Second(), SecondFrom0CCB(), SecondFrom0F74();
  }

  lemma Together0F73(c: uint32)
    requires 0xF73 <= c < 0xFAD
    ensures ComesTogether(c)
  {
    reveal First(), FirstFrom0F73(), Kind(), KindFrom0F38(), KindFrom0F80(), Second(), SecondFrom0CCB(), SecondFrom0F74();
  }

  lemma InOrder0F73(c: uint32)
    requires 0xF73 <= c < 0xFAD
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0F73(), Kind(), KindFrom0F38(), KindFrom0F80(), Second(), SecondFrom0CCB(), SecondFrom0F74();
  }

  lemma FirstFrom0F73Holds(c: uint32)
    requires 0xF73 <= c < 0xFAD
    ensures Holds(c)
  {
    Leads0F73(c); Together0F73(c); InOrder0F73(c);
  }

  lemma Leads0FAD(c: uint32)
    requires 0xFAD <= c < 0x1B3B
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0F73(), FirstFrom0FAD(), Second(), SecondFrom0F74(), SecondFrom1B08();
  }

  lemma Together0FAD(c: uint32)
    requires 0xFAD <= c < 0x1B3B
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom0FAD(), Kind(), KindFrom0F80(), KindFrom1AEC(), Second(), SecondFrom0F74(),
    SecondFrom1B08(), With102E(), With1B35();
  }

  lemma InOrder0FAD(c: uint32)
    requires 0xFAD <= c < 0x1B3B
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0FAD(), Kind(), KindFrom0F80(), KindFrom1AEC(), Second(), SecondFrom0F74(), SecondFrom1B08();
  }

  lemma FirstFrom0FADHolds(c: uint32)
    requires 0xFAD <= c < 0x1B3B
    ensures Holds(c)
  {
    Leads0FAD(c); Together0FAD(c); InOrder0FAD(c);
  }

  lemma Leads1B3B(c: uint32)
    requires 0x1B3B <= c < 0x1E09
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom0FAD(), FirstFrom1B3B(), Second(), SecondFrom1B08();
  }

  lemma Together1B3B(c: uint32)
    requires 0x1B3B <= c < 0x1E09
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), CompositeOfFrom0BD7(), First(), FirstFrom1B3B(), Kind(), KindFrom0000(),
    KindFrom1AEC(), KindFrom1DFD(), Second(), SecondFrom1B08(), With0301(), With0301From0075(), With0307(), With0307From0000(), With0323(),
    With0323From0000(), With0325(), With0331(), With1B35();
  }

  lemma InOrder1B3B(c: uint32)
    requires 0x1B3B <= c < 0x1E09
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0FAD(), FirstFrom1B3B(), Kind(), KindFrom0000(), KindFrom1AEC(), KindFrom1DFD(), Second(), SecondFrom0000(),
    SecondFrom1B08();
  }

  lemma FirstFrom1B3BHolds(c: uint32)
    requires 0x1B3B <= c < 0x1E09
    ensures Holds(c)
  {
    Leads1B3B(c); Together1B3B(c); InOrder1B3B(c);
  }

  lemma Leads1E09(c: uint32)
    requires 0x1E09 <= c < 0x1E1A
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0109(), FirstFrom0220(), FirstFrom1E09(), Second(), SecondFrom1B08(), SecondFrom1E0C();
  }

  lemma Together1E09(c: uint32)
    requires 0x1E09 <= c < 0x1E1A
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E09(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1B08(), SecondFrom1E0C(), With0300(), With0300From00CB(), With0301(), With0301From00DC(), With0307(), With0307From0000(), With0323(),
    With0323From0000(), With0323From0063(), With0327(), With032D(), With0331();
  }

  lemma InOrder1E09(c: uint32)
    requires 0x1E09 <= c < 0x1E1A
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0109(), FirstFrom1E09(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom00D7(), SecondFrom00F1(),
    SecondFrom1B08(), SecondFrom1E0C();
  }

  lemma FirstFrom1E09Holds(c: uint32)
    requires 0x1E09 <= c < 0x1E1A
    ensures Holds(c)
  {
    Leads1E09(c); Together1E09(c); InOrder1E09(c);
  }

  lemma Leads1E1A(c: uint32)
    requires 0x1E1A <= c < 0x1E2C
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom1E1A(), Second(), SecondFrom1E0C();
  }

  lemma Together1E1A(c: uint32)
    requires 0x1E1A <= c < 0x1E2C
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E1A(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E0C(), With0304(), With0304From0000(), With0306(), With0306From0000(), With0307(), With0307From0000(), With0307From0067(), With0308(),
    With0308From0000(), With0323(), With0323From0000(), With0323From0063(), With0327(), With032E(), With0330();
  }

  lemma InOrder1E1A(c: uint32)
    requires 0x1E1A <= c < 0x1E2C
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom1E1A(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom01FA(), SecondFrom1E0C();
  }

  lemma FirstFrom1E1AHolds(c: uint32)
    requires 0x1E1A <= c < 0x1E2C
    ensures Holds(c)
  {
    Leads1E1A(c); Together1E1A(c); InOrder1E1A(c);
  }

  lemma Leads1E2C(c: uint32)
    requires 0x1E2C <= c < 0x1E3E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), FirstFrom1E2C(), Second(), SecondFrom1E0C();
  }

  lemma Together1E2C(c: uint32)
    requires 0x1E2C <= c < 0x1E3E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E2C(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E0C(), With0301(), With0301From0000(), With0301From0075(), With0301From00DC(), With0304(), With0304From00E7(), With0323(), With0323From0000(),
    With0323From0063(), With032D(), With0330(), With0331();
  }

  lemma InOrder1E2C(c: uint32)
    requires 0x1E2C <= c < 0x1E3E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom1E2C(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom1E0C();
  }

  lemma FirstFrom1E2CHolds(c: uint32)
    requires 0x1E2C <= c < 0x1E3E
    ensures Holds(c)
  {
    Leads1E2C(c); Together1E2C(c); InOrder1E2C(c);
  }

  lemma Leads1E3E(c: uint32)
    requires 0x1E3E <= c < 0x1E50
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), FirstFrom1E3E(), Second(), SecondFrom1E3E();
  }

  lemma Together1E3E(c: uint32)
    requires 0x1E3E <= c < 0x1E50
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E3E(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E3E(), With0301(), With0301From0000(), With0301From0075(), With0301From00DC(), With0307(), With0307From0000(), With0307From0067(), With0308(),
    With0308From0000(), With0323(), With0323From0000(), With0323From0063(), With032D(), With0331();
  }

  lemma InOrder1E3E(c: uint32)
    requires 0x1E3E <= c < 0x1E50
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom1E3E(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0000(), SecondFrom00F1(),
    SecondFrom1E3E();
  }

  lemma FirstFrom1E3EHolds(c: uint32)
    requires 0x1E3E <= c < 0x1E50
    ensures Holds(c)
  {
    Leads1E3E(c); Together1E3E(c); InOrder1E3E(c);
  }

  lemma Leads1E50(c: uint32)
    requires 0x1E50 <= c < 0x1E61
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0144(), FirstFrom0220(), FirstFrom1E50(), Second(), SecondFrom1E3E();
  }

  lemma Together1E50(c: uint32)
    requires 0x1E50 <= c < 0x1E61
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E50(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E3E(), With0300(), With0300From00CB(), With0301(), With0301From0000(), With0301From014C(), With0304(), With0304From00E7(), With0307(),
    With0307From0000(), With0307From0067(), With0323(), With0323From0000(), With0323From0063(), With0331();
  }

  lemma InOrder1E50(c: uint32)
    requires 0x1E50 <= c < 0x1E61
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0144(), FirstFrom1E50(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0147(), SecondFrom1E3E();
  }

  lemma FirstFrom1E50Holds(c: uint32)
    requires 0x1E50 <= c < 0x1E61
    ensures Holds(c)
  {
    Leads1E50(c); Together1E50(c); InOrder1E50(c);
  }

  lemma Leads1E61(c: uint32)
    requires 0x1E61 <= c < 0x1E73
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), FirstFrom0220(), FirstFrom1E61(), Second(), SecondFrom1E3E();
  }

  lemma Together1E61(c: uint32)
    requires 0x1E61 <= c < 0x1E73
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E61(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E3E(), With0307(), With0307From0000(), With0307From0067(), With0323(), With0323From0000(), With0323From0063(), With0324(), With032D(),
    With0331();
  }

  lemma InOrder1E61(c: uint32)
    requires 0x1E61 <= c < 0x1E73
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), FirstFrom1E61(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0147(), SecondFrom1E3E();
  }

  lemma FirstFrom1E61Holds(c: uint32)
    requires 0x1E61 <= c < 0x1E73
    ensures Holds(c)
  {
    Leads1E61(c); Together1E61(c); InOrder1E61(c);
  }

  lemma Leads1E73(c: uint32)
    requires 0x1E73 <= c < 0x1E84
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), FirstFrom016B(), FirstFrom0220(), FirstFrom1E73(), Second(), SecondFrom1E3E(), SecondFrom1E78();
  }

  lemma Together1E73(c: uint32)
    requires 0x1E73 <= c < 0x1E84
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E73(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E3E(), SecondFrom1E78(), With0300(), With0300From0000(), With0301(), With0301From0000(), With0301From0075(), With0301From014C(), With0303(),
    With0303From0000(), With0303From0076(), With0308(), With0308From0000(), With0323(), With0323From0000(), With0323From0063(), With0324(), With032D(),
    With0330();
  }

  lemma InOrder1E73(c: uint32)
    requires 0x1E73 <= c < 0x1E84
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0159(), FirstFrom016B(), FirstFrom1E73(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0147(),
    SecondFrom1E3E(), SecondFrom1E78();
  }

  lemma FirstFrom1E73Holds(c: uint32)
    requires 0x1E73 <= c < 0x1E84
    ensures Holds(c)
  {
    Leads1E73(c); Together1E73(c); InOrder1E73(c);
  }

  lemma Leads1E84(c: uint32)
    requires 0x1E84 <= c < 0x1E96
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom1E84(), Second(), SecondFrom1E78();
  }

  lemma Together1E84(c: uint32)
    requires 0x1E84 <= c < 0x1E96
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E84(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E78(), With0302(), With0302From0000(), With0302From0065(), With0307(), With0307From0000(), With0307From0067(), With0308(), With0308From0000(),
    With0323(), With0323From0000(), With0323From0063(), With0331();
  }

  lemma InOrder1E84(c: uint32)
    requires 0x1E84 <= c < 0x1E96
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom1E84(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1E78();
  }

  lemma FirstFrom1E84Holds(c: uint32)
    requires 0x1E84 <= c < 0x1E96
    ensures Holds(c)
  {
    Leads1E84(c); Together1E84(c); InOrder1E84(c);
  }

  lemma Leads1E96(c: uint32)
    requires 0x1E96 <= c < 0x1EAA
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom0220(), FirstFrom1E96(), Second(), SecondFrom1E78(), SecondFrom1EA8();
  }

  lemma Together1E96(c: uint32)
    requires 0x1E96 <= c < 0x1EAA
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1E96(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom1E78(), SecondFrom1EA8(), With0300(), With0300From0000(), With0300From00CB(), With0301(), With0301From0075(), With0301From00DC(), With0307(),
    With0307From0067(), With0308(), With0308From0000(), With0309(), With030A(), With0323(), With0323From0000(), With0331();
  }

  lemma InOrder1E96(c: uint32)
    requires 0x1E96 <= c < 0x1EAA
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom1E96(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom1E78(), SecondFrom1EA8();
  }

  lemma FirstFrom1E96Holds(c: uint32)
    requires 0x1E96 <= c < 0x1EAA
    ensures Holds(c)
  {
    Leads1E96(c); Together1E96(c); InOrder1E96(c);
  }

  lemma Leads1EAA(c: uint32)
    requires 0x1EAA <= c < 0x1EBC
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0220(), FirstFrom1E96(), FirstFrom1EAA(), Second(), SecondFrom1EA8();
  }

  lemma Together1EAA(c: uint32)
    requires 0x1EAA <= c < 0x1EBC
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom1EAA(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EA8(), With0300(),
    With0300From00CB(), With0301(), With0301From00DC(), With0302(), With0302From0065(), With0303(), With0303From0076(), With0306(), With0306From0399(),
    With0309(), With0323(), With0323From0000(), With0323From0063();
  }

  lemma InOrder1EAA(c: uint32)
    requires 0x1EAA <= c < 0x1EBC
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom1E96(), FirstFrom1EAA(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0000(),
    SecondFrom00D7(), SecondFrom00F1(), SecondFrom1E78(), SecondFrom1EA8();
  }

  lemma FirstFrom1EAAHolds(c: uint32)
    requires 0x1EAA <= c < 0x1EBC
    ensures Holds(c)
  {
    Leads1EAA(c); Together1EAA(c); InOrder1EAA(c);
  }

  lemma Leads1EBC(c: uint32)
    requires 0x1EBC <= c < 0x1ECD
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom1EAA(), FirstFrom1EBC(), Second(), SecondFrom1EA8();
  }

  lemma Together1EBC(c: uint32)
    requires 0x1EBC <= c < 0x1ECD
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom1EBC(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EA8(), With0300(),
    With0300From0000(), With0300From00CB(), With0301(), With0301From0075(), With0301From00DC(), With0302(), With0302From0065(), With0303(),
    With0303From0000(), With0303From0076(), With0309(), With0323(), With0323From0000(), With0323From0063();
  }

  lemma InOrder1EBC(c: uint32)
    requires 0x1EBC <= c < 0x1ECD
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom1EAA(), FirstFrom1EBC(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom1EA8();
  }

  lemma FirstFrom1EBCHolds(c: uint32)
    requires 0x1EBC <= c < 0x1ECD
    ensures Holds(c)
  {
    Leads1EBC(c); Together1EBC(c); InOrder1EBC(c);
  }

  lemma Leads1ECD(c: uint32)
    requires 0x1ECD <= c < 0x1EDF
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom017D(), FirstFrom0220(), FirstFrom1EBC(), FirstFrom1ECD(), Second(), SecondFrom1EA8(),
    SecondFrom1EDA();
  }

  lemma Together1ECD(c: uint32)
    requires 0x1ECD <= c < 0x1EDF
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom1ECD(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EA8(),
    SecondFrom1EDA(), With0300(), With0300From00CB(), With0301(), With0301From0075(), With0301From00DC(), With0301From014C(), With0302(), With0302From0065(),
    With0303(), With0303From0076(), With0309(), With0323(), With0323From0063();
  }

  lemma InOrder1ECD(c: uint32)
    requires 0x1ECD <= c < 0x1EDF
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom017D(), FirstFrom1EBC(), FirstFrom1ECD(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom0000(), SecondFrom00F1(), SecondFrom0179(), SecondFrom1EA8(), SecondFrom1EDA();
  }

  lemma FirstFrom1ECDHolds(c: uint32)
    requires 0x1ECD <= c < 0x1EDF
    ensures Holds(c)
  {
    Leads1ECD(c); Together1ECD(c); InOrder1ECD(c);
  }

  lemma Leads1EDF(c: uint32)
    requires 0x1EDF <= c < 0x1EF0
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom0220(), FirstFrom1EDF(), Second(), SecondFrom1EDA();
  }

  lemma Together1EDF(c: uint32)
    requires 0x1EDF <= c < 0x1EF0
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), First(), FirstFrom1EDF(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EDA(), With0300(),
    With0300From00CB(), With0301(), With0301From014C(), With0303(), With0303From0076(), With0309(), With0323(), With0323From0000(), With0323From0063();
  }

  lemma InOrder1EDF(c: uint32)
    requires 0x1EDF <= c < 0x1EF0
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom1EDF(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0179(), SecondFrom1EDA();
  }

  lemma FirstFrom1EDFHolds(c: uint32)
    requires 0x1EDF <= c < 0x1EF0
    ensures Holds(c)
  {
    Leads1EDF(c); Together1EDF(c); InOrder1EDF(c);
  }

  lemma Leads1EF0(c: uint32)
    requires 0x1EF0 <= c < 0x1F08
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1EF0(), Second(), SecondFrom1EDA();
  }

  lemma Together1EF0(c: uint32)
    requires 0x1EF0 <= c < 0x1F08
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1EF0(), Kind(), KindFrom0000(), KindFrom035B(), KindFrom1DFD(),
    Second(), SecondFrom1EDA(), With0300(), With0300From0000(), With0300From03A0(), With0301(), With0301From0433(), With0303(), With0303From0000(),
    With0303From0076(), With0309(), With0313(), With0314(), With0323(), With0323From0000(), With0323From0063(), With0342();
  }

  lemma InOrder1EF0(c: uint32)
    requires 0x1EF0 <= c < 0x1F08
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom017D(), FirstFrom038E(), FirstFrom1EF0(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0179(),
    SecondFrom1EDA();
  }

  lemma FirstFrom1EF0Holds(c: uint32)
    requires 0x1EF0 <= c < 0x1F08
    ensures Holds(c)
  {
    Leads1EF0(c); Together1EF0(c); InOrder1EF0(c);
  }

  lemma Leads1F08(c: uint32)
    requires 0x1F08 <= c < 0x1F1D
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F08(), Second(), SecondFrom1EDA(), SecondFrom1F0C();
  }

  lemma Together1F08(c: uint32)
    requires 0x1F08 <= c < 0x1F1D
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F08(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1EDA(), SecondFrom1F0C(), With0300(), With0300From03A0(), With0300From1F12(), With0301(), With0301From0433(), With0313(), With0314(),
    With0342();
  }

  lemma InOrder1F08(c: uint32)
    requires 0x1F08 <= c < 0x1F1D
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F08(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EDA(), SecondFrom1F0C();
  }

  lemma FirstFrom1F08Holds(c: uint32)
    requires 0x1F08 <= c < 0x1F1D
    ensures Holds(c)
  {
    Leads1F08(c); Together1F08(c); InOrder1F08(c);
  }

  lemma Leads1F1D(c: uint32)
    requires 0x1F1D <= c < 0x1F33
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F08(), FirstFrom1F1D(), Second(), SecondFrom1F0C(), SecondFrom1F32();
  }

  lemma Together1F1D(c: uint32)
    requires 0x1F1D <= c < 0x1F33
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F1D(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F0C(), SecondFrom1F32(), With0300(), With0300From1F12(), With0301(), With0301From0433(), With0313(), With0314(), With0342();
  }

  lemma InOrder1F1D(c: uint32)
    requires 0x1F1D <= c < 0x1F33
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F08(), FirstFrom1F1D(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1F0C(), SecondFrom1F32();
  }

  lemma FirstFrom1F1DHolds(c: uint32)
    requires 0x1F1D <= c < 0x1F33
    ensures Holds(c)
  {
    Leads1F1D(c); Together1F1D(c); InOrder1F1D(c);
  }

  lemma Leads1F33(c: uint32)
    requires 0x1F33 <= c < 0x1F46
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F1D(), FirstFrom1F33(), Second(), SecondFrom1F32();
  }

  lemma Together1F33(c: uint32)
    requires 0x1F33 <= c < 0x1F46
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F33(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F32(), With0300(), With0300From1F12(), With0301(), With0301From0433(), With0301From1F32(), With0313(), With0314(), With0342();
  }

  lemma InOrder1F33(c: uint32)
    requires 0x1F33 <= c < 0x1F46
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F1D(), FirstFrom1F33(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1F0C(), SecondFrom1F32();
  }

  lemma FirstFrom1F33Holds(c: uint32)
    requires 0x1F33 <= c < 0x1F46
    ensures Holds(c)
  {
    Leads1F33(c); Together1F33(c); InOrder1F33(c);
  }

  lemma Leads1F46(c: uint32)
    requires 0x1F46 <= c < 0x1F5C
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F46(), Second(), SecondFrom1F32(), SecondFrom1F59();
  }

  lemma Together1F46(c: uint32)
    requires 0x1F46 <= c < 0x1F5C
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F46(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F32(), SecondFrom1F59(), With0300(), With0300From1F12(), With0301(), With0301From1F32(), With0313(), With0314(), With0342();
  }

  lemma InOrder1F46(c: uint32)
    requires 0x1F46 <= c < 0x1F5C
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F46(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1F32(), SecondFrom1F59();
  }

  lemma FirstFrom1F46Holds(c: uint32)
    requires 0x1F46 <= c < 0x1F5C
    ensures Holds(c)
  {
    Leads1F46(c); Together1F46(c); InOrder1F46(c);
  }

  lemma Leads1F5C(c: uint32)
    requires 0x1F5C <= c < 0x1F6F
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F46(), FirstFrom1F5C(), Second(), SecondFrom1F59();
  }

  lemma Together1F5C(c: uint32)
    requires 0x1F5C <= c < 0x1F6F
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F5C(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F59(), With0300(), With0300From1F12(), With0301(), With0301From1F32(), With0313(), With0314(), With0342();
  }

  lemma InOrder1F5C(c: uint32)
    requires 0x1F5C <= c < 0x1F6F
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F46(), FirstFrom1F5C(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1F59();
  }

  lemma FirstFrom1F5CHolds(c: uint32)
    requires 0x1F5C <= c < 0x1F6F
    ensures Holds(c)
  {
    Leads1F5C(c); Together1F5C(c); InOrder1F5C(c);
  }

  lemma Leads1F6F(c: uint32)
    requires 0x1F6F <= c < 0x1F82
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1EF0(), FirstFrom1F5C(), FirstFrom1F6F(), Second(), SecondFrom1F59(),
    SecondFrom1F77();
  }

  lemma Together1F6F(c: uint32)
    requires 0x1F6F <= c < 0x1F82
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1F6F(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F59(), SecondFrom1F77(), With0300(), With0300From03A0(), With0342(), With0345(), With0345From0000();
  }

  lemma InOrder1F6F(c: uint32)
    requires 0x1F6F <= c < 0x1F82
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1EF0(), FirstFrom1F5C(), FirstFrom1F6F(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EDA(),
    SecondFrom1F59(), SecondFrom1F77();
  }

  lemma FirstFrom1F6FHolds(c: uint32)
    requires 0x1F6F <= c < 0x1F82
    ensures Holds(c)
  {
    Leads1F6F(c); Together1F6F(c); InOrder1F6F(c);
  }

  lemma Leads1F82(c: uint32)
    requires 0x1F82 <= c < 0x1F93
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0342(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F82(), Second(), SecondFrom1F77();
  }

  lemma Together1F82(c: uint32)
    requires 0x1F82 <= c < 0x1F93
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom1F82(), Kind(), KindFrom1DFD(), Second(), SecondFrom1F77(), With0345(),
    With0345From0000();
  }

  lemma InOrder1F82(c: uint32)
    requires 0x1F82 <= c < 0x1F93
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F82(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1EDA(),
    SecondFrom1F0C(), SecondFrom1F77();
  }

  lemma FirstFrom1F82Holds(c: uint32)
    requires 0x1F82 <= c < 0x1F93
    ensures Holds(c)
  {
    Leads1F82(c); Together1F82(c); InOrder1F82(c);
  }

  lemma Leads1F93(c: uint32)
    requires 0x1F93 <= c < 0x1FA5
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0342(), FirstFrom1F1D(), FirstFrom1F5C(), FirstFrom1F93(), Second(), SecondFrom1F77();
  }

  lemma Together1F93(c: uint32)
    requires 0x1F93 <= c < 0x1FA5
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom1F93(), Kind(), KindFrom1DFD(), Second(), SecondFrom1F77(), With0345(),
    With0345From0000(), With0345From1F24();
  }

  lemma InOrder1F93(c: uint32)
    requires 0x1F93 <= c < 0x1FA5
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom1F1D(), FirstFrom1F5C(), FirstFrom1F93(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom1F0C(), SecondFrom1F59(),
    SecondFrom1F77();
  }

  lemma FirstFrom1F93Holds(c: uint32)
    requires 0x1F93 <= c < 0x1FA5
    ensures Holds(c)
  {
    Leads1F93(c); Together1F93(c); InOrder1F93(c);
  }

  lemma Leads1FA5(c: uint32)
    requires 0x1FA5 <= c < 0x1FB7
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F5C(), FirstFrom1F6F(), FirstFrom1FA5(), Second(), SecondFrom1F77();
  }

  lemma Together1FA5(c: uint32)
    requires 0x1FA5 <= c < 0x1FB7
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1FA5(), Kind(), KindFrom035B(), KindFrom1DFD(), Second(),
    SecondFrom1F77(), With0304(), With0304From00E7(), With0306(), With0306From0399(), With0342(), With0345(), With0345From0000(), With0345From1F24();
  }

  lemma InOrder1FA5(c: uint32)
    requires 0x1FA5 <= c < 0x1FB7
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1F5C(), FirstFrom1F6F(), FirstFrom1FA5(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(), SecondFrom0345(),
    SecondFrom1F59(), SecondFrom1F77();
  }

  lemma FirstFrom1FA5Holds(c: uint32)
    requires 0x1FA5 <= c < 0x1FB7
    ensures Holds(c)
  {
    Leads1FA5(c); Together1FA5(c); InOrder1FA5(c);
  }

  lemma Leads1FB7(c: uint32)
    requires 0x1FB7 <= c < 0x1FCC
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F6F(), FirstFrom1FA5(), FirstFrom1FB7(), Second(),
    SecondFrom1F77(), SecondFrom1FC7();
  }

  lemma Together1FB7(c: uint32)
    requires 0x1FB7 <= c < 0x1FCC
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1FB7(), Kind(), KindFrom0000(), KindFrom035B(), KindFrom1DFD(),
    Second(), SecondFrom1F77(), SecondFrom1FC7(), With0300(), With0300From00CB(), With0304(), With0304From00E7(), With0306(), With0306From0000(), With0342(),
    With0345(), With0345From0000(), With0345From1F24();
  }

  lemma InOrder1FB7(c: uint32)
    requires 0x1FB7 <= c < 0x1FCC
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom038E(), FirstFrom1F6F(), FirstFrom1FA5(), FirstFrom1FB7(), Kind(), KindFrom0000(), KindFrom1DFD(), Second(),
    SecondFrom0345(), SecondFrom1F59(), SecondFrom1F77(), SecondFrom1FC7();
  }

  lemma FirstFrom1FB7Holds(c: uint32)
    requires 0x1FB7 <= c < 0x1FCC
    ensures Holds(c)
  {
    Leads1FB7(c); Together1FB7(c); InOrder1FB7(c);
  }

  lemma Leads1FCC(c: uint32)
    requires 0x1FCC <= c < 0x1FE7
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FFC(), Second(), SecondFrom1FC7(),
    SecondFrom1FE3();
  }

  lemma Together1FCC(c: uint32)
    requires 0x1FCC <= c < 0x1FE7
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1FCC(), Kind(), KindFrom035B(), KindFrom1DFD(), KindFrom1FCC(),
    Second(), SecondFrom1FC7(), SecondFrom1FE3(), With0300(), With0300From00CB(), With0300From03A0(), With0300From1F12(), With0301(), With0301From1F32(),
    With0304(), With0304From00E7(), With0306(), With0306From0399(), With0313(), With0314(), With0342(), With0345(), With0345From0000();
  }

  lemma InOrder1FCC(c: uint32)
    requires 0x1FCC <= c < 0x1FE7
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FFC(), Kind(), KindFrom0000(), KindFrom1FCC(), Second(), SecondFrom0345(),
    SecondFrom1FC7(), SecondFrom1FE3();
  }

  lemma FirstFrom1FCCHolds(c: uint32)
    requires 0x1FCC <= c < 0x1FE7
    ensures Holds(c)
  {
    Leads1FCC(c); Together1FCC(c); InOrder1FCC(c);
  }

  lemma Leads1FE7(c: uint32)
    requires 0x1FE7 <= c < 0x1FFC
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1F6F(), FirstFrom1FE7(), Second(), SecondFrom1FE3();
  }

  lemma Together1FE7(c: uint32)
    requires 0x1FE7 <= c < 0x1FFC
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0329(), First(), FirstFrom1FE7(), Kind(), KindFrom0000(), KindFrom035B(), KindFrom1DFD(),
    KindFrom1FCC(), Second(), SecondFrom1FE3(), With0300(), With0300From0000(), With0300From00CB(), With0300From03A0(), With0304(), With0304From00E7(),
    With0306(), With0306From0399(), With0314(), With0342(), With0345(), With0345From0000(), With0345From1F24();
  }

  lemma InOrder1FE7(c: uint32)
    requires 0x1FE7 <= c < 0x1FFC
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom038E(), FirstFrom1F6F(), FirstFrom1FE7(), Kind(), KindFrom0000(), KindFrom1FCC(), Second(), SecondFrom0345(),
    SecondFrom1F77(), SecondFrom1FE3();
  }

  lemma FirstFrom1FE7Holds(c: uint32)
    requires 0x1FE7 <= c < 0x1FFC
    ensures Holds(c)
  {
    Leads1FE7(c); Together1FE7(c); InOrder1FE7(c);
  }

  lemma Leads1FFC(c: uint32)
    requires 0x1FFC <= c < 0x21CE
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom0342(), FirstFrom038E(), FirstFrom1FFC(), FirstFrom21CE(), Second(), SecondFrom1FE3(),
    SecondFrom21AF();
  }

  lemma Together1FFC(c: uint32)
    requires 0x1FFC <= c < 0x21CE
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom1FFC(), Kind(), KindFrom035B(), KindFrom1FCC(), KindFrom20E1(), Second(),
    SecondFrom1FE3(), SecondFrom21AF(), With0338(), With0338From0000(), With0345(), With0345From0000();
  }

  lemma InOrder1FFC(c: uint32)
    requires 0x1FFC <= c < 0x21CE
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom038E(), FirstFrom1FFC(), FirstFrom21CE(), Kind(), KindFrom0000(), KindFrom1FCC(), KindFrom20E1(), Second(), SecondFrom1FE3(),
    SecondFrom21AF();
  }

  lemma FirstFrom1FFCHolds(c: uint32)
    requires 0x1FFC <= c < 0x21CE
    ensures Holds(c)
  {
    Leads1FFC(c); Together1FFC(c); InOrder1FFC(c);
  }

  lemma Leads21CE(c: uint32)
    requires 0x21CE <= c < 0x2248
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom21CE(), Second(), SecondFrom21AF();
  }

  lemma Together21CE(c: uint32)
    requires 0x21CE <= c < 0x2248
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom21CE(), Kind(), KindFrom20E1(), Second(), SecondFrom21AF(), With0338(),
    With0338From0000();
  }

  lemma InOrder21CE(c: uint32)
    requires 0x21CE <= c < 0x2248
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom21CE(), Kind(), KindFrom0000(), KindFrom20E1(), Second(), SecondFrom21AF();
  }

  lemma FirstFrom21CEHolds(c: uint32)
    requires 0x21CE <= c < 0x2248
    ensures Holds(c)
  {
    Leads21CE(c); Together21CE(c); InOrder21CE(c);
  }

  lemma Leads2248(c: uint32)
    requires 0x2248 <= c < 0x2279
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom0220(), FirstFrom2248(), Second(), SecondFrom21AF(), SecondFrom2263();
  }

  lemma Together2248(c: uint32)
    requires 0x2248 <= c < 0x2279
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom2248(), Kind(), KindFrom0000(), KindFrom20E1(), Second(), SecondFrom21AF(),
    SecondFrom2263(), With0338(), With0338From0000(), With0338From2261();
  }

  lemma InOrder2248(c: uint32)
    requires 0x2248 <= c < 0x2279
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom0000(), FirstFrom2248(), Kind(), KindFrom0000(), KindFrom20E1(), Second(), SecondFrom21AF(), SecondFrom2263();
  }

  lemma FirstFrom2248Holds(c: uint32)
    requires 0x2248 <= c < 0x2279
    ensures Holds(c)
  {
    Leads2248(c); Together2248(c); InOrder2248(c);
  }

  lemma Leads2279(c: uint32)
    requires 0x2279 <= c < 0x22E2
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom2248(), FirstFrom2279(), Second(), SecondFrom2263();
  }

  lemma Together2279(c: uint32)
    requires 0x2279 <= c < 0x22E2
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), First(), FirstFrom2279(), Kind(), KindFrom20E1(), Second(), SecondFrom2263(), With0338(),
    With0338From2261();
  }

  lemma InOrder2279(c: uint32)
    requires 0x2279 <= c < 0x22E2
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom2248(), FirstFrom2279(), Kind(), KindFrom0000(), KindFrom20E1(), Second(), SecondFrom2263();
  }

  lemma FirstFrom2279Holds(c: uint32)
    requires 0x2279 <= c < 0x22E2
    ensures Holds(c)
  {
    Leads2279(c); Together2279(c); InOrder2279(c);
  }

  lemma Leads22E2(c: uint32)
    requires 0x22E2 <= c < 0x3050
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom2279(), FirstFrom22E2(), FirstFrom307E(), Second(), SecondFrom2263();
  }

  lemma Together22E2(c: uint32)
    requires 0x22E2 <= c < 0x3050
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0329(), CompositeOfFrom0BD7(), First(), FirstFrom22E2(), Kind(), KindFrom20E1(), KindFrom302B(), Second(),
    SecondFrom2263(), With0338(), With0338From2261(), With3099(), With3099From0000();
  }

  lemma InOrder22E2(c: uint32)
    requires 0x22E2 <= c < 0x3050
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom2279(), FirstFrom22E2(), Kind(), KindFrom0000(), KindFrom20E1(), KindFrom302B(), Second(), SecondFrom2263();
  }

  lemma FirstFrom22E2Holds(c: uint32)
    requires 0x22E2 <= c < 0x3050
    ensures Holds(c)
  {
    Leads22E2(c); Together22E2(c); InOrder22E2(c);
  }

  lemma Leads3050(c: uint32)
    requires 0x3050 <= c < 0x3062
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom22E2(), FirstFrom3050(), FirstFrom307E(), Second(), SecondFrom304F();
  }

  lemma Together3050(c: uint32)
    requires 0x3050 <= c < 0x3062
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom3050(), Kind(), KindFrom302B(), Second(), SecondFrom304F(), With3099(),
    With3099From0000();
  }

  lemma InOrder3050(c: uint32)
    requires 0x3050 <= c < 0x3062
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom22E2(), FirstFrom3050(), Kind(), KindFrom302B(), Second(), SecondFrom304F();
  }

  lemma FirstFrom3050Holds(c: uint32)
    requires 0x3050 <= c < 0x3062
    ensures Holds(c)
  {
    Leads3050(c); Together3050(c); InOrder3050(c);
  }

  lemma Leads3062(c: uint32)
    requires 0x3062 <= c < 0x307E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom3050(), FirstFrom3062(), FirstFrom307E(), Second(), SecondFrom304F(), SecondFrom3068();
  }

  lemma Together3062(c: uint32)
    requires 0x3062 <= c < 0x307E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom3062(), Kind(), KindFrom302B(), Second(), SecondFrom304F(), SecondFrom3068(), With3099(),
    With3099From0000(), With309A();
  }

  lemma InOrder3062(c: uint32)
    requires 0x3062 <= c < 0x307E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom3050(), FirstFrom3062(), Kind(), KindFrom302B(), Second(), SecondFrom304F(), SecondFrom3068();
  }

  lemma FirstFrom3062Holds(c: uint32)
    requires 0x3062 <= c < 0x307E
    ensures Holds(c)
  {
    Leads3062(c); Together3062(c); InOrder3062(c);
  }

  lemma Leads307E(c: uint32)
    requires 0x307E <= c < 0x30B9
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom22E2(), FirstFrom307E(), Second(), SecondFrom3068(), SecondFrom30AE();
  }

  lemma Together307E(c: uint32)
    requires 0x307E <= c < 0x30B9
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom307E(), Kind(), KindFrom302B(), Second(), SecondFrom3068(), SecondFrom30AE(), With3099(),
    With3099From0000(), With3099From30AB();
  }

  lemma InOrder307E(c: uint32)
    requires 0x307E <= c < 0x30B9
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom22E2(), FirstFrom307E(), Kind(), KindFrom302B(), Second(), SecondFrom3068(), SecondFrom30AE();
  }

  lemma FirstFrom307EHolds(c: uint32)
    requires 0x307E <= c < 0x30B9
    ensures Holds(c)
  {
    Leads307E(c); Together307E(c); InOrder307E(c);
  }

  lemma Leads30B9(c: uint32)
    requires 0x30B9 <= c < 0x30D2
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom307E(), FirstFrom30B9(), Second(), SecondFrom30AE(), SecondFrom30C7();
  }

  lemma Together30B9(c: uint32)
    requires 0x30B9 <= c < 0x30D2
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom30B9(), Kind(), KindFrom302B(), Second(), SecondFrom30AE(), SecondFrom30C7(), With3099(),
    With3099From30AB(), With309A();
  }

  lemma InOrder30B9(c: uint32)
    requires 0x30B9 <= c < 0x30D2
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom30B9(), Kind(), KindFrom302B(), Second(), SecondFrom30AE(), SecondFrom30C7();
  }

  lemma FirstFrom30B9Holds(c: uint32)
    requires 0x30B9 <= c < 0x30D2
    ensures Holds(c)
  {
    Leads30B9(c); Together30B9(c); InOrder30B9(c);
  }

  lemma Leads30D2(c: uint32)
    requires 0x30D2 <= c < 0xF900 && !IsSyllable(c)
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom307E(), FirstFrom30D2(), Second(), SecondFrom30C7();
  }

  lemma Together30D2(c: uint32)
    requires 0x30D2 <= c < 0xF900 && !IsSyllable(c)
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), First(), FirstFrom30D2(), Kind(), KindFrom302B(), Second(), SecondFrom30C7(), With3099(),
    With3099From0000(), With3099From30AB(), With309A();
  }

  lemma InOrder30D2(c: uint32)
    requires 0x30D2 <= c < 0xF900 && !IsSyllable(c)
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom307E(), FirstFrom30D2(), Kind(), KindFrom302B(), Second(), SecondFrom30C7();
  }

  lemma FirstFrom30D2Holds(c: uint32)
    requires 0x30D2 <= c < 0xF900 && !IsSyllable(c)
    ensures Holds(c)
  {
    Leads30D2(c); Together30D2(c); InOrder30D2(c);
  }

  lemma IdeographsF900(c: uint32)
    requires 0xF900 <= c < 0xF91E
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF900(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF900Holds(c: uint32)
    requires 0xF900 <= c < 0xF91E
    ensures Holds(c)
  {
    IdeographsF900(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF91E(c: uint32)
    requires 0xF91E <= c < 0xF93B
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF91E(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF91EHolds(c: uint32)
    requires 0xF91E <= c < 0xF93B
    ensures Holds(c)
  {
    IdeographsF91E(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF93B(c: uint32)
    requires 0xF93B <= c < 0xF958
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF93B(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF93BHolds(c: uint32)
    requires 0xF93B <= c < 0xF958
    ensures Holds(c)
  {
    IdeographsF93B(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF958(c: uint32)
    requires 0xF958 <= c < 0xF975
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF958(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF958Holds(c: uint32)
    requires 0xF958 <= c < 0xF975
    ensures Holds(c)
  {
    IdeographsF958(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF975(c: uint32)
    requires 0xF975 <= c < 0xF992
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF975(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF975Holds(c: uint32)
    requires 0xF975 <= c < 0xF992
    ensures Holds(c)
  {
    IdeographsF975(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF992(c: uint32)
    requires 0xF992 <= c < 0xF9AF
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF992(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF992Holds(c: uint32)
    requires 0xF992 <= c < 0xF9AF
    ensures Holds(c)
  {
    IdeographsF992(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF9AF(c: uint32)
    requires 0xF9AF <= c < 0xF9CC
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF9AF(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF9AFHolds(c: uint32)
    requires 0xF9AF <= c < 0xF9CC
    ensures Holds(c)
  {
    IdeographsF9AF(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF9CC(c: uint32)
    requires 0xF9CC <= c < 0xF9EA
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF9CC(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF9CCHolds(c: uint32)
    requires 0xF9CC <= c < 0xF9EA
    ensures Holds(c)
  {
    IdeographsF9CC(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsF9EA(c: uint32)
    requires 0xF9EA <= c < 0xFA07
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromF9EA(), Kind(), KindFromA953(), Second(), SecondFrom30C7();
  }

  lemma FirstFromF9EAHolds(c: uint32)
    requires 0xF9EA <= c < 0xFA07
    ensures Holds(c)
  {
    IdeographsF9EA(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFA07(c: uint32)
    requires 0xFA07 <= c < 0xFA27
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFA07(), Kind(), KindFromA953(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFA07Holds(c: uint32)
    requires 0xFA07 <= c < 0xFA27
    ensures Holds(c)
  {
    IdeographsFA07(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFA27(c: uint32)
    requires 0xFA27 <= c < 0xFA46
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFA27(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFA27Holds(c: uint32)
    requires 0xFA27 <= c < 0xFA46
    ensures Holds(c)
  {
    IdeographsFA27(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFA46(c: uint32)
    requires 0xFA46 <= c < 0xFA65
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFA46(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFA46Holds(c: uint32)
    requires 0xFA46 <= c < 0xFA65
    ensures Holds(c)
  {
    IdeographsFA46(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFA65(c: uint32)
    requires 0xFA65 <= c < 0xFA83
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFA65(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFA65Holds(c: uint32)
    requires 0xFA65 <= c < 0xFA83
    ensures Holds(c)
  {
    IdeographsFA65(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFA83(c: uint32)
    requires 0xFA83 <= c < 0xFAA0
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFA83(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFA83Holds(c: uint32)
    requires 0xFA83 <= c < 0xFAA0
    ensures Holds(c)
  {
    IdeographsFA83(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFAA0(c: uint32)
    requires 0xFAA0 <= c < 0xFABD
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFAA0(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFAA0Holds(c: uint32)
    requires 0xFAA0 <= c < 0xFABD
    ensures Holds(c)
  {
    IdeographsFAA0(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma IdeographsFABD(c: uint32)
    requires 0xFABD <= c < 0xFB1D
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFromFABD(), Kind(), KindFromFA12(), Second(), SecondFrom30C7();
  }

  lemma FirstFromFABDHolds(c: uint32)
    requires 0xFABD <= c < 0xFB1D
    ensures Holds(c)
  {
    IdeographsFABD(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma LeadsFB1D(c: uint32)
    requires 0xFB1D <= c < 0xFB42
    ensures LeadsOn(c)
  {
    reveal First(), FirstFrom04E7(), FirstFromFB1D(), FirstFromFB42(), Second(), SecondFromFB1D();
  }

  lemma TogetherFB1D(c: uint32)
    requires 0xFB1D <= c < 0xFB42
    ensures ComesTogether(c)
  {
    reveal First(), FirstFromFB1D(), Kind(), KindFromFA12(), Second(), SecondFromFB1D();
  }

  lemma InOrderFB1D(c: uint32)
    requires 0xFB1D <= c < 0xFB42
    ensures IsInOrder(c)
  {
    reveal First(), FirstFromFB1D(), Kind(), KindFromFA12(), Second(), SecondFromFB1D();
  }

  lemma FirstFromFB1DHolds(c: uint32)
    requires 0xFB1D <= c < 0xFB42
    ensures Holds(c)
  {
    LeadsFB1D(c); TogetherFB1D(c); InOrderFB1D(c);
  }

  lemma LeadsFB42(c: uint32)
    requires 0xFB42 <= c < 0x1112E
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom0220(), FirstFrom04E7(), FirstFromFB42(), Second(), SecondFromFB1D(), SecondFromFB46();
  }

  lemma TogetherFB42(c: uint32)
    requires 0xFB42 <= c < 0x1112E
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0000(), CompositeOfFrom0BD7(), First(), FirstFromFB42(), Kind(), KindFrom11047(), KindFromFB42(), Second(),
    SecondFromFB1D(), SecondFromFB46(), With0307(), With0307From0067(), With110BA();
  }

  lemma InOrderFB42(c: uint32)
    requires 0xFB42 <= c < 0x1112E
    ensures IsInOrder(c)
  {
    reveal First(), FirstFromFB42(), Kind(), KindFrom0000(), KindFrom11047(), KindFromFB42(), Second(), SecondFromFB1D(), SecondFromFB46();
  }

  lemma FirstFromFB42Holds(c: uint32)
    requires 0xFB42 <= c < 0x1112E
    ensures Holds(c)
  {
    LeadsFB42(c); TogetherFB42(c); InOrderFB42(c);
  }

  lemma Leads1112E(c: uint32)
    requires 0x1112E <= c < 0x11938
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom1112E(), FirstFromFB42(), Second(), SecondFrom11384(), SecondFromFB46();
  }

  lemma Together1112E(c: uint32)
    requires 0x1112E <= c < 0x11938
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom0BD7(), CompositeOfFrom1133E(), First(), FirstFrom1112E(), Kind(), KindFrom11047(), KindFrom112EB(),
    KindFrom11442(), Second(), SecondFrom11384(), SecondFromFB46(), With11127(), With1133E(), With11357(), With113BB(), With113C2(), With113C9(),
    With114B0(), With114BA(), With114BD(), With115AF();
  }

  lemma InOrder1112E(c: uint32)
    requires 0x1112E <= c < 0x11938
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11047(), KindFrom112EB(), KindFrom11442(), Second(), SecondFrom11384(), SecondFromFB46();
  }

  lemma FirstFrom1112EHolds(c: uint32)
    requires 0x1112E <= c < 0x11938
    ensures Holds(c)
  {
    Leads1112E(c); Together1112E(c); InOrder1112E(c);
  }

  lemma Leads11938(c: uint32)
    requires 0x11938 <= c < 0x2F800
    ensures LeadsDown(c)
  {
    reveal First(), FirstFrom1112E(), FirstFrom11938(), Second(), SecondFrom11384(), SecondFrom11939();
  }

  lemma Together11938(c: uint32)
    requires 0x11938 <= c < 0x2F800
    ensures ComesTogether(c)
  {
    reveal CompositeOf(), CompositeOfFrom1133E(), First(), FirstFrom11938(), Kind(), KindFrom1172B(), KindFrom11D97(), KindFrom1D17B(), Second(),
    SecondFrom11384(), SecondFrom11939(), With11930(), With16D67();
  }

  lemma InOrder11938(c: uint32)
    requires 0x11938 <= c < 0x2F800
    ensures IsInOrder(c)
  {
    reveal First(), FirstFrom1112E(), FirstFrom11938(), Kind(), KindFrom1172B(), KindFrom11D97(), KindFrom1D17B(), Second(), SecondFrom11384(),
    SecondFrom11939();
  }

  lemma FirstFrom11938Holds(c: uint32)
    requires 0x11938 <= c < 0x2F800
    ensures Holds(c)
  {
    Leads11938(c); Together11938(c); InOrder11938(c);
  }

  lemma Ideographs2F800(c: uint32)
    requires 0x2F800 <= c < 0x2F810
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F800(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F800Holds(c: uint32)
    requires 0x2F800 <= c < 0x2F810
    ensures Holds(c)
  {
    Ideographs2F800(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F810(c: uint32)
    requires 0x2F810 <= c < 0x2F821
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F810(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F810Holds(c: uint32)
    requires 0x2F810 <= c < 0x2F821
    ensures Holds(c)
  {
    Ideographs2F810(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F821(c: uint32)
    requires 0x2F821 <= c < 0x2F831
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F821(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F821Holds(c: uint32)
    requires 0x2F821 <= c < 0x2F831
    ensures Holds(c)
  {
    Ideographs2F821(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F831(c: uint32)
    requires 0x2F831 <= c < 0x2F844
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F831(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F831Holds(c: uint32)
    requires 0x2F831 <= c < 0x2F844
    ensures Holds(c)
  {
    Ideographs2F831(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F844(c: uint32)
    requires 0x2F844 <= c < 0x2F855
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F844(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F844Holds(c: uint32)
    requires 0x2F844 <= c < 0x2F855
    ensures Holds(c)
  {
    Ideographs2F844(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F855(c: uint32)
    requires 0x2F855 <= c < 0x2F866
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F855(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F855Holds(c: uint32)
    requires 0x2F855 <= c < 0x2F866
    ensures Holds(c)
  {
    Ideographs2F855(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F866(c: uint32)
    requires 0x2F866 <= c < 0x2F878
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F866(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F866Holds(c: uint32)
    requires 0x2F866 <= c < 0x2F878
    ensures Holds(c)
  {
    Ideographs2F866(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F878(c: uint32)
    requires 0x2F878 <= c < 0x2F889
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F878(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F878Holds(c: uint32)
    requires 0x2F878 <= c < 0x2F889
    ensures Holds(c)
  {
    Ideographs2F878(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F889(c: uint32)
    requires 0x2F889 <= c < 0x2F89B
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F889(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F889Holds(c: uint32)
    requires 0x2F889 <= c < 0x2F89B
    ensures Holds(c)
  {
    Ideographs2F889(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F89B(c: uint32)
    requires 0x2F89B <= c < 0x2F8AC
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F89B(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F89BHolds(c: uint32)
    requires 0x2F89B <= c < 0x2F8AC
    ensures Holds(c)
  {
    Ideographs2F89B(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8AC(c: uint32)
    requires 0x2F8AC <= c < 0x2F8BC
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8AC(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8ACHolds(c: uint32)
    requires 0x2F8AC <= c < 0x2F8BC
    ensures Holds(c)
  {
    Ideographs2F8AC(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8BC(c: uint32)
    requires 0x2F8BC <= c < 0x2F8CD
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8BC(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8BCHolds(c: uint32)
    requires 0x2F8BC <= c < 0x2F8CD
    ensures Holds(c)
  {
    Ideographs2F8BC(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8CD(c: uint32)
    requires 0x2F8CD <= c < 0x2F8DD
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8CD(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8CDHolds(c: uint32)
    requires 0x2F8CD <= c < 0x2F8DD
    ensures Holds(c)
  {
    Ideographs2F8CD(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8DD(c: uint32)
    requires 0x2F8DD <= c < 0x2F8EE
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8DD(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8DDHolds(c: uint32)
    requires 0x2F8DD <= c < 0x2F8EE
    ensures Holds(c)
  {
    Ideographs2F8DD(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8EE(c: uint32)
    requires 0x2F8EE <= c < 0x2F8FF
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8EE(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8EEHolds(c: uint32)
    requires 0x2F8EE <= c < 0x2F8FF
    ensures Holds(c)
  {
    Ideographs2F8EE(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F8FF(c: uint32)
    requires 0x2F8FF <= c < 0x2F910
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F8FF(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F8FFHolds(c: uint32)
    requires 0x2F8FF <= c < 0x2F910
    ensures Holds(c)
  {
    Ideographs2F8FF(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F910(c: uint32)
    requires 0x2F910 <= c < 0x2F920
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F910(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F910Holds(c: uint32)
    requires 0x2F910 <= c < 0x2F920
    ensures Holds(c)
  {
    Ideographs2F910(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F920(c: uint32)
    requires 0x2F920 <= c < 0x2F932
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F920(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F920Holds(c: uint32)
    requires 0x2F920 <= c < 0x2F932
    ensures Holds(c)
  {
    Ideographs2F920(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F932(c: uint32)
    requires 0x2F932 <= c < 0x2F942
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F932(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F932Holds(c: uint32)
    requires 0x2F932 <= c < 0x2F942
    ensures Holds(c)
  {
    Ideographs2F932(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F942(c: uint32)
    requires 0x2F942 <= c < 0x2F954
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F942(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F942Holds(c: uint32)
    requires 0x2F942 <= c < 0x2F954
    ensures Holds(c)
  {
    Ideographs2F942(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F954(c: uint32)
    requires 0x2F954 <= c < 0x2F965
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F954(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F954Holds(c: uint32)
    requires 0x2F954 <= c < 0x2F965
    ensures Holds(c)
  {
    Ideographs2F954(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F965(c: uint32)
    requires 0x2F965 <= c < 0x2F976
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F965(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F965Holds(c: uint32)
    requires 0x2F965 <= c < 0x2F976
    ensures Holds(c)
  {
    Ideographs2F965(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F976(c: uint32)
    requires 0x2F976 <= c < 0x2F987
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F976(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F976Holds(c: uint32)
    requires 0x2F976 <= c < 0x2F987
    ensures Holds(c)
  {
    Ideographs2F976(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F987(c: uint32)
    requires 0x2F987 <= c < 0x2F998
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F987(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F987Holds(c: uint32)
    requires 0x2F987 <= c < 0x2F998
    ensures Holds(c)
  {
    Ideographs2F987(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F998(c: uint32)
    requires 0x2F998 <= c < 0x2F9A8
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F998(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F998Holds(c: uint32)
    requires 0x2F998 <= c < 0x2F9A8
    ensures Holds(c)
  {
    Ideographs2F998(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9A8(c: uint32)
    requires 0x2F9A8 <= c < 0x2F9B9
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9A8(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9A8Holds(c: uint32)
    requires 0x2F9A8 <= c < 0x2F9B9
    ensures Holds(c)
  {
    Ideographs2F9A8(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9B9(c: uint32)
    requires 0x2F9B9 <= c < 0x2F9CA
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9B9(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9B9Holds(c: uint32)
    requires 0x2F9B9 <= c < 0x2F9CA
    ensures Holds(c)
  {
    Ideographs2F9B9(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9CA(c: uint32)
    requires 0x2F9CA <= c < 0x2F9DB
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9CA(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9CAHolds(c: uint32)
    requires 0x2F9CA <= c < 0x2F9DB
    ensures Holds(c)
  {
    Ideographs2F9CA(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9DB(c: uint32)
    requires 0x2F9DB <= c < 0x2F9EB
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9DB(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9DBHolds(c: uint32)
    requires 0x2F9DB <= c < 0x2F9EB
    ensures Holds(c)
  {
    Ideographs2F9DB(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9EB(c: uint32)
    requires 0x2F9EB <= c < 0x2F9FC
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9EB(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9EBHolds(c: uint32)
    requires 0x2F9EB <= c < 0x2F9FC
    ensures Holds(c)
  {
    Ideographs2F9EB(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2F9FC(c: uint32)
    requires 0x2F9FC <= c < 0x2FA0E
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2F9FC(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2F9FCHolds(c: uint32)
    requires 0x2F9FC <= c < 0x2FA0E
    ensures Holds(c)
  {
    Ideographs2F9FC(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma Ideographs2FA0E(c: uint32)
    requires 0x2FA0E <= c < 0x110000
    ensures IsForIdeograph(c)
  {
    reveal First(), FirstFrom2FA0E(), Kind(), KindFrom1E2AE(), Second(), SecondFrom11939();
  }

  lemma FirstFrom2FA0EHolds(c: uint32)
    requires 0x2FA0E <= c < 0x110000
    ensures Holds(c)
  {
    Ideographs2FA0E(c);
    if FirstOf(c) != 0 { IdeographHasNoParts(FirstOf(c)); }
  }

  lemma SyllableHolds(c: uint32)
    requires IsSyllable(c)
    ensures Holds(c)
  {
    reveal First(), FirstFrom0FAD(), Kind(), KindFrom1039(), KindFromA953(), SyllableFirst(), SyllableSecond();
  }

  lemma AllHold(c: uint32)
    requires c < 0x110000
    ensures Holds(c)
  {
    if IsSyllable(c) { SyllableHolds(c); return; }
    if c < 0x22E2 {
      if c < 0x1E1A {
        if c < 0x342 {
          if c < 0x16B {
            if c < 0x11B {
              if c < 0xEC {
                FirstFrom0000Holds(c);
              } else {
                if c < 0x109 {
                  FirstFrom00ECHolds(c);
                } else {
                  FirstFrom0109Holds(c);
                }
              }
            } else {
              if c < 0x144 {
                if c < 0x12E {
                  FirstFrom011BHolds(c);
                } else {
                  FirstFrom012EHolds(c);
                }
              } else {
                if c < 0x159 {
                  FirstFrom0144Holds(c);
                } else {
                  FirstFrom0159Holds(c);
                }
              }
            }
          } else {
            if c < 0x1E8 {
              if c < 0x17D {
                FirstFrom016BHolds(c);
              } else {
                if c < 0x1D5 {
                  FirstFrom017DHolds(c);
                } else {
                  FirstFrom01D5Holds(c);
                }
              }
            } else {
              if c < 0x20E {
                if c < 0x1FC {
                  FirstFrom01E8Holds(c);
                } else {
                  FirstFrom01FCHolds(c);
                }
              } else {
                if c < 0x220 {
                  FirstFrom020EHolds(c);
                } else {
                  FirstFrom0220Holds(c);
                }
              }
            }
          }
        } else {
          if c < 0x958 {
            if c < 0x452 {
              if c < 0x38E {
                FirstFrom0342Holds(c);
              } else {
                if c < 0x3D3 {
                  FirstFrom038EHolds(c);
                } else {
                  FirstFrom03D3Holds(c);
                }
              }
            } else {
              if c < 0x4E7 {
                if c < 0x4D3 {
                  FirstFrom0452Holds(c);
                } else {
                  FirstFrom04D3Holds(c);
                }
              } else {
                if c < 0x622 {
                  FirstFrom04E7Holds(c);
                } else {
                  FirstFrom0622Holds(c);
                }
              }
            }
          } else {
            if c < 0xF73 {
              if c < 0xBCA {
                if c < 0xA36 {
                  FirstFrom0958Holds(c);
                } else {
                  FirstFrom0A36Holds(c);
                }
              } else {
                if c < 0xDDB {
                  FirstFrom0BCAHolds(c);
                } else {
                  FirstFrom0DDBHolds(c);
                }
              }
            } else {
              if c < 0x1B3B {
                if c < 0xFAD {
                  FirstFrom0F73Holds(c);
                } else {
                  FirstFrom0FADHolds(c);
                }
              } else {
                if c < 0x1E09 {
                  FirstFrom1B3BHolds(c);
                } else {
                  FirstFrom1E09Holds(c);
                }
              }
            }
          }
        }
      } else {
        if c < 0x1F1D {
          if c < 0x1E96 {
            if c < 0x1E50 {
              if c < 0x1E2C {
                FirstFrom1E1AHolds(c);
              } else {
                if c < 0x1E3E {
                  FirstFrom1E2CHolds(c);
                } else {
                  FirstFrom1E3EHolds(c);
                }
              }
            } else {
              if c < 0x1E73 {
                if c < 0x1E61 {
                  FirstFrom1E50Holds(c);
                } else {
                  FirstFrom1E61Holds(c);
                }
              } else {
                if c < 0x1E84 {
                  FirstFrom1E73Holds(c);
                } else {
                  FirstFrom1E84Holds(c);
                }
              }
            }
          } else {
            if c < 0x1ECD {
              if c < 0x1EAA {
                FirstFrom1E96Holds(c);
              } else {
                if c < 0x1EBC {
                  FirstFrom1EAAHolds(c);
                } else {
                  FirstFrom1EBCHolds(c);
                }
              }
            } else {
              if c < 0x1EF0 {
                if c < 0x1EDF {
                  FirstFrom1ECDHolds(c);
                } else {
                  FirstFrom1EDFHolds(c);
                }
              } else {
                if c < 0x1F08 {
                  FirstFrom1EF0Holds(c);
                } else {
                  FirstFrom1F08Holds(c);
                }
              }
            }
          }
        } else {
          if c < 0x1FA5 {
            if c < 0x1F5C {
              if c < 0x1F33 {
                FirstFrom1F1DHolds(c);
              } else {
                if c < 0x1F46 {
                  FirstFrom1F33Holds(c);
                } else {
                  FirstFrom1F46Holds(c);
                }
              }
            } else {
              if c < 0x1F82 {
                if c < 0x1F6F {
                  FirstFrom1F5CHolds(c);
                } else {
                  FirstFrom1F6FHolds(c);
                }
              } else {
                if c < 0x1F93 {
                  FirstFrom1F82Holds(c);
                } else {
                  FirstFrom1F93Holds(c);
                }
              }
            }
          } else {
            if c < 0x1FFC {
              if c < 0x1FCC {
                if c < 0x1FB7 {
                  FirstFrom1FA5Holds(c);
                } else {
                  FirstFrom1FB7Holds(c);
                }
              } else {
                if c < 0x1FE7 {
                  FirstFrom1FCCHolds(c);
                } else {
                  FirstFrom1FE7Holds(c);
                }
              }
            } else {
              if c < 0x2248 {
                if c < 0x21CE {
                  FirstFrom1FFCHolds(c);
                } else {
                  FirstFrom21CEHolds(c);
                }
              } else {
                if c < 0x2279 {
                  FirstFrom2248Holds(c);
                } else {
                  FirstFrom2279Holds(c);
                }
              }
            }
          }
        }
      }
    } else {
      if c < 0x2F831 {
        if c < 0xF9EA {
          if c < 0xF91E {
            if c < 0x307E {
              if c < 0x3050 {
                FirstFrom22E2Holds(c);
              } else {
                if c < 0x3062 {
                  FirstFrom3050Holds(c);
                } else {
                  FirstFrom3062Holds(c);
                }
              }
            } else {
              if c < 0x30D2 {
                if c < 0x30B9 {
                  FirstFrom307EHolds(c);
                } else {
                  FirstFrom30B9Holds(c);
                }
              } else {
                if c < 0xF900 {
                  FirstFrom30D2Holds(c);
                } else {
                  FirstFromF900Holds(c);
                }
              }
            }
          } else {
            if c < 0xF975 {
              if c < 0xF93B {
                FirstFromF91EHolds(c);
              } else {
                if c < 0xF958 {
                  FirstFromF93BHolds(c);
                } else {
                  FirstFromF958Holds(c);
                }
              }
            } else {
              if c < 0xF9AF {
                if c < 0xF992 {
                  FirstFromF975Holds(c);
                } else {
                  FirstFromF992Holds(c);
                }
              } else {
                if c < 0xF9CC {
                  FirstFromF9AFHolds(c);
                } else {
                  FirstFromF9CCHolds(c);
                }
              }
            }
          }
        } else {
          if c < 0xFABD {
            if c < 0xFA46 {
              if c < 0xFA07 {
                FirstFromF9EAHolds(c);
              } else {
                if c < 0xFA27 {
                  FirstFromFA07Holds(c);
                } else {
                  FirstFromFA27Holds(c);
                }
              }
            } else {
              if c < 0xFA83 {
                if c < 0xFA65 {
                  FirstFromFA46Holds(c);
                } else {
                  FirstFromFA65Holds(c);
                }
              } else {
                if c < 0xFAA0 {
                  FirstFromFA83Holds(c);
                } else {
                  FirstFromFAA0Holds(c);
                }
              }
            }
          } else {
            if c < 0x11938 {
              if c < 0xFB42 {
                if c < 0xFB1D {
                  FirstFromFABDHolds(c);
                } else {
                  FirstFromFB1DHolds(c);
                }
              } else {
                if c < 0x1112E {
                  FirstFromFB42Holds(c);
                } else {
                  FirstFrom1112EHolds(c);
                }
              }
            } else {
              if c < 0x2F810 {
                if c < 0x2F800 {
                  FirstFrom11938Holds(c);
                } else {
                  FirstFrom2F800Holds(c);
                }
              } else {
                if c < 0x2F821 {
                  FirstFrom2F810Holds(c);
                } else {
                  FirstFrom2F821Holds(c);
                }
              }
            }
          }
        }
      } else {
        if c < 0x2F920 {
          if c < 0x2F8AC {
            if c < 0x2F866 {
              if c < 0x2F844 {
                FirstFrom2F831Holds(c);
              } else {
                if c < 0x2F855 {
                  FirstFrom2F844Holds(c);
                } else {
                  FirstFrom2F855Holds(c);
                }
              }
            } else {
              if c < 0x2F889 {
                if c < 0x2F878 {
                  FirstFrom2F866Holds(c);
                } else {
                  FirstFrom2F878Holds(c);
                }
              } else {
                if c < 0x2F89B {
                  FirstFrom2F889Holds(c);
                } else {
                  FirstFrom2F89BHolds(c);
                }
              }
            }
          } else {
            if c < 0x2F8DD {
              if c < 0x2F8BC {
                FirstFrom2F8ACHolds(c);
              } else {
                if c < 0x2F8CD {
                  FirstFrom2F8BCHolds(c);
                } else {
                  FirstFrom2F8CDHolds(c);
                }
              }
            } else {
              if c < 0x2F8FF {
                if c < 0x2F8EE {
                  FirstFrom2F8DDHolds(c);
                } else {
                  FirstFrom2F8EEHolds(c);
                }
              } else {
                if c < 0x2F910 {
                  FirstFrom2F8FFHolds(c);
                } else {
                  FirstFrom2F910Holds(c);
                }
              }
            }
          }
        } else {
          if c < 0x2F998 {
            if c < 0x2F954 {
              if c < 0x2F932 {
                FirstFrom2F920Holds(c);
              } else {
                if c < 0x2F942 {
                  FirstFrom2F932Holds(c);
                } else {
                  FirstFrom2F942Holds(c);
                }
              }
            } else {
              if c < 0x2F976 {
                if c < 0x2F965 {
                  FirstFrom2F954Holds(c);
                } else {
                  FirstFrom2F965Holds(c);
                }
              } else {
                if c < 0x2F987 {
                  FirstFrom2F976Holds(c);
                } else {
                  FirstFrom2F987Holds(c);
                }
              }
            }
          } else {
            if c < 0x2F9DB {
              if c < 0x2F9B9 {
                if c < 0x2F9A8 {
                  FirstFrom2F998Holds(c);
                } else {
                  FirstFrom2F9A8Holds(c);
                }
              } else {
                if c < 0x2F9CA {
                  FirstFrom2F9B9Holds(c);
                } else {
                  FirstFrom2F9CAHolds(c);
                }
              }
            } else {
              if c < 0x2F9FC {
                if c < 0x2F9EB {
                  FirstFrom2F9DBHolds(c);
                } else {
                  FirstFrom2F9EBHolds(c);
                }
              } else {
                if c < 0x2FA0E {
                  FirstFrom2F9FCHolds(c);
                } else {
                  FirstFrom2FA0EHolds(c);
                }
              }
            }
          }
        }
      }
    }
  }

  lemma With0300From0000Joins(a: uint32)
    requires 0 <= a < 0xCB
    ensures Joins(a, 0x300, With0300(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom01E8(), FirstFrom1E73(), FirstFrom1E96(), FirstFrom1EBC(), FirstFrom1EF0(), FirstFrom1FE7(),
    Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom00F1(), SecondFrom0179(), SecondFrom1E78(), SecondFrom1EA8(),
    SecondFrom1EDA(), SecondFrom1FE3(), With0300(), With0300From0000();
  }

  lemma With0300From00CBJoins(a: uint32)
    requires 0xCB <= a < 0x3A0
    ensures Joins(a, 0x300, With0300(a))
  {
    reveal First(), FirstFrom01D5(), FirstFrom1E09(), FirstFrom1E50(), FirstFrom1E96(), FirstFrom1EAA(), FirstFrom1EBC(), FirstFrom1ECD(), FirstFrom1EDF(),
    FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FE7(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), SecondFrom1E0C(), SecondFrom1E3E(),
    SecondFrom1E78(), SecondFrom1EA8(), SecondFrom1EDA(), SecondFrom1F77(), SecondFrom1FC7(), SecondFrom1FE3(), With0300(), With0300From00CB();
  }

  lemma With0300From03A0Joins(a: uint32)
    requires 0x3A0 <= a < 0x1F12
    ensures Joins(a, 0x300, With0300(a))
  {
    reveal First(), FirstFrom03D3(), FirstFrom0452(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F6F(), FirstFrom1FCC(), FirstFrom1FE7(), Kind(),
    KindFrom0000(), Second(), SecondFrom0345(), SecondFrom0408(), SecondFrom1EDA(), SecondFrom1F0C(), SecondFrom1F59(), SecondFrom1F77(), SecondFrom1FC7(),
    SecondFrom1FE3(), With0300(), With0300From03A0();
  }

  lemma With0300From1F12Joins(a: uint32)
    requires 0x1F12 <= a < 0x110000
    ensures Joins(a, 0x300, With0300(a))
  {
    reveal First(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F33(), FirstFrom1F46(), FirstFrom1F5C(), FirstFrom1FCC(), Kind(), KindFrom0000(), Second(),
    SecondFrom1F0C(), SecondFrom1F32(), SecondFrom1F59(), SecondFrom1FC7(), With0300(), With0300From1F12();
  }

  lemma With0300Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x300, With0300(a))
  {
    if a < 0x3A0 {
      if a < 0xCB {
        With0300From0000Joins(a);
      } else {
        With0300From00CBJoins(a);
      }
    } else {
      if a < 0x1F12 {
        With0300From03A0Joins(a);
      } else {
        With0300From1F12Joins(a);
      }
    }
  }

  lemma With0301From0000Joins(a: uint32)
    requires 0 <= a < 0x75
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom012E(), FirstFrom0144(), FirstFrom0159(), FirstFrom016B(), FirstFrom01E8(), FirstFrom1E2C(),
    FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E73(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom00F1(),
    SecondFrom0116(), SecondFrom0147(), SecondFrom0179(), SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), With0301(), With0301From0000();
  }

  lemma With0301From0075Joins(a: uint32)
    requires 0x75 <= a < 0xDC
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom00EC(), FirstFrom016B(), FirstFrom01E8(), FirstFrom01FC(), FirstFrom0342(), FirstFrom1B3B(), FirstFrom1E2C(), FirstFrom1E3E(),
    FirstFrom1E73(), FirstFrom1E96(), FirstFrom1EBC(), FirstFrom1ECD(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0179(),
    SecondFrom01FA(), SecondFrom0345(), SecondFrom1B08(), SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), SecondFrom1EA8(), With0301(),
    With0301From0075();
  }

  lemma With0301From00DCJoins(a: uint32)
    requires 0xDC <= a < 0x14C
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom01D5(), FirstFrom01E8(), FirstFrom01FC(), FirstFrom1E09(), FirstFrom1E2C(), FirstFrom1E3E(), FirstFrom1E96(), FirstFrom1EAA(),
    FirstFrom1EBC(), FirstFrom1ECD(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), SecondFrom01FA(), SecondFrom1B08(), SecondFrom1E0C(),
    SecondFrom1E3E(), SecondFrom1E78(), SecondFrom1EA8(), With0301(), With0301From00DC();
  }

  lemma With0301From014CJoins(a: uint32)
    requires 0x14C <= a < 0x433
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom0342(), FirstFrom038E(), FirstFrom03D3(), FirstFrom1E50(), FirstFrom1E73(), FirstFrom1ECD(), FirstFrom1EDF(), Kind(),
    KindFrom0000(), Second(), SecondFrom0345(), SecondFrom0408(), SecondFrom1E3E(), SecondFrom1E78(), SecondFrom1EDA(), With0301(), With0301From014C();
  }

  lemma With0301From0433Joins(a: uint32)
    requires 0x433 <= a < 0x1F32
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom0452(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F33(), Kind(), KindFrom0000(), Second(), SecondFrom0408(),
    SecondFrom1EDA(), SecondFrom1F0C(), SecondFrom1F32(), With0301(), With0301From0433();
  }

  lemma With0301From1F32Joins(a: uint32)
    requires 0x1F32 <= a < 0x110000
    ensures Joins(a, 0x301, With0301(a))
  {
    reveal First(), FirstFrom1F33(), FirstFrom1F46(), FirstFrom1F5C(), FirstFrom1FCC(), Kind(), KindFrom0000(), Second(), SecondFrom1F32(), SecondFrom1F59(),
    SecondFrom1FC7(), With0301(), With0301From1F32();
  }

  lemma With0301Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x301, With0301(a))
  {
    if a < 0x14C {
      if a < 0x75 {
        With0301From0000Joins(a);
      } else {
        if a < 0xDC {
          With0301From0075Joins(a);
        } else {
          With0301From00DCJoins(a);
        }
      }
    } else {
      if a < 0x433 {
        With0301From014CJoins(a);
      } else {
        if a < 0x1F32 {
          With0301From0433Joins(a);
        } else {
          With0301From1F32Joins(a);
        }
      }
    }
  }

  lemma With0302From0000Joins(a: uint32)
    requires 0 <= a < 0x65
    ensures Joins(a, 0x302, With0302(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom0109(), FirstFrom011B(), FirstFrom012E(), FirstFrom0159(), FirstFrom016B(), FirstFrom1E84(),
    Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom1E78(), With0302(),
    With0302From0000();
  }

  lemma With0302From0065Joins(a: uint32)
    requires 0x65 <= a < 0x110000
    ensures Joins(a, 0x302, With0302(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom011B(), FirstFrom012E(), FirstFrom0159(), FirstFrom016B(), FirstFrom1E84(), FirstFrom1EAA(),
    FirstFrom1EBC(), FirstFrom1ECD(), Kind(), KindFrom0000(), Second(), SecondFrom00D7(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(),
    SecondFrom1E78(), SecondFrom1EA8(), With0302(), With0302From0065();
  }

  lemma With0302Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x302, With0302(a))
  {
    if a < 0x65 {
      With0302From0000Joins(a);
    } else {
      With0302From0065Joins(a);
    }
  }

  lemma With0303From0000Joins(a: uint32)
    requires 0 <= a < 0x76
    ensures Joins(a, 0x303, With0303(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom011B(), FirstFrom0159(), FirstFrom1E73(), FirstFrom1EBC(), FirstFrom1EF0(), Kind(),
    KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom1E78(), SecondFrom1EA8(),
    SecondFrom1EDA(), With0303(), With0303From0000();
  }

  lemma With0303From0076Joins(a: uint32)
    requires 0x76 <= a < 0x110000
    ensures Joins(a, 0x303, With0303(a))
  {
    reveal First(), FirstFrom1E73(), FirstFrom1EAA(), FirstFrom1EBC(), FirstFrom1ECD(), FirstFrom1EDF(), FirstFrom1EF0(), Kind(), KindFrom0000(), Second(),
    SecondFrom1E78(), SecondFrom1EA8(), SecondFrom1EDA(), With0303(), With0303From0076();
  }

  lemma With0303Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x303, With0303(a))
  {
    if a < 0x76 {
      With0303From0000Joins(a);
    } else {
      With0303From0076Joins(a);
    }
  }

  lemma With0304From0000Joins(a: uint32)
    requires 0 <= a < 0xE7
    ensures Joins(a, 0x304, With0304(a))
  {
    reveal First(), FirstFrom00EC(), FirstFrom0109(), FirstFrom011B(), FirstFrom0144(), FirstFrom0159(), FirstFrom016B(), FirstFrom01D5(), FirstFrom0220(),
    FirstFrom1E1A(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom0179(), SecondFrom01FA(),
    SecondFrom1E0C(), With0304(), With0304From0000();
  }

  lemma With0304From00E7Joins(a: uint32)
    requires 0xE7 <= a < 0x110000
    ensures Joins(a, 0x304, With0304(a))
  {
    reveal First(), FirstFrom01D5(), FirstFrom01E8(), FirstFrom0220(), FirstFrom04D3(), FirstFrom04E7(), FirstFrom1E2C(), FirstFrom1E50(), FirstFrom1FA5(),
    FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FE7(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), SecondFrom01FA(), SecondFrom04D0(),
    SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1F77(), SecondFrom1FC7(), SecondFrom1FE3(), With0304(), With0304From00E7();
  }

  lemma With0304Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x304, With0304(a))
  {
    if a < 0xE7 {
      With0304From0000Joins(a);
    } else {
      With0304From00E7Joins(a);
    }
  }

  lemma With0306From0000Joins(a: uint32)
    requires 0 <= a < 0x399
    ensures Joins(a, 0x306, With0306(a))
  {
    reveal First(), FirstFrom00EC(), FirstFrom0109(), FirstFrom011B(), FirstFrom0144(), FirstFrom016B(), FirstFrom1E1A(), FirstFrom1FB7(), Kind(),
    KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom1E0C(), SecondFrom1F77(), With0306(), With0306From0000();
  }

  lemma With0306From0399Joins(a: uint32)
    requires 0x399 <= a < 0x110000
    ensures Joins(a, 0x306, With0306(a))
  {
    reveal First(), FirstFrom03D3(), FirstFrom0452(), FirstFrom04D3(), FirstFrom1EAA(), FirstFrom1FA5(), FirstFrom1FCC(), FirstFrom1FE7(), Kind(),
    KindFrom0000(), Second(), SecondFrom0408(), SecondFrom04D0(), SecondFrom1EA8(), SecondFrom1F77(), SecondFrom1FC7(), SecondFrom1FE3(), With0306(),
    With0306From0399();
  }

  lemma With0306Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x306, With0306(a))
  {
    if a < 0x399 {
      With0306From0000Joins(a);
    } else {
      With0306From0399Joins(a);
    }
  }

  lemma With0307From0000Joins(a: uint32)
    requires 0 <= a < 0x67
    ensures Joins(a, 0x307, With0307(a))
  {
    reveal First(), FirstFrom0109(), FirstFrom011B(), FirstFrom012E(), FirstFrom016B(), FirstFrom0220(), FirstFrom1B3B(), FirstFrom1E09(), FirstFrom1E1A(),
    FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E61(), FirstFrom1E84(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(),
    SecondFrom0179(), SecondFrom01FA(), SecondFrom1B08(), SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), With0307(), With0307From0000();
  }

  lemma With0307From0067Joins(a: uint32)
    requires 0x67 <= a < 0x110000
    ensures Joins(a, 0x307, With0307(a))
  {
    reveal First(), FirstFrom011B(), FirstFrom016B(), FirstFrom0220(), FirstFrom1E1A(), FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E61(), FirstFrom1E84(),
    FirstFrom1E96(), FirstFromFB42(), Kind(), KindFrom0000(), Second(), SecondFrom0116(), SecondFrom0179(), SecondFrom01FA(), SecondFrom1E0C(),
    SecondFrom1E3E(), SecondFrom1E78(), SecondFromFB46(), With0307(), With0307From0067();
  }

  lemma With0307Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x307, With0307(a))
  {
    if a < 0x67 {
      With0307From0000Joins(a);
    } else {
      With0307From0067Joins(a);
    }
  }

  lemma With0308From0000Joins(a: uint32)
    requires 0 <= a < 0x3C6
    ensures Joins(a, 0x308, With0308(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom00EC(), FirstFrom016B(), FirstFrom038E(), FirstFrom1E1A(), FirstFrom1E3E(), FirstFrom1E73(), FirstFrom1E84(),
    FirstFrom1E96(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom00F1(), SecondFrom0147(), SecondFrom0345(),
    SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), With0308(), With0308From0000();
  }

  lemma With0308From03C6Joins(a: uint32)
    requires 0x3C6 <= a < 0x110000
    ensures Joins(a, 0x308, With0308(a))
  {
    reveal First(), FirstFrom03D3(), FirstFrom0452(), FirstFrom04D3(), FirstFrom04E7(), Kind(), KindFrom0000(), Second(), SecondFrom0345(), SecondFrom0408(),
    SecondFrom04D0(), With0308(), With0308From03C6();
  }

  lemma With0308Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x308, With0308(a))
  {
    if a < 0x3C6 {
      With0308From0000Joins(a);
    } else {
      With0308From03C6Joins(a);
    }
  }

  lemma With0309Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x309, With0309(a))
  {
    reveal First(), FirstFrom1E96(), FirstFrom1EAA(), FirstFrom1EBC(), FirstFrom1ECD(), FirstFrom1EDF(), FirstFrom1EF0(), Kind(), KindFrom0000(), Second(),
    SecondFrom1E78(), SecondFrom1EA8(), SecondFrom1EDA(), With0309();
  }

  lemma With030AJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x30A, With030A(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom016B(), FirstFrom1E96(), Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(),
    SecondFrom0147(), SecondFrom1E78(), With030A();
  }

  lemma With030BJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x30B, With030B(a))
  {
    reveal First(), FirstFrom0144(), FirstFrom016B(), FirstFrom04E7(), Kind(), KindFrom0000(), Second(), SecondFrom0147(), SecondFrom04D0(), With030B();
  }

  lemma With030CFrom0000Joins(a: uint32)
    requires 0 <= a < 0x64
    ensures Joins(a, 0x30C, With030C(a))
  {
    reveal First(), FirstFrom0109(), FirstFrom012E(), FirstFrom0144(), FirstFrom0159(), FirstFrom017D(), FirstFrom01D5(), FirstFrom01E8(), FirstFrom020E(),
    Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom0179(), SecondFrom01FA(), With030C(),
    With030CFrom0000();
  }

  lemma With030CFrom0064Joins(a: uint32)
    requires 0x64 <= a < 0x110000
    ensures Joins(a, 0x30C, With030C(a))
  {
    reveal First(), FirstFrom0109(), FirstFrom011B(), FirstFrom012E(), FirstFrom0144(), FirstFrom0159(), FirstFrom017D(), FirstFrom01D5(), FirstFrom01E8(),
    FirstFrom020E(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(), SecondFrom0116(), SecondFrom0147(), SecondFrom0179(), SecondFrom01FA(), With030C(),
    With030CFrom0064();
  }

  lemma With030CJoins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x30C, With030C(a))
  {
    if a < 0x64 {
      With030CFrom0000Joins(a);
    } else {
      With030CFrom0064Joins(a);
    }
  }

  lemma With030FJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x30F, With030F(a))
  {
    reveal First(), FirstFrom01FC(), FirstFrom020E(), FirstFrom0452(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), SecondFrom0408(), With030F();
  }

  lemma With0311Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x311, With0311(a))
  {
    reveal First(), FirstFrom01FC(), FirstFrom020E(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), With0311();
  }

  lemma With0313Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x313, With0313(a))
  {
    reveal First(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F33(), FirstFrom1F46(), FirstFrom1F5C(), FirstFrom1FCC(), Kind(),
    KindFrom0000(), Second(), SecondFrom1EDA(), SecondFrom1F0C(), SecondFrom1F32(), SecondFrom1F59(), SecondFrom1FE3(), With0313();
  }

  lemma With0314Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x314, With0314(a))
  {
    reveal First(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F33(), FirstFrom1F46(), FirstFrom1F5C(), FirstFrom1FCC(), FirstFrom1FE7(),
    Kind(), KindFrom0000(), Second(), SecondFrom1EDA(), SecondFrom1F0C(), SecondFrom1F32(), SecondFrom1F59(), SecondFrom1FE3(), With0314();
  }

  lemma With031BJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x31B, With031B(a))
  {
    reveal First(), FirstFrom017D(), Kind(), KindFrom0000(), Second(), SecondFrom0179(), With031B();
  }

  lemma With0323From0000Joins(a: uint32)
    requires 0 <= a < 0x63
    ensures Joins(a, 0x323, With0323(a))
  {
    reveal First(), FirstFrom1B3B(), FirstFrom1E09(), FirstFrom1E1A(), FirstFrom1E2C(), FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E61(), FirstFrom1E73(),
    FirstFrom1E84(), FirstFrom1E96(), FirstFrom1EAA(), FirstFrom1EBC(), FirstFrom1EDF(), FirstFrom1EF0(), Kind(), KindFrom0000(), Second(), SecondFrom1B08(),
    SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), SecondFrom1EA8(), SecondFrom1EDA(), With0323(), With0323From0000();
  }

  lemma With0323From0063Joins(a: uint32)
    requires 0x63 <= a < 0x110000
    ensures Joins(a, 0x323, With0323(a))
  {
    reveal First(), FirstFrom1E09(), FirstFrom1E1A(), FirstFrom1E2C(), FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E61(), FirstFrom1E73(), FirstFrom1E84(),
    FirstFrom1EAA(), FirstFrom1EBC(), FirstFrom1ECD(), FirstFrom1EDF(), FirstFrom1EF0(), Kind(), KindFrom0000(), Second(), SecondFrom1E0C(),
    SecondFrom1E3E(), SecondFrom1E78(), SecondFrom1EA8(), SecondFrom1EDA(), With0323(), With0323From0063();
  }

  lemma With0323Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x323, With0323(a))
  {
    if a < 0x63 {
      With0323From0000Joins(a);
    } else {
      With0323From0063Joins(a);
    }
  }

  lemma With0324Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x324, With0324(a))
  {
    reveal First(), FirstFrom1E61(), FirstFrom1E73(), Kind(), KindFrom0000(), Second(), SecondFrom1E3E(), With0324();
  }

  lemma With0325Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x325, With0325(a))
  {
    reveal First(), FirstFrom1B3B(), Kind(), KindFrom0000(), Second(), SecondFrom1B08(), With0325();
  }

  lemma With0326Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x326, With0326(a))
  {
    reveal First(), FirstFrom020E(), Kind(), KindFrom0000(), Second(), SecondFrom01FA(), With0326();
  }

  lemma With0327Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x327, With0327(a))
  {
    reveal First(), FirstFrom0000(), FirstFrom011B(), FirstFrom012E(), FirstFrom0144(), FirstFrom0159(), FirstFrom0220(), FirstFrom1E09(), FirstFrom1E1A(),
    Kind(), KindFrom0000(), Second(), SecondFrom0000(), SecondFrom00D7(), SecondFrom0116(), SecondFrom0147(), SecondFrom01FA(), SecondFrom1E0C(), With0327();
  }

  lemma With0328Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x328, With0328(a))
  {
    reveal First(), FirstFrom00EC(), FirstFrom0109(), FirstFrom012E(), FirstFrom016B(), FirstFrom01E8(), Kind(), KindFrom0000(), Second(), SecondFrom00F1(),
    SecondFrom0116(), SecondFrom0147(), SecondFrom0179(), With0328();
  }

  lemma With032DJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x32D, With032D(a))
  {
    reveal First(), FirstFrom1E09(), FirstFrom1E2C(), FirstFrom1E3E(), FirstFrom1E61(), FirstFrom1E73(), Kind(), KindFrom0000(), Second(), SecondFrom1E0C(),
    SecondFrom1E3E(), With032D();
  }

  lemma With032EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x32E, With032E(a))
  {
    reveal First(), FirstFrom1E1A(), Kind(), KindFrom0000(), Second(), SecondFrom1E0C(), With032E();
  }

  lemma With0330Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x330, With0330(a))
  {
    reveal First(), FirstFrom1E1A(), FirstFrom1E2C(), FirstFrom1E73(), Kind(), KindFrom0000(), Second(), SecondFrom1E0C(), SecondFrom1E3E(), With0330();
  }

  lemma With0331Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x331, With0331(a))
  {
    reveal First(), FirstFrom1B3B(), FirstFrom1E09(), FirstFrom1E2C(), FirstFrom1E3E(), FirstFrom1E50(), FirstFrom1E61(), FirstFrom1E84(), FirstFrom1E96(),
    Kind(), KindFrom0000(), Second(), SecondFrom1B08(), SecondFrom1E0C(), SecondFrom1E3E(), SecondFrom1E78(), With0331();
  }

  lemma With0338From0000Joins(a: uint32)
    requires 0 <= a < 0x2261
    ensures Joins(a, 0x338, With0338(a))
  {
    reveal First(), FirstFrom1FFC(), FirstFrom21CE(), FirstFrom2248(), Kind(), KindFrom0000(), Second(), SecondFrom1FE3(), SecondFrom21AF(),
    SecondFrom2263(), With0338(), With0338From0000();
  }

  lemma With0338From2261Joins(a: uint32)
    requires 0x2261 <= a < 0x110000
    ensures Joins(a, 0x338, With0338(a))
  {
    reveal First(), FirstFrom2248(), FirstFrom2279(), FirstFrom22E2(), Kind(), KindFrom0000(), Second(), SecondFrom21AF(), SecondFrom2263(), With0338(),
    With0338From2261();
  }

  lemma With0338Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x338, With0338(a))
  {
    if a < 0x2261 {
      With0338From0000Joins(a);
    } else {
      With0338From2261Joins(a);
    }
  }

  lemma With0342Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x342, With0342(a))
  {
    reveal First(), FirstFrom1EF0(), FirstFrom1F08(), FirstFrom1F1D(), FirstFrom1F33(), FirstFrom1F46(), FirstFrom1F5C(), FirstFrom1F6F(), FirstFrom1FA5(),
    FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FE7(), Kind(), KindFrom0000(), Second(), SecondFrom1EDA(), SecondFrom1F0C(), SecondFrom1F32(),
    SecondFrom1F59(), SecondFrom1F77(), SecondFrom1FC7(), SecondFrom1FE3(), With0342();
  }

  lemma With0345From0000Joins(a: uint32)
    requires 0 <= a < 0x1F24
    ensures Joins(a, 0x345, With0345(a))
  {
    reveal First(), FirstFrom1F6F(), FirstFrom1F82(), FirstFrom1F93(), FirstFrom1FA5(), FirstFrom1FB7(), FirstFrom1FCC(), FirstFrom1FE7(), FirstFrom1FFC(),
    Kind(), KindFrom0000(), Second(), SecondFrom1F77(), SecondFrom1FC7(), SecondFrom1FE3(), With0345(), With0345From0000();
  }

  lemma With0345From1F24Joins(a: uint32)
    requires 0x1F24 <= a < 0x110000
    ensures Joins(a, 0x345, With0345(a))
  {
    reveal First(), FirstFrom1F93(), FirstFrom1FA5(), FirstFrom1FB7(), FirstFrom1FE7(), Kind(), KindFrom0000(), Second(), SecondFrom1F77(), SecondFrom1FC7(),
    SecondFrom1FE3(), With0345(), With0345From1F24();
  }

  lemma With0345Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x345, With0345(a))
  {
    if a < 0x1F24 {
      With0345From0000Joins(a);
    } else {
      With0345From1F24Joins(a);
    }
  }

  lemma With0653Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x653, With0653(a))
  {
    reveal First(), FirstFrom0622(), Kind(), KindFrom05C5(), Second(), SecondFrom04D0(), With0653();
  }

  lemma With0654Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x654, With0654(a))
  {
    reveal First(), FirstFrom0622(), Kind(), KindFrom05C5(), Second(), SecondFrom04D0(), SecondFrom06C1(), With0654();
  }

  lemma With0655Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x655, With0655(a))
  {
    reveal First(), FirstFrom0622(), Kind(), KindFrom05C5(), Second(), SecondFrom04D0(), With0655();
  }

  lemma With093CJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x93C, With093C(a))
  {
    reveal First(), FirstFrom0622(), Kind(), KindFrom093C(), Second(), SecondFrom06C1(), With093C();
  }

  lemma With09BEJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x9BE, With09BE(a))
  {
    reveal First(), FirstFrom0958(), Kind(), KindFrom093C(), Second(), SecondFrom06C1(), With09BE();
  }

  lemma With09D7Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x9D7, With09D7(a))
  {
    reveal First(), FirstFrom0958(), Kind(), KindFrom093C(), Second(), SecondFrom06C1(), With09D7();
  }

  lemma With0B3EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xB3E, With0B3E(a))
  {
    reveal First(), FirstFrom0A36(), Kind(), KindFrom0A34(), Second(), SecondFrom0A59(), With0B3E();
  }

  lemma With0B56Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xB56, With0B56(a))
  {
    reveal First(), FirstFrom0A36(), Kind(), KindFrom0A34(), Second(), SecondFrom0A59(), With0B56();
  }

  lemma With0B57Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xB57, With0B57(a))
  {
    reveal First(), FirstFrom0A36(), Kind(), KindFrom0A34(), Second(), SecondFrom0A59(), With0B57();
  }

  lemma With0BBEJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xBBE, With0BBE(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), With0BBE();
  }

  lemma With0BD7Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xBD7, With0BD7(a))
  {
    reveal First(), FirstFrom0A36(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), With0BD7();
  }

  lemma With0C56Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xC56, With0C56(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), With0C56();
  }

  lemma With0CC2Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xCC2, With0CC2(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), With0CC2();
  }

  lemma With0CD5Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xCD5, With0CD5(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), SecondFrom0CCB(), With0CD5();
  }

  lemma With0CD6Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xCD6, With0CD6(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0A59(), With0CD6();
  }

  lemma With0D3EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xD3E, With0D3E(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0BBE(), Second(), SecondFrom0CCB(), With0D3E();
  }

  lemma With0D57Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xD57, With0D57(a))
  {
    reveal First(), FirstFrom0BCA(), Kind(), KindFrom0D4D(), Second(), SecondFrom0CCB(), With0D57();
  }

  lemma With0DCAJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xDCA, With0DCA(a))
  {
    reveal First(), FirstFrom0BCA(), FirstFrom0DDB(), Kind(), KindFrom0D4D(), Second(), SecondFrom0CCB(), With0DCA();
  }

  lemma With0DCFJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xDCF, With0DCF(a))
  {
    reveal First(), FirstFrom0DDB(), Kind(), KindFrom0D4D(), Second(), SecondFrom0CCB(), With0DCF();
  }

  lemma With0DDFJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0xDDF, With0DDF(a))
  {
    reveal First(), FirstFrom0DDB(), Kind(), KindFrom0D4D(), Second(), SecondFrom0CCB(), With0DDF();
  }

  lemma With102EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x102E, With102E(a))
  {
    reveal First(), FirstFrom0FAD(), Kind(), KindFrom0F80(), Second(), SecondFrom0F74(), With102E();
  }

  lemma With1B35Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x1B35, With1B35(a))
  {
    reveal First(), FirstFrom0FAD(), FirstFrom1B3B(), Kind(), KindFrom1AEC(), Second(), SecondFrom0F74(), SecondFrom1B08(), With1B35();
  }

  lemma With3099From0000Joins(a: uint32)
    requires 0 <= a < 0x30AB
    ensures Joins(a, 0x3099, With3099(a))
  {
    reveal First(), FirstFrom22E2(), FirstFrom3050(), FirstFrom3062(), FirstFrom307E(), FirstFrom30D2(), Kind(), KindFrom302B(), Second(), SecondFrom2263(),
    SecondFrom304F(), SecondFrom3068(), SecondFrom30C7(), With3099(), With3099From0000();
  }

  lemma With3099From30ABJoins(a: uint32)
    requires 0x30AB <= a < 0x110000
    ensures Joins(a, 0x3099, With3099(a))
  {
    reveal First(), FirstFrom307E(), FirstFrom30B9(), FirstFrom30D2(), Kind(), KindFrom302B(), Second(), SecondFrom3068(), SecondFrom30AE(),
    SecondFrom30C7(), With3099(), With3099From30AB();
  }

  lemma With3099Joins(a: uint32)
    requires a < 0x110000
    ensures Joins(a, 0x3099, With3099(a))
  {
    if a < 0x30AB {
      With3099From0000Joins(a);
    } else {
      With3099From30ABJoins(a);
    }
  }

  lemma With309AJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x309A, With309A(a))
  {
    reveal First(), FirstFrom3062(), FirstFrom30B9(), FirstFrom30D2(), Kind(), KindFrom302B(), Second(), SecondFrom3068(), SecondFrom30C7(), With309A();
  }

  lemma With110BAJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x110BA, With110BA(a))
  {
    reveal First(), FirstFromFB42(), Kind(), KindFrom11047(), Second(), SecondFromFB46(), With110BA();
  }

  lemma With11127Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x11127, With11127(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11047(), Second(), SecondFromFB46(), With11127();
  }

  lemma With1133EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x1133E, With1133E(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFromFB46(), With1133E();
  }

  lemma With11357Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x11357, With11357(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFromFB46(), With11357();
  }

  lemma With113B8Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x113B8, With113B8(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFrom11384(), With113B8();
  }

  lemma With113BBJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x113BB, With113BB(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFrom11384(), With113BB();
  }

  lemma With113C2Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x113C2, With113C2(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFrom11384(), With113C2();
  }

  lemma With113C9Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x113C9, With113C9(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom112EB(), Second(), SecondFrom11384(), SecondFromFB46(), With113C9();
  }

  lemma With114B0Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x114B0, With114B0(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11442(), Second(), SecondFrom11384(), With114B0();
  }

  lemma With114BAJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x114BA, With114BA(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11442(), Second(), SecondFrom11384(), With114BA();
  }

  lemma With114BDJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x114BD, With114BD(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11442(), Second(), SecondFrom11384(), With114BD();
  }

  lemma With115AFJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x115AF, With115AF(a))
  {
    reveal First(), FirstFrom1112E(), Kind(), KindFrom11442(), Second(), SecondFrom11384(), With115AF();
  }

  lemma With11930Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x11930, With11930(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom1172B(), Second(), SecondFrom11384(), With11930();
  }

  lemma With1611EJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x1611E, With1611E(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom11D97(), Second(), SecondFrom11939(), With1611E();
  }

  lemma With1611FJoins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x1611F, With1611F(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom11D97(), Second(), SecondFrom11939(), With1611F();
  }

  lemma With16120Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x16120, With16120(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom11D97(), Second(), SecondFrom11939(), With16120();
  }

  lemma With16129Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x16129, With16129(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom11D97(), Second(), SecondFrom11939(), With16129();
  }

  lemma With16D67Joins(a: uint32)
    requires 0 <= a < 0x110000
    ensures Joins(a, 0x16D67, With16D67(a))
  {
    reveal First(), FirstFrom11938(), Kind(), KindFrom11D97(), Second(), SecondFrom11939(), With16D67();
  }

  lemma CompositeOfFrom0000Joins(a: uint32, b: uint32)
    requires 0 <= b < 0x329 && a < 0x110000
    ensures Joins(a, b, CompositeOf(a, b))
  {
    reveal CompositeOf(), CompositeOfFrom0000();
    if b == 0x300 { With0300Joins(a); }
    if b == 0x301 { With0301Joins(a); }
    if b == 0x302 { With0302Joins(a); }
    if b == 0x303 { With0303Joins(a); }
    if b == 0x304 { With0304Joins(a); }
    if b == 0x306 { With0306Joins(a); }
    if b == 0x307 { With0307Joins(a); }
    if b == 0x308 { With0308Joins(a); }
    if b == 0x309 { With0309Joins(a); }
    if b == 0x30A { With030AJoins(a); }
    if b == 0x30B { With030BJoins(a); }
    if b == 0x30C { With030CJoins(a); }
    if b == 0x30F { With030FJoins(a); }
    if b == 0x311 { With0311Joins(a); }
    if b == 0x313 { With0313Joins(a); }
    if b == 0x314 { With0314Joins(a); }
    if b == 0x31B { With031BJoins(a); }
    if b == 0x323 { With0323Joins(a); }
    if b == 0x324 { With0324Joins(a); }
    if b == 0x325 { With0325Joins(a); }
    if b == 0x326 { With0326Joins(a); }
    if b == 0x327 { With0327Joins(a); }
    if b == 0x328 { With0328Joins(a); }
  }

  lemma CompositeOfFrom0329Joins(a: uint32, b: uint32)
    requires 0x329 <= b < 0xBD7 && a < 0x110000
    ensures Joins(a, b, CompositeOf(a, b))
  {
    reveal CompositeOf(), CompositeOfFrom0329();
    if b == 0x32D { With032DJoins(a); }
    if b == 0x32E { With032EJoins(a); }
    if b == 0x330 { With0330Joins(a); }
    if b == 0x331 { With0331Joins(a); }
    if b == 0x338 { With0338Joins(a); }
    if b == 0x342 { With0342Joins(a); }
    if b == 0x345 { With0345Joins(a); }
    if b == 0x653 { With0653Joins(a); }
    if b == 0x654 { With0654Joins(a); }
    if b == 0x655 { With0655Joins(a); }
    if b == 0x93C { With093CJoins(a); }
    if b == 0x9BE { With09BEJoins(a); }
    if b == 0x9D7 { With09D7Joins(a); }
    if b == 0xB3E { With0B3EJoins(a); }
    if b == 0xB56 { With0B56Joins(a); }
    if b == 0xB57 { With0B57Joins(a); }
    if b == 0xBBE { With0BBEJoins(a); }
  }

  lemma CompositeOfFrom0BD7Joins(a: uint32, b: uint32)
    requires 0xBD7 <= b < 0x1133E && a < 0x110000
    ensures Joins(a, b, CompositeOf(a, b))
  {
    reveal CompositeOf(), CompositeOfFrom0BD7();
    if b == 0xBD7 { With0BD7Joins(a); }
    if b == 0xC56 { With0C56Joins(a); }
    if b == 0xCC2 { With0CC2Joins(a); }
    if b == 0xCD5 { With0CD5Joins(a); }
    if b == 0xCD6 { With0CD6Joins(a); }
    if b == 0xD3E { With0D3EJoins(a); }
    if b == 0xD57 { With0D57Joins(a); }
    if b == 0xDCA { With0DCAJoins(a); }
    if b == 0xDCF { With0DCFJoins(a); }
    if b == 0xDDF { With0DDFJoins(a); }
    if b == 0x102E { With102EJoins(a); }
    if b == 0x1B35 { With1B35Joins(a); }
    if b == 0x3099 { With3099Joins(a); }
    if b == 0x309A { With309AJoins(a); }
    if b == 0x110BA { With110BAJoins(a); }
    if b == 0x11127 { With11127Joins(a); }
  }

  lemma CompositeOfFrom1133EJoins(a: uint32, b: uint32)
    requires 0x1133E <= b < 0x110000 && a < 0x110000
    ensures Joins(a, b, CompositeOf(a, b))
  {
    reveal CompositeOf(), CompositeOfFrom1133E();
    if b == 0x1133E { With1133EJoins(a); }
    if b == 0x11357 { With11357Joins(a); }
    if b == 0x113B8 { With113B8Joins(a); }
    if b == 0x113BB { With113BBJoins(a); }
    if b == 0x113C2 { With113C2Joins(a); }
    if b == 0x113C9 { With113C9Joins(a); }
    if b == 0x114B0 { With114B0Joins(a); }
    if b == 0x114BA { With114BAJoins(a); }
    if b == 0x114BD { With114BDJoins(a); }
    if b == 0x115AF { With115AFJoins(a); }
    if b == 0x11930 { With11930Joins(a); }
    if b == 0x1611E { With1611EJoins(a); }
    if b == 0x1611F { With1611FJoins(a); }
    if b == 0x16120 { With16120Joins(a); }
    if b == 0x16129 { With16129Joins(a); }
    if b == 0x16D67 { With16D67Joins(a); }
  }

  lemma SyllableJoins(a: uint32, b: uint32)
    requires 0x1161 <= b < 0x11C3
    ensures Joins(a, b, Composite(a, b))
  {
    reveal Kind(), KindFrom1039(), SyllableFirst(), SyllableSecond();
  }

  lemma AllJoin(a: uint32, b: uint32)
    requires a < 0x110000 && b < 0x110000
    ensures Joins(a, b, Composite(a, b))
  {
    if 0x1161 <= b < 0x11C3 { SyllableJoins(a, b); return; }
    if b < 0x300 { return; }
    if b < 0xBD7 {
      if b < 0x329 {
        CompositeOfFrom0000Joins(a, b);
      } else {
        CompositeOfFrom0329Joins(a, b);
      }
    } else {
      if b < 0x1133E {
        CompositeOfFrom0BD7Joins(a, b);
      } else {
        CompositeOfFrom1133EJoins(a, b);
      }
    }
  }
}
