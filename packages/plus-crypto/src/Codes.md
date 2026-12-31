# Plus.Codes

The six digits that change every 30 seconds in an authenticator app, as a second step after the password (TOTP, RFC 6238).

```dafny
var secret := Random.Bytes(20);                                          // one for each user; keep it sealed, with Plus.Sealed
var address := Codes.Address(secret, "Shop", "ana@example.com");         // the text for the QR code that the app reads

match Codes.StepOf(typed, secret, now, user.lastStep)
case Some(step) => ...                                                   // right: keep `step` as lastStep
case None => ...
```

- The code of now is good, that of the 30 seconds before, and that of those after, since clocks differ.
- **Keep the step.** `StepOf` accepts only a later one, so a code that somebody read over a shoulder is not good twice. Do it in the transaction that has read `lastStep`, as a plan is, and before you let anybody in: then two cannot use one code at the same moment.
- **Allow only a few tries,** five in some minutes for each user: there are only a million codes.
- `Base32(secret)` is for people who type it. There is no picture of a QR code here.

## Proved

| | Statement |
|---|---|
| `StepOf` | what it accepts is the code of the step that it names, and that step is later than the last one |

Tested with the examples of RFC 6238.
