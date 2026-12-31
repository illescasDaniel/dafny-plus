# Plus.Tcp

A connection to a program somewhere else, as bytes, with or without encryption: for protocols that have no module here. Externs in `TcpExterns.cs`. For HTTP there are [Client](../../plus-http/src/Client.md)
and [Server](../../plus-http-server/src/Server.md), for mail [Smtp](../../plus-mail/src/Smtp.md).

```dafny
var c :- Tcp.Connect("example.com", 6380, Tcp.Encrypted(), timeoutMilliseconds := 5_000);
var _ :- c.Write(Utf8.Encode("PING\r\n"));
var line :- c.ReadLine();                    // without the end of the line
c.Close();
```

| | |
|---|---|
| `ReadSome(most)` | what has come, at least one byte; nothing when the other side has said all |
| `Read(count)` | exactly so many bytes |
| `ReadLine(most)` | up to the next line feed. `TooLong` after `most` bytes |
| `Write(bytes)` | when the system has taken them all |
| `Tcp.Encrypt(c, host)` | encryption on a connection that is open, for protocols that say `STARTTLS` |
| `Tcp.Listen()` | waits for others to connect: `Accept`, `Port`, `Stop`. For tests and small tools |

- **`Encrypted()` checks the certificate,** always: that it is for this host, and of an authority that the system knows, or of `Encrypted(Some("ca.pem"))`. There is no way to turn that off. TLS 1.2 or 1.3. It does not ask whether an authority has taken a certificate back since.
- **Bytes that came before `Encrypt` and were not read yet are a failure.** Somebody on the way could have sent them, and they would look like something that the server said after it.
- **After a `Timeout` the connection is closed.** An answer that comes late would be taken for that to the next question.
- The time is for connecting, for each line, and for each wait for more bytes. 0 is no limit.
- One thread at a time for each connection.
