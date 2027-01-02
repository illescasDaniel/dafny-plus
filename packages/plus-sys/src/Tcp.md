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
| `Tcp.LanAddress()` | `Option<string>`: the IPv4 address of this machine in its local network, see below |
| `Tcp.Listen()` | waits for others to connect: `Accept`, `Port`, `Stop`. For tests and small tools |

- **`Encrypted()` checks the certificate,** always: that it is for this host, and of an authority that the system knows, or of `Encrypted(Some("ca.pem"))`. There is no way to turn that off. TLS 1.2 or 1.3. It does not ask whether an authority has taken a certificate back since.
- **Bytes that came before `Encrypt` and were not read yet are a failure.** Somebody on the way could have sent them, and they would look like something that the server said after it.
- **After a `Timeout` the connection is closed.** An answer that comes late would be taken for that to the next question.
- **`LanAddress`** is for a server that tells others where to find it: `Tcp.Listen(8000, "0.0.0.0")` and then `"http://" + address + ":8000"`. It is the address from which
  the system would reach the world, without sending anything; without a way out, the first of a network card that is on. `None`: there is no network, or only 127.0.0.1 and addresses
  that a card gave to itself (169.254). It says nothing about whether others can reach it: a firewall, a guest network or a VPN can be in the way. IPv4 only.
- The time is for connecting, for each line, and for each wait for more bytes. 0 is no limit.
- One thread at a time for each connection.
