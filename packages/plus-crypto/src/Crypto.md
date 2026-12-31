# Plus.Crypto

What .NET and OpenSSL do, as functions. Externs in `CryptoExterns.cs`. Mostly you want what is built on it: [Passwords](Passwords.md), [Sealed](Sealed.md),
[Signatures](Signatures.md), [Jwt](Jwt.md), [Codes](Codes.md).

| | |
|---|---|
| `Pbkdf2(digest, password, salt, rounds, length)` | a key from a password (RFC 8018), with `Sha256` or `Sha512` |
| `GcmSeal(key, nonce, text, context)`, `GcmOpen` | AES-256-GCM. **Never the same nonce twice with one key** |
| `PublicHalf(pem)`, `PrivateHalf(pem)`, `KindOf` | keys, for P-256 and RSA with 2048 bits or more |
| `Sign`, `IsSigned` | ECDSA and RSA (PKCS #1 v1.5) with SHA-256 |
| `HmacSha1` | only for one-time codes |

Nothing here ends in an exception. A program ends when the system has none of these at all; it never goes on with a weaker one. On Linux they come from OpenSSL (`libssl`), which has to be installed.

Two contracts are taken on trust (`{:axiom}`): `Pbkdf2` gives a key of the length that was asked for, and `GcmOpen` gives back what `GcmSeal` sealed.
