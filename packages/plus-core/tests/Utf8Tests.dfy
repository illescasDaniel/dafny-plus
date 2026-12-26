module PlusCoreTests.Utf8Tests {
  import Plus.Utf8
  import opened Std.Wrappers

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

  // Long inputs must not overflow the stack or take quadratic time.
  method {:test} LongInput() {
    var chunk := "0123456789 añ€😀\n";
    var text := "";
    for i := 0 to 50000 { text := text + chunk; }
    var bytes := Utf8.Encode(text);
    expect |bytes| == 50000 * 22;
    expect Utf8.Decode(bytes) == Success(text);
  }
}
