# Plus.Quoted

Text as lines of plain characters: quoted-printable (RFC 2045, 6.7), as mails have it. Pure Dafny. [Mail](Mail.md) uses it for texts.

```dafny
Quoted.Lines("Grüße\n.")          // ["Gr=C3=BC=C3=9Fe", "=2E"]
```

No line is longer than 76 characters, begins with a `.`, or ends with a space. `ReadsTheText` is the proof that a reader that follows the standard gets the UTF-8 of the text, with CR and LF at the end of each line.
