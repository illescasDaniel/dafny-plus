# Plus.Hash

SHA-256 and HMAC-SHA-256. Externs in `HashExterns.cs`.

```dafny
import Plus.Hash
import Plus.Hex

Hex.OfBytes(Hash.Sha256(Utf8.Encode("abc")))     // "ba7816bf..."
var r := Hash.Sha256OfFile("disk.iso");          // Result<seq<uint8>, Files.Error>, read piece by piece
var signature := Hash.HmacSha256(key, message);
if Hash.SameSecret(signature, received) { ... }
```

- `Sha256` and `HmacSha256` are functions: usable in pure code, and equal inputs have equal digests.
- Their length, 32 bytes, is a trusted contract (`{:axiom}` on the externs). Nothing else is assumed; in particular
  not that different inputs have different digests.
- `SameSecret` is proved to be `==`, but always looks at every byte of two texts of the
  same length. For different lengths it answers at once: the length is not a secret. Use it for signatures and tokens.
- Not for passwords: those need a slow hash, [Passwords](../../plus-crypto/src/Passwords.md).
- On Linux .NET takes SHA-256 from OpenSSL, which has to be installed (`libssl`). Without it the program ends.
