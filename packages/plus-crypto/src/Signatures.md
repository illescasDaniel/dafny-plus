# Plus.Signatures

Who has the private key can sign, and everybody with the public one can tell.

```dafny
var mine :- Signatures.PrivateKeyOf(pem);               // or Signatures.NewKey(); its text is mine.pem
var signature := Signatures.Sign(mine, bytes);

var theirs :- Signatures.PublicKeyOf(theirPem);
Signatures.IsSigned(theirs, bytes, signature)
```

- `Es256` is ECDSA on the curve P-256: short and fast, and what `NewKey` makes. `Rs256` is RSA with 2048 bits or more, for services that want it. The key says which of the two it is.
- Keys are PEM as OpenSSL writes them, `BEGIN PRIVATE KEY`, `BEGIN EC PRIVATE KEY`, `BEGIN RSA PRIVATE KEY`, `BEGIN PUBLIC KEY`, without a password. Shorter RSA keys and other curves are refused.
- For a secret that both sides have, use `Hash.HmacSha256` and `Hash.SameSecret` of [Hash](../../plus-sys/src/Hash.md).

`Sign` ensures that `IsSigned` accepts the signature. That is looked at each time, and not taken on trust: the program halts if the two halves of a key do not belong together.
