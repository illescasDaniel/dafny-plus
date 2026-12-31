// Plus.Signatures: who has the private key can sign, and everybody with the public one can tell.
//
//   var mine := Signatures.NewKey();                     // a PrivateKey; mine.pem is its text, to be kept secret
//   var signature := Signatures.Sign(mine, bytes);
//   Signatures.IsSigned(mine.publicKey, bytes, signature)
module Plus.Signatures {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Crypto

  // ES256: ECDSA on the curve P-256, short and fast. RS256: RSA with 2048 bits or more, which older services want. Both with SHA-256.
  datatype Kind = Es256 | Rs256

  // Make them with PublicKeyOf and PrivateKeyOf, which refuse everything else. Do not print a PrivateKey, or write it to a log.
  datatype PublicKey = PublicKey(kind: Kind, der: seq<uint8>)
  datatype PrivateKey = PrivateKey(kind: Kind, der: seq<uint8>, pem: string, publicKey: PublicKey)

  const NotAKey := "this is no key in PEM for ES256 (P-256) or RS256 (RSA, 2048 bits or more)"

  // "-----BEGIN PUBLIC KEY-----...". A private key is taken too: its public half.
  function PublicKeyOf(pem: string): Result<PublicKey, string> { OfDer(Crypto.PublicHalf(pem)) }

  function OfDer(der: seq<uint8>): Result<PublicKey, string> {
    var kind := Crypto.KindOf(der, false);
    if kind == Crypto.EcKey then Success(PublicKey(Es256, der)) else if kind == Crypto.RsaKey then Success(PublicKey(Rs256, der)) else Failure(NotAKey)
  }

  // "-----BEGIN PRIVATE KEY-----...", or as OpenSSL writes them: BEGIN EC PRIVATE KEY, BEGIN RSA PRIVATE KEY. Not with a password.
  function PrivateKeyOf(pem: string): Result<PrivateKey, string> {
    var publicKey :- PublicKeyOf(pem);
    var der := Crypto.PrivateHalf(pem);
    if der == [] then Failure("this is only the public half of a key") else Success(PrivateKey(publicKey.kind, der, pem, publicKey))
  }

  method NewKey(kind: Kind := Es256) returns (key: PrivateKey)
    ensures key.kind == kind == key.publicKey.kind
  {
    var pem := Crypto.Generate(kind.Rs256?);
    var made := PrivateKeyOf(pem);
    expect made.Success? && made.value.kind == kind == made.value.publicKey.kind, "Plus.Signatures: no keys from the operating system";
    key := made.value;
  }

  // 64 bytes for ES256, and as many as the key has for RS256. That IsSigned accepts it is checked here, and not assumed.
  method Sign(key: PrivateKey, bytes: seq<uint8>) returns (signature: seq<uint8>)
    ensures IsSigned(key.publicKey, bytes, signature)
  {
    signature := Crypto.Sign(key.der, key.kind.Rs256?, bytes);
    expect IsSigned(key.publicKey, bytes, signature), "Plus.Signatures: the halves of the key do not belong together";
  }

  predicate IsSigned(key: PublicKey, bytes: seq<uint8>, signature: seq<uint8>) { Crypto.IsSigned(key.der, key.kind.Rs256?, bytes, signature) }
}
