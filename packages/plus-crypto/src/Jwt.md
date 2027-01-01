# Plus.Jwt

Signed tokens (JSON Web Tokens, RFC 7519): who somebody is, signed by whoever checked it.

```dafny
var secret :- Sealed.KeyOf(settings.secret);
var token := Jwt.SignWith(Jwt.Claims(subject := Some("17"), expires := Some(now + Jwt.Hour)), secret);

var rules := Jwt.Rules([Jwt.Known(Jwt.Shared(secret))]);
Jwt.Check(token, now, rules)                             // Success(claims), or Failure(Expired(at)), Failure(WrongSignature), ...
```

Tokens of a service that others log in with (OpenID Connect) are signed with its private key. It publishes the public ones:

```dafny
var keys :- Jwt.KeysOf(text);                            // what is at the address "jwks_uri" of the service
var rules := Jwt.RulesFor(keys, issuer := "https://accounts.example.com", audience := "my-app");
```

| Rule | |
|---|---|
| `keys` | a token is right when one of them made the signature. With `Known(key, id)` those that name another key are not tried |
| `audience` | the token has to be for it. Without one, tokens that are for somebody are refused: they were made for somebody else |
| `issuer` | who has to have made it. Say it whenever the keys are those of others, as `RulesFor` does: some services sign for many customers with the same keys |
| `mustExpire := true` | a token without an end is refused |
| `leeway := Jwt.Minute` | how far clocks may be apart |

- **The key says how the token is signed, never the token.** So the two well-known attacks do nothing: `"alg": "none"`, and a public key that is used as if it were a secret.
- `HS256` for `Shared`, `ES256` and `RS256` for `Theirs`. A `Secret` has at least 32 bytes: the words of a person are tried in minutes.
- `Refusal` says why, for the log. Tell the client only that it has to log in again.
- After `UnknownKey(id)` fetch the keys again, but not more often than every few minutes: strangers can send any `id`.
- `claims.others` is all that has no place of its own. Read it with a schema: `Schema.Read(RolesSchema(), Object(claims.others))`.
- A token has at most 64 kB. A longer one can be made, but is `Malformed` for `Check`, and most servers take no header of that size.
- A token cannot be taken back before it ends. For people who log in with a browser, [Logins](../../plus-web/src/Logins.md) is simpler, and can.

## Proved

| | Statement |
|---|---|
| `Check` | when it says `Success(claims)`, one of the keys made the signature over exactly this token, the claims are those that are in it, and all of the rules hold |

Tested with the examples of RFC 7515, and with PyJWT: each reads the tokens of the other, for the three algorithms.
