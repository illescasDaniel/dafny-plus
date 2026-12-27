// Plus.Random: random values. Two sources that must not be confused:
//   - the methods Bytes, Below and Uuid ask the operating system: unpredictable, fit for tokens and keys;
//   - a Generator is pure and seeded: the same seed gives the same values. For tests, sampling and
//     shuffling, never for secrets.
module Plus.Random {
  import opened Std.BoundedInts
  import Hex

  // ---------------------------------------------------------------- unpredictable

  // At most this many bytes in one call.
  const MaxBytes: nat := 0x10_0000

  method {:extern "Plus.RandomExterns", "Draw"} Draw(count: nat) returns (bytes: seq<uint8>)
  method {:extern "Plus.RandomExterns", "DrawBelow"} DrawBelow(bound: nat) returns (n: int)

  // `count` random bytes. When the operating system cannot provide them the program ends: there is
  // no weaker source to fall back to. The length is checked when it runs, not assumed.
  method Bytes(count: nat) returns (bytes: seq<uint8>)
    requires count <= MaxBytes
    ensures |bytes| == count
  {
    bytes := Draw(count);
    expect |bytes| == count, "Plus.Random: no random bytes from the operating system";
  }

  // A number from 0 to bound - 1, all equally likely.
  method Below(bound: nat) returns (n: nat)
    requires bound > 0
    ensures n < bound
  {
    var drawn := DrawBelow(bound);
    expect 0 <= drawn < bound, "Plus.Random: no random number from the operating system";
    n := drawn;
  }

  // A random UUID (version 4), such as "2f1e9c1a-5b0d-4c3e-9a77-0d5e8c6b1f42".
  method Uuid() returns (uuid: string)
    ensures |uuid| == 36 && uuid[14] == '4' && uuid[19] in "89ab"
    ensures uuid[8] == uuid[13] == uuid[18] == uuid[23] == '-'
  {
    var bytes := Bytes(16);
    uuid := UuidOfBytes(bytes);
  }

  // The version 4 UUID with these 16 bytes, except the six bits that say "version 4".
  function UuidOfBytes(bytes: seq<uint8>): (uuid: string)
    requires |bytes| == 16
    ensures |uuid| == 36 && uuid[14] == '4' && uuid[19] in "89ab"
    ensures uuid[8] == uuid[13] == uuid[18] == uuid[23] == '-'
  {
    var version, variant: uint8 := 0x40 + bytes[6] % 16, 0x80 + bytes[8] % 64;
    var digits := Hex.OfBytes(bytes[6 := version][8 := variant]);
    VersionDigits(version, variant);
    assert digits[12] == Hex.HighDigit(version) && digits[16] == Hex.HighDigit(variant) by {
      var changed := bytes[6 := version][8 := variant];
      assert digits[2 * 6] == Hex.HighDigit(changed[6]) && digits[2 * 8] == Hex.HighDigit(changed[8]);
    }
    digits[..8] + "-" + digits[8..12] + "-" + digits[12..16] + "-" + digits[16..20] + "-" + digits[20..]
  }

  lemma VersionDigits(version: uint8, variant: uint8)
    requires 0x40 <= version < 0x50 && 0x80 <= variant < 0xC0
    ensures Hex.HighDigit(version) == '4' && Hex.HighDigit(variant) in "89ab"
  {
    reveal Hex.HighDigit;
    var high := variant as nat / 16;
    assert high == 8 || high == 9 || high == 10 || high == 11;
    assert "89ab"[0] == '8' && "89ab"[1] == '9' && "89ab"[2] == 'a' && "89ab"[3] == 'b';
  }

  // ---------------------------------------------------------------- reproducible

  // The state of a SplitMix64 generator; any number is a good seed.
  datatype Generator = Generator(state: bv64)
  {
    // The next 64 random bits, and the generator to use after this one.
    function Next(): (uint64, Generator) {
      var next := state + 0x9E37_79B9_7F4A_7C15;
      var z1 := (next ^ (next >> 30)) * 0xBF58_476D_1CE4_E5B9;
      var z2 := (z1 ^ (z1 >> 27)) * 0x94D0_49BB_1331_11EB;
      (Number(z2 ^ (z2 >> 31)), Generator(next))
    }

    // A number from 0 to bound - 1. For these bounds no value is favoured by more than one part in 2^32.
    function Below(bound: nat): (r: (nat, Generator))
      requires 0 < bound <= 0x1_0000_0000
      ensures r.0 < bound
    {
      var (n, next) := Next();
      (n as nat % bound, next)
    }
  }

  // On its own because the solver is lost when it sees the multiplications of Next at the same time.
  function Number(bits: bv64): uint64 {
    bits as uint64
  }

  function Seeded(seed: uint64): Generator {
    Generator(seed as bv64)
  }

  // A generator whose values cannot be repeated.
  method Unseeded() returns (generator: Generator) {
    var seed := Below(0x1_0000_0000_0000_0000);
    generator := Seeded(seed as uint64);
  }

  // The same elements in a random order (Fisher-Yates).
  method Shuffle<T>(xs: seq<T>, generator: Generator) returns (r: seq<T>, next: Generator)
    requires |xs| <= 0x1_0000_0000
    ensures multiset(r) == multiset(xs)
  {
    next := generator;
    var a := new T[|xs|](i requires 0 <= i < |xs| => xs[i]);
    assert a[..] == xs;
    var left := |xs|;
    while left > 1
      invariant left <= a.Length
      invariant multiset(a[..]) == multiset(xs)
    {
      var (j, after) := next.Below(left);
      next, left := after, left - 1;
      a[left], a[j] := a[j], a[left];
    }
    r := a[..];
  }
}
