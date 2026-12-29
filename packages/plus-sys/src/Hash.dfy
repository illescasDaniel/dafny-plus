// Plus.Hash: SHA-256. The digest is bytes; Plus.Hex writes it as text.
module Plus.Hash {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Files

  // The SHA-256 digest of `bytes`. A function: equal bytes have equal digests. The length is trusted,
  // not proved. The program ends if the system has no SHA-256; it never gets a wrong digest.
  function {:extern "Plus.HashExterns", "Sha256"} {:axiom} Sha256(bytes: seq<uint8>): (digest: seq<uint8>)
    ensures |digest| == 32

  // HMAC-SHA-256: a digest that only the holders of `key` can make, for signing messages.
  function {:extern "Plus.HashExterns", "HmacSha256"} {:axiom} HmacSha256(key: seq<uint8>, bytes: seq<uint8>)
    : (digest: seq<uint8>)
    ensures |digest| == 32

  // The SHA-256 digest of a file, read piece by piece.
  method {:extern "Plus.HashExterns", "Sha256OfFile"} Sha256OfFile(path: string)
    returns (r: Result<seq<uint8>, Files.Error>)

  // Whether two secrets are equal, in a time that does not tell where they differ. Compare signatures
  // with this and not with ==.
  function SameSecret(a: seq<uint8>, b: seq<uint8>): (same: bool)
    ensures same == (a == b)
  {
    a == b
  } by method {
    if |a| != |b| { return false; }
    var difference: bv8 := 0;
    for i := 0 to |a|
      invariant difference == 0 <==> a[..i] == b[..i]
    {
      assert a[..i + 1] == a[..i] + [a[i]] && b[..i + 1] == b[..i] + [b[i]];
      difference := AddDifference(difference, a[i], b[i]);
    }
    assert a[..|a|] == a && b[..|a|] == b;
    return difference == 0;
  }

  // Zero while no difference has been seen.
  opaque function AddDifference(difference: bv8, x: uint8, y: uint8): (r: bv8)
    ensures r == 0 <==> difference == 0 && x == y
  {
    XorIsZero(x as bv8, y as bv8);
    OrIsZero(difference, x as bv8 ^ y as bv8);
    SameBits(x, y);
    difference | (x as bv8 ^ y as bv8)
  }

  lemma SameBits(x: uint8, y: uint8)
    ensures x as bv8 == y as bv8 <==> x == y
  {
    if x as bv8 == y as bv8 {
      Back(x);
      Back(y);
    }
  }

  // Alone, since the solver takes long for this now and then when there are two of them.
  lemma Back(x: uint8)
    ensures (x as bv8) as uint8 == x
  {}

  lemma XorIsZero(x: bv8, y: bv8)
    ensures x ^ y == 0 <==> x == y
  {}

  lemma OrIsZero(x: bv8, y: bv8)
    ensures x | y == 0 <==> x == 0 && y == 0
  {}
}
