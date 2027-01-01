# Plus.Mail

An e-mail as a value, and as the lines that servers send around (RFC 5322, MIME). Pure Dafny; [Smtp](Smtp.md) sends it.

```dafny
Mail.Message(from := Mail.Address("shop@example.com", "The shop"), to := [Mail.Address("ana@example.com", "Ana")],
  subject := "Your order", text := "It is on its way.", html := Some("<p>It is <b>on its way</b>.</p>"),
  attachments := [Mail.Attachment("bill.pdf", bytes, "application/pdf")])
```

Also `cc`, `bcc`, `replyTo`, and `headers`, such as `("List-Unsubscribe", "<https://example.com/bye>")`, whose values are plain ASCII.

- **Give `text` also when there is `html`:** for small screens, for people who listen, and for filters, which like no messages without it.
- `Mail.ProblemOf(message)` is `None` when it can be sent, or says what is wrong. `Send` asks it too.
- Names, subjects, texts and names of files can have any character; of a name of a person, at most 200 are sent. Only control characters, ends of lines and marks that change the direction of a text become spaces, but for those in the texts. Addresses are plain ASCII, without the odd forms that the standard allows (`"a b"@example.com`); for `ana@müller.example` write `xn--mller-kva.example`.
- The name of a file is only that, without a folder, with at most 255 letters.
- Everybody gets the message once, also who is in `to` and `cc`. Nobody can see who is in `bcc`.

## Proved

Whatever is in the subject, the names, the texts and the files:

| | Statement |
|---|---|
| `Lines` | each line is at most 998 plain characters, and none begins with a `.`, which would end the message. So no other message can be hidden behind it either |
| `OnlyTheseHeaders` | the headers that a program sees are `From`, `To`, `Subject` and so on, and yours, in this order, and no other |
| `OnlyTheseParts` | the parts that a program sees are the texts and the files, each as it was made |
| `Quoted.ReadsTheText` | the text, read as the standard says, is the text that was given; only its ends of lines become CR and LF |

Tested with the reader of Python: hostile subjects, names and files, and every kind of character.
