// Plus.Sealed: bytes that only the holder of a key can read or change: AES-256-GCM, without the ways to use it wrongly.
//
//   var key := Sealed.NewKey();                      // 32 bytes, to be kept secret; Sealed.KeyOf(text) reads one from a setting
//   var sealed_ := Sealed.Seal(key, bytes, about);
//   Sealed.Open(key, sealed_, about)                 // Some(bytes)
module Plus.Sealed {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Base64
  import Crypto
  import Hash
  import Random
  import Utf8

  type Key = k: seq<uint8> | |k| == Crypto.KeySize witness seq(32, _ => 0)

  // From the random numbers of the system.
  method NewKey() returns (key: Key) { key := Random.Bytes(Crypto.KeySize); }

  // A key as text, for a setting: 43 characters.
  function TextOf(key: Key): string { Base64.ForUrl(key) }

  function KeyOf(text: string): Result<Key, string> {
    match Base64.FromUrl(text)
    case Success(bytes) => if |bytes| == Crypto.KeySize then Result<Key, string>.Success(bytes) else Result<Key, string>.Failure("a key has 32 bytes: 43 characters of base64")
    case Failure(_) => Result<Key, string>.Failure("a key has 43 characters of base64, with - and _")
  }

  // The bytes, encrypted: 45 bytes more. `about` is what they belong to, such as "user 17": it is not in the result, and Open wants the same again, so
  // nobody can put what is sealed for one user into the row of another.
  method Seal(key: Key, bytes: seq<uint8>, about: string := "") returns (sealed_: seq<uint8>)
    ensures |sealed_| == |bytes| + Extra
    ensures Open(key, sealed_, about) == Some(bytes)
  {
    var chance := Random.Bytes(ChanceSize);
    sealed_ := SealWith(key, bytes, about, chance);
    OpensAgain(key, bytes, about, chance);
  }

  method SealText(key: Key, text: string, about: string := "") returns (sealed_: seq<uint8>)
    ensures OpenText(key, sealed_, about) == Some(text)
  {
    sealed_ := Seal(key, Utf8.Encode(text), about);
    Utf8.DecodeEncode(text);
  }

  // What was sealed. None when anything is different: a bit of it, the key, what it is about.
  function Open(key: Key, sealed_: seq<uint8>, about: string := ""): Option<seq<uint8>> {
    if |sealed_| < Extra || sealed_[0] != Version then None
    else
      var salt, nonce, rest := sealed_[1..1 + SaltSize], sealed_[1 + SaltSize..1 + ChanceSize], sealed_[1 + ChanceSize..];
      Crypto.GcmOpen(KeyFor(key, salt), nonce, rest, Utf8.Encode(about))
  }

  function OpenText(key: Key, sealed_: seq<uint8>, about: string := ""): Option<string> {
    var bytes :- Open(key, sealed_, about);
    Utf8.Decode(bytes).ToOption()
  }

  // ---------------------------------------------------------------- how

  // The version, 16 bytes of salt, 12 of nonce, and what GCM makes. Each message has a key of its own, HMAC-SHA-256 of the key and the salt. So the 12 bytes of
  // GCM are not all that keeps two messages apart: with these alone, a key would be good for some 4 billion messages.
  const Version: uint8 := 1
  const SaltSize := 16
  const ChanceSize := SaltSize + Crypto.NonceSize
  const Extra := 1 + ChanceSize + Crypto.TagSize

  function KeyFor(key: Key, salt: seq<uint8>): Key { Hash.HmacSha256(key, Utf8.Encode("Plus.Sealed 1") + salt) }

  function SealWith(key: Key, bytes: seq<uint8>, about: string, chance: seq<uint8>): (r: seq<uint8>)
    requires |chance| == ChanceSize
    ensures |r| == |bytes| + Extra
  { [Version] + chance + Crypto.GcmSeal(KeyFor(key, chance[..SaltSize]), chance[SaltSize..], bytes, Utf8.Encode(about)) }

  lemma OpensAgain(key: Key, bytes: seq<uint8>, about: string, chance: seq<uint8>)
    requires |chance| == ChanceSize
    ensures Open(key, SealWith(key, bytes, about, chance), about) == Some(bytes)
  {
    var made := Crypto.GcmSeal(KeyFor(key, chance[..SaltSize]), chance[SaltSize..], bytes, Utf8.Encode(about));
    var r := [Version] + chance + made;
    assert r[1..1 + SaltSize] == chance[..SaltSize];
    assert r[1 + SaltSize..1 + ChanceSize] == chance[SaltSize..];
    assert r[1 + ChanceSize..] == made;
  }
}
