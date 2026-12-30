module PlusCoreTests.Utf8Tests {
  import Plus.Utf8
  import opened Std.Wrappers
  import opened Std.BoundedInts

  method {:test} EncodesEachLength() {
    expect Utf8.Encode("A") == [0x41];
    expect Utf8.Encode("é") == [0xC3, 0xA9];
    expect Utf8.Encode("€") == [0xE2, 0x82, 0xAC];
    expect Utf8.Encode("😀") == [0xF0, 0x9F, 0x98, 0x80];
    expect Utf8.Encode("") == [];
  }

  method {:test} DecodeUndoesEncode() {
    var s := "naïve café — 日本語 😀";
    expect Utf8.Decode(Utf8.Encode(s)) == Success(s);
  }

  method {:test} RejectsIllFormedInput() {
    expect Utf8.Decode([0x41, 0xFF]) == Failure(Utf8.InvalidSequence(1));       // not a lead byte
    expect Utf8.Decode([0xC3]) == Failure(Utf8.InvalidSequence(0));             // truncated
    expect Utf8.Decode([0xC0, 0x80]) == Failure(Utf8.InvalidSequence(0));       // overlong
    expect Utf8.Decode([0xED, 0xA0, 0x80]) == Failure(Utf8.InvalidSequence(0)); // surrogate
    expect Utf8.Decode([0xF4, 0x90, 0x80, 0x80]) == Failure(Utf8.InvalidSequence(0)); // > U+10FFFF
    expect Utf8.Decode([0x61, 0x80]) == Failure(Utf8.InvalidSequence(1));       // stray continuation
  }

  // IsText: whether Decode would succeed, without making the text.
  method {:test} WhetherBytesAreText() {
    var good: seq<seq<uint8>> := [[], [0x41], [0xC3, 0xA9], [0xDF, 0xBF, 0x41], [0xE2, 0x82, 0xAC], [0xF0, 0x9F, 0x98, 0x80, 0xC2, 0x80]];
    var bad: seq<seq<uint8>> := [
      [0x41, 0xFF], [0xC3], [0x41, 0xC3], [0xC3, 0x41], [0xC0, 0x80], [0xC1, 0xBF], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80],
      [0x61, 0x80], [0xE2, 0x82], [0xF0, 0x9F, 0x98]];
    for i := 0 to |good| { expect Utf8.IsText(good[i]) && Utf8.Decode(good[i]).Success?, i; }
    for i := 0 to |bad| { expect !Utf8.IsText(bad[i]) && Utf8.Decode(bad[i]).Failure?, i; }
    expect Utf8.IsText(Utf8.Encode("naïve café — 日本語 😀"));
  }

  // Long inputs must not overflow the stack or take quadratic time.
  method {:test} LongInput() {
    var chunk := "0123456789 añ€😀\n";
    var text := "";
    for i := 0 to 50000 { text := text + chunk; }
    var bytes := Utf8.Encode(text);
    expect |bytes| == 50000 * 22;
    expect Utf8.Decode(bytes) == Success(text);
    expect Utf8.IsText(bytes) && !Utf8.IsText(bytes + [0x80]);
  }

  method {:test} LengthOfTheBytes() {
    var texts := ["", "abc", "naïve café — 日本語 😀", "\U{7F}\U{80}\U{7FF}\U{800}\U{FFFF}\U{10000}\U{10FFFF}"];
    for i := 0 to |texts| {
      var bytes := Utf8.Encode(texts[i]);
      expect Utf8.Length(texts[i]) == |bytes| && Utf8.Decode(bytes) == Success(texts[i]), texts[i];
    }
  }

  method {:test} WhateverIsInIt() {
    expect Utf8.DecodeAll([]) == "" && Utf8.DecodeAll(Utf8.Encode("é€😀a")) == "é€😀a";
    expect Utf8.DecodeAll([65, 0xFF, 66, 0xC3]) == "A\U{FFFD}B\U{FFFD}" && Utf8.DecodeAll([0xC3, 10]) == "\U{FFFD}\n";
  }

  // Of every length up to some hundreds, with the first character that is not ASCII at different places.
  method {:test} MixedTexts() {
    for length := 0 to 300 {
      var s := seq(length, i requires 0 <= i => if i % 97 == length % 97 then '€' else if i % 101 == 5 then '😀' else 'x');
      expect Utf8.Decode(Utf8.Encode(s)) == Success(s);
      expect Utf8.Decode(Utf8.Encode(s) + [0xFF]) == Failure(Utf8.InvalidSequence(Utf8.Length(s)));
    }
  }
}
