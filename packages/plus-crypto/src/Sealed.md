# Plus.Sealed

Bytes that only the holder of a key can read or change: AES-256-GCM, without the ways to use it wrongly.

```dafny
var key :- Sealed.KeyOf(settings.key);                              // 43 characters; Sealed.TextOf(Sealed.NewKey()) makes one

var kept := Sealed.SealText(key, token, about := "user 17");
Sealed.OpenText(key, kept, about := "user 17")                      // Some(token)
Sealed.OpenText(key, kept, about := "user 18")                      // None
```

- **`about` is what the bytes belong to.** It is not in the result, and opening wants the same again. So nobody who can write to the table can put what was sealed for one user into the row of another.
- **No nonce to think of.** Each message gets 28 random bytes: 16 make a key of its own (HMAC-SHA-256 of yours), 12 are the nonce of GCM. So one key is good for as many messages as you like.
- `None` when anything is different, and nothing about what. 45 bytes are added.
- What was sealed long ago can be put back in the place of what is there now: that it is the newest, only you can know.

## Proved

| | Statement |
|---|---|
| `Seal`, `SealText` | the same key and the same `about` open it, and give what was sealed |

It rests on one contract that is taken on trust: AES-GCM of .NET opens what it sealed.
That nobody else can open or change it is the promise of AES-GCM and HMAC, and nothing that Dafny could prove.
