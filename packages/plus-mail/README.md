<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-mail</h1>

<p align="center"><b>E-mail with HTML and files, where no text can become a header or a second mail.</b></p>

<p align="center">
  <img alt="Dafny, without C#" src="https://img.shields.io/badge/Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-mail/tests/ReadmeTests.dfy -->
```dafny
var message := Mail.Message(
  from := Mail.Address("shop@example.com", "The shop"),
  to := [Mail.Address(email, name)],
  subject := "Your order, " + name,
  text := "It is on its way.",
  html := Some("<p>It is <b>on its way</b>.</p>"),
  attachments := [Mail.Attachment("bill.pdf", bill, "application/pdf")]);

var sent := Smtp.Send(server, message);
```

`server` is `Smtp.Server("smtp.example.com", login := Some(Smtp.Password("shop", password)))`: encrypted, on port 587.

| | | Proved |
|---|---|---|
| [Mail](src/Mail.md) | a message as a value, and as the lines that go over the network | whatever the texts are, it has exactly these headers and these parts, and ends where it should |
| [Smtp](src/Smtp.md) | sends it: `STARTTLS` or TLS, with a password or a token | nothing in a message is a command |
| [Quoted](src/Quoted.md) | text as lines of plain characters | it is read back as the same text |

A service that answers a request should not wait for a mail server. Send mails in a [job](../plus-db/src/Jobs.md): it is added in the same transaction as the order, and done again when the server has a bad day.

500 messages take 0.2 s over one connection, next to 0.7 s with nodemailer and 1.3 s with `smtplib` of Python; [more numbers](../../docs/benchmarks.md#mail-tokens-and-jobs).

**Not here:** reading mail, and DKIM signatures, which the server makes.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
