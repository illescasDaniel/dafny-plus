// Plus.Scrypt: a key from a password with scrypt (RFC 7914), which takes memory as well as time, so that trying many
// passwords on special hardware is dear. .NET has no scrypt: ScryptExterns.cs has it, over the PBKDF2 of .NET.
//
//   var key := Scrypt.Derive(Utf8.Encode(password), salt, 0x4000, 8, 1, 32);     // 16 MiB, some 50 ms
//
// To keep hashes of passwords, Plus.Passwords is the simpler way. This is for files and databases that already have
// scrypt, and for keys to encrypt with.
module Plus.Scrypt {
  import opened Std.BoundedInts
  import opened Std.Wrappers

  // 1 GiB: what the table of one block (128 * r * n bytes), and what all the blocks (128 * r * p bytes), may take.
  const MostMemory := 0x4000_0000

  // n * r * p, which the time grows with: 2^25 is some 30 seconds.
  const MostWork := 0x200_0000

  // The longest key, 1 MiB.
  const MostLength := 0x10_0000

  predicate IsPowerOfTwo(n: nat) {
    // With `if`s, and not `&&` and `||`, this is a loop in compiled code.
    if n <= 1 then n == 1 else if n % 2 != 0 then false else IsPowerOfTwo(n / 2)
  }

  // The parameters that Derive takes: n, the cost, is a power of two from 2 on (and below 2^16 when r is 1, as the RFC
  // says); r, the size of a block; p, how many of them. Together within the memory and the time above. Check them
  // when they come from a file or from somebody else.
  predicate IsPossible(n: nat, r: nat, p: nat, length: nat) {
    2 <= n && IsPowerOfTwo(n) && 1 <= r && 1 <= p && (r == 1 ==> n < 0x1_0000)
    && 128 * r * n <= MostMemory && 128 * r * p <= MostMemory && n * r * p <= MostWork
    && 1 <= length <= MostLength
  }

  // A key of `length` bytes: the same for the same password, salt and parameters. It fails when the machine has not
  // the memory; then there is no key, so do not go on with another.
  method Derive(password: seq<uint8>, salt: seq<uint8>, n: nat, r: nat, p: nat, length: nat) returns (key: Result<seq<uint8>, string>)
    requires IsPossible(n, r, p, length)
    ensures key.Success? ==> |key.value| == length
  {
    var problem, bytes := DeriveRaw(password, salt, n, r, p, length);
    if |bytes| != length { return Failure(if problem == "" then "scrypt gave no key" else problem); }
    return Success(bytes);
  }

  // Nothing is promised: Derive looks at what came.
  method {:extern "Plus.ScryptExterns", "Derive"} DeriveRaw(password: seq<uint8>, salt: seq<uint8>, n: nat, r: nat, p: nat, length: nat)
    returns (problem: string, key: seq<uint8>)
}
