# Plus.Passwords

What a database keeps in place of a password: a slow hash, with a salt of its own for each.

```dafny
var hash := Passwords.Hash("correct horse battery staple");      // "$pbkdf2-sha512$i=210000$...$...", keep this

if Passwords.Check(typed, user.hash) {                           // user.hash is an Option<string>
  if Passwords.IsOld(user.hash.value) { ... }                    // make a new one: only now the password is there
}
```

- **PBKDF2 with SHA-512 and 210,000 rounds,** as OWASP advises for it; about 0.1 s for each password. It is what .NET has without another library. Argon2 and scrypt are better against graphics cards; [`Plus.Scrypt`](Scrypt.md) gives the key, and `Passwords` does not use it.
- **Ask also when there is no such user,** with `None`. It takes as long, so the time does not tell who has an account. The same goes for a text that is no hash.
- **In a plan,** where methods cannot be called: `RandomBytes(16).Then((salt: seq<uint8>) => ... Passwords.HashWith(password, salt) ...)`. Since a plan is one transaction, it is better to make the hash before it.
- 0.1 s is also what a stranger can make your service work for each request. Limit the tries, with [RateLimit](../../plus-http-server/src/RateLimit.md).

## Proved

| | Statement |
|---|---|
| `Hash` | `Check` accepts the password that the hash was made from |
| `NobodyIsRight` | without a user no password is right |

That another password is refused cannot be proved: it is as unlikely as guessing 256 bits, and rests on SHA-512.
