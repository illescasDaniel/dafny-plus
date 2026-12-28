module PlusCoreTests.BuffersTests {
  import opened Plus.Buffers
  import opened Std.BoundedInts

  // Past the sizes at which the array grows, and past the largest one.
  method {:test} GrowsOneByOne() {
    var sizes := [0, 1, 15, 16, 17, 64, 65, 1024, 1025, 8191, 8192, 8193, 20_000];
    for i := 0 to |sizes| {
      var b := new Buffer<nat>();
      for k := 0 to sizes[i] invariant b.Valid() && fresh(b.Own()) { b.Put(k); }
      var all := b.Contents();
      expect all == seq(sizes[i], k => k), "wrong";
    }
  }

  // Short and long sequences in between, which are kept in different ways.
  method {:test} KeepsTheOrder() {
    var b := new Buffer<char>();
    var expected := "";
    var lengths := [3, 127, 128, 1, 9000, 0, 16, 128, 128, 5];
    for i := 0 to |lengths| invariant b.Valid() && fresh(b.Own()) {
      var piece := seq(lengths[i], k requires 0 <= k => (k % 26 + 97) as char);
      b.PutAll(piece);
      b.Put('.');
      expected := expected + piece + ".";
      var now := b.Contents();
      expect now == expected;
    }
  }

  // What was taken out does not change afterwards.
  method {:test} ContentsAreAValue() {
    var b := new Buffer<char>();
    b.PutAll("ab");
    var before := b.Contents();
    b.Put('c');
    var after := b.Contents();
    expect before == "ab" && after == "abc";
  }

  method {:test} Sizes() {
    var none := Size<char>([]);
    var some := Size([1, 2, 3]);
    expect none == 0 && some == 3;
  }
}
