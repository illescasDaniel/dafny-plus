# Plus.Http.Events

Server-sent events (`text/event-stream`): a server tells a page or a program what happens, while it happens. Pure.

```dafny
import Plus.Http.Events

// server, in a StreamHandler
var _ := stream.Start(Response(200, [("Content-Type", Events.ContentType), ("Cache-Control", "no-store")], []));
var _ := stream.Write(Events.ToBytes(Events.Event("{\"id\":7}", "added", "42")));     // data, name, id

// client
var reader := Events.NewReader;
...
var (next, events) := reader.Feed(piece);     // piece: from Client.Incoming.Read
reader := next;
```

- In a browser: `new EventSource("/changes").addEventListener("added", e => ...)`. It connects again by itself and sends the last
  `id` in the header `Last-Event-ID`. `RetryAfter(milliseconds)` says how long it waits before that.
- Data can have several lines. Line breaks in a name or an id become `?`, so they cannot start a line of their own.
- Send `Alive` about every half a minute when there is nothing to say: servers and proxies in between close quiet connections.
- `Reader.Feed` takes bytes cut anywhere, also inside a character. It understands `\n` and `\r\n`, not `\r` alone; bytes that are
  no UTF-8 become U+FFFD.
- To go on after a lost connection, send `reader.id` in the header `Last-Event-ID`: it is the id of the last event that came completely.
- An event of more than 16 MiB, or a line without an end, sets `reader.tooLong`: then nothing more is read or kept, and the program
  should close the connection. `NewReader.(most := 100_000)` has another limit.
- One direction only. For both, see [`Plus.Http.WebSocket`](WebSocket.md); events are simpler where they are enough.

Proved: that the loops do what their definitions say. That a written event is read back is tested.

Tested by `tests/FormsTests.dfy` (byte by byte) and `plus-http-server/tests/LiveTests.dfy`.
