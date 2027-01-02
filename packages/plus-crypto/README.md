<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-crypto</h1>

<p align="center"><b>Passwords, encryption, signatures and signed tokens, without the ways to use them wrongly.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-crypto/tests/ReadmeTests.dfy -->
```dafny
var hash := Passwords.Hash(password);                            // for the database; slow on purpose
var isRight := Passwords.Check(typed, Some(hash));

var kept := Sealed.SealText(key, note, about := "user 17");      // only the key opens it, and only for user 17
var back := Sealed.OpenText(key, kept, about := "user 17");      // Some(note)

var token := Jwt.SignWith(Jwt.Claims(subject := Some("17"), expires := Some(now + Jwt.Hour)), key);
var claims := Jwt.Check(token, now, Jwt.Rules([Jwt.Known(Jwt.Shared(key))]));     // or Failure(Expired(...)), ...
```

| | | Proved |
|---|---|---|
| [Passwords](src/Passwords.md) | what a database keeps in place of a password | the right password is accepted |
| [Sealed](src/Sealed.md) | encrypted bytes that nobody can change or move | the same key opens what was sealed, and gives the same bytes |
| [Signatures](src/Signatures.md) | ES256 and RS256, keys in PEM | |
| [Jwt](src/Jwt.md) | tokens: yours, and those of services that others log in with | a token that is accepted was signed by one of your keys, and keeps all of the rules |
| [Codes](src/Codes.md) | the six digits of an authenticator app | no code is good twice, if you keep the step |
| [Scrypt](src/Scrypt.md) | a key from a password that takes memory as well as time | its length |
| [Crypto](src/Crypto.md) | what these are made of | |

## Why it is like this

- **No mathematics of its own,** but for scrypt, which .NET does not have. The other algorithms are those of .NET, which on Linux takes them from OpenSSL. What is here, and proved, is what mostly goes wrong: the rules around them.
- **What can be used wrongly is not asked for.** There is no nonce to choose, no algorithm that a token could choose, no secret for tokens that is too short.
- **What is not proved is said.** That nobody can find a password or make a signature is no theorem of Dafny. [The two contracts taken on trust](../../docs/proofs-and-trust.md#contracts-taken-on-trust).
- **Not here:** Argon2, Ed25519, encryption for the holder of a public key, and certificates.

SHA-256, HMAC and random numbers are in [plus-sys](../plus-sys/README.md), logins with a cookie in [plus-web](../plus-web/src/Logins.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
