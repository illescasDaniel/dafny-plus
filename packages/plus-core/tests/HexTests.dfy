module PlusCoreTests.HexTests {
  import Plus.Hex
  import opened Std.BoundedInts

  method {:test} BothWays() {
    expect Hex.OfBytes([]) == "";
    expect Hex.OfBytes([0x00, 0x7F, 0xFF, 0xA0]) == "007fffa0";
    expect Hex.ToBytes("007FffA0").Success?;
    expect Hex.ToBytes("007FffA0").value == [0x00, 0x7F, 0xFF, 0xA0];
    expect Hex.ToBytes("abc").Failure?;
    expect Hex.ToBytes("zz").Failure?;
  }

  method {:test} LongBytes() {
    var bytes: seq<uint8> := seq(300_000, i requires 0 <= i => (i % 256) as uint8);
    var back := Hex.ToBytes(Hex.OfBytes(bytes));
    expect back.Success? && back.value == bytes;
  }
}
