// Plus.Crypto: what .NET and OpenSSL do, as functions. Mostly you want the modules built on it: Plus.Passwords, Plus.Sealed, Plus.Signatures, Plus.Jwt.
// None of them fails with an exception, and the program ends when the system has not got one of these at all: it never goes on with a weaker one.
module Plus.Crypto {
  import opened Std.BoundedInts
  import opened Std.Wrappers

  type Bytes = seq<uint8>

  // AES with a key of 256 bits
  const KeySize := 32
  const NonceSize := 12
  const TagSize := 16

  datatype Digest = Sha256 | Sha512

  // PBKDF2 of RFC 8018: a key of `length` bytes from a password. `rounds` makes it slow, for you and for whoever tries passwords.
  function Pbkdf2(digest: Digest, password: Bytes, salt: Bytes, rounds: nat, length: nat): (key: Bytes)
    requires 0 < rounds < 0x8000_0000 && 0 < length <= 1024
    ensures |key| == length
  { Derived(digest.Sha512?, password, salt, rounds, length) }

  function {:extern "Plus.CryptoExterns", "Derived"} {:axiom} Derived(isLong: bool, password: Bytes, salt: Bytes, rounds: nat, length: nat): (key: Bytes)
    requires 0 < rounds < 0x8000_0000 && 0 < length <= 1024
    ensures |key| == length

  // AES-256-GCM. The text, encrypted, and behind it 16 bytes that prove that nobody changed it or `context`, which is not encrypted and not in the result.
  // Never use the same nonce twice with one key: that gives both texts away. Plus.Sealed takes care of it.
  function {:extern "Plus.CryptoExterns", "GcmSeal"} {:axiom} GcmSeal(key: Bytes, nonce: Bytes, text: Bytes, context: Bytes): (sealed: Bytes)
    requires |key| == KeySize && |nonce| == NonceSize
    ensures |sealed| == |text| + TagSize
    ensures GcmOpen(key, nonce, sealed, context) == Some(text)

  // None when anything is not as it was: the key, the nonce, the bytes, the context.
  function GcmOpen(key: Bytes, nonce: Bytes, sealed: Bytes, context: Bytes): Option<Bytes>
    requires |key| == KeySize && |nonce| == NonceSize
  {
    var found := GcmOpened(key, nonce, sealed, context);
    if found != [] && found[0] == 1 then Some(found[1..]) else None
  }

  // 1 and the text; nothing when it is not right.
  function {:extern "Plus.CryptoExterns", "GcmOpened"} GcmOpened(key: Bytes, nonce: Bytes, sealed: Bytes, context: Bytes): Bytes

  // ---------------------------------------------------------------- keys in two halves

  // What a key is good for.
  const NoKey := 0
  const EcKey := 1     // on the curve P-256
  const RsaKey := 2    // 2048 bits at least

  // The public half of a key in PEM, also of a private one, as SubjectPublicKeyInfo; and the private one as PKCS #8. Nothing when it is not one, or not of these kinds.
  function {:extern "Plus.CryptoExterns", "PublicHalf"} PublicHalf(pem: string): Bytes
  function {:extern "Plus.CryptoExterns", "PrivateHalf"} PrivateHalf(pem: string): Bytes
  function {:extern "Plus.CryptoExterns", "KindOf"} KindOf(key: Bytes, isPrivate: bool): int

  // From the numbers of a JSON Web Key.
  function {:extern "Plus.CryptoExterns", "RsaPublic"} RsaPublic(modulus: Bytes, exponent: Bytes): Bytes
  function {:extern "Plus.CryptoExterns", "EcPublic"} EcPublic(x: Bytes, y: Bytes): Bytes

  // A new private key, in PEM.
  method {:extern "Plus.CryptoExterns", "Generate"} Generate(isRsa: bool) returns (pem: string)

  // With SHA-256: ECDSA as the two numbers, 64 bytes, or RSA as in PKCS #1 v1.5. Nothing when the key is not good for it. ECDSA is another one each time.
  method {:extern "Plus.CryptoExterns", "Sign"} Sign(key: Bytes, isRsa: bool, message: Bytes) returns (signature: Bytes)
  function {:extern "Plus.CryptoExterns", "IsSigned"} IsSigned(key: Bytes, isRsa: bool, message: Bytes, signature: Bytes): bool

  // Only for one-time codes, where it is as good as any other.
  function {:extern "Plus.CryptoExterns", "HmacSha1"} HmacSha1(key: Bytes, message: Bytes): Bytes
}
