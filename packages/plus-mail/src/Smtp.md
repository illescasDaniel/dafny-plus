# Plus.Smtp

Sends the messages of [Mail](Mail.md) through a mail server (RFC 5321). Dafny on top of [Tcp](../../plus-sys/src/Tcp.md), without C#.

```dafny
var server := Smtp.Server("smtp.example.com", login := Some(Smtp.Password("shop", settings.password)));

var sent := Smtp.Send(server, message);
if sent.Failure? { log.Warning("no mail", [Log.Text("why", Smtp.Describe(sent.error))]); }
```

| | |
|---|---|
| `safety := StartTls` | begins without encryption and asks for it, on port 587. A server that offers none gets nothing |
| `safety := Tls, port := 465` | encrypted from the first byte |
| `safety := Plain, port := 1025` | never encrypted: for a program that catches mail while you develop. It gets no password |
| `login := Some(Password(user, password))` | `PLAIN` or `LOGIN`, whichever the server takes |
| `login := Some(Token(user, token))` | an access token of OAuth (`XOAUTH2`) |
| `authority := Some("ca.pem")` | when the certificate of the server is one of your own |

- `SendAll(server, messages)` sends many over one connection, 200 in about a second with a server on the same machine, with a result for each.
- When the server says no to one of those who get a message, nobody gets it, and the failure says what it answered.
- `CanTryAgain(error)` says whether it can go better some minutes later. Sending takes seconds, and servers have bad days, so in a service do it in a [job](../../plus-db/src/Jobs.md), which tries again by itself.
- An answer of the server may take five minutes at most, and each of its lines `timeoutMilliseconds`.
- When the connection ends just after the message was sent, it can have arrived although this says that it did not. So a mail that is tried again can come twice, as with every mail program.

## Proved

No address, name or text can become a command: each thing that is said to the server is one line of plain characters. That a password only goes over an encrypted connection is not proved, but looked at right before it is said.

Not here: reading mail (IMAP), and signing it (DKIM), which the server does.
