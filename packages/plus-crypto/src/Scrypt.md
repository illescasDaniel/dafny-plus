# Plus.Scrypt

A key from a password with scrypt (RFC 7914), which takes memory as well as time. Externs in `ScryptExterns.cs`. Package `plus-crypto`.

```dafny
import Plus.Scrypt

var key := Scrypt.Derive(Utf8.Encode(password), salt, 0x4000, 8, 1, 32);     // Result<seq<uint8>, string>
```

| | |
|---|---|
| `Derive(password, salt, n, r, p, length)` | `length` bytes, the same each time. Fails only when the machine has not the memory |
| `IsPossible(n, r, p, length)` | what `Derive` takes. Ask it for parameters from a file or from somebody else |

- `n` is a power of two from 2 on (below 2^16 when `r` is 1), `128 * r * n` and `128 * r * p` are at most 1 GiB each, `n * r * p` at most
  2^25 (some 30 s), and the key at most 1 MiB.
- OWASP advises `n = 2^17, r = 8, p = 1` for passwords (128 MiB). `2^14, 8, 1` (16 MiB, some 50 ms) is what many programs have, such as
  Python's `hashlib.scrypt` in the examples of its documentation.
- Take 16 new random bytes (`Random.Bytes(16)`) as the salt of each password, and compare keys with `Hash.SameSecret`.
- To keep hashes of passwords, [`Plus.Passwords`](Passwords.md) is the simpler way.
- `.NET` has no scrypt. The PBKDF2 under it is that of .NET, so it works where .NET does: Linux, macOS, Windows.

Proved: a key has `length` bytes. The key itself comes from C#: tested with the vectors of the RFC and of Python.

Tested by `tests/ScryptTests.dfy`.
