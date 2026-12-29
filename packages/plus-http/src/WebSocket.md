# Plus.Http.WebSocket

Connections on which both sides send messages at any time (RFC 6455). Externs in `WebSocketExterns.cs`, over
`System.Net.WebSockets`.

```dafny
import Plus.Http.WebSocket

var socket :- WebSocket.Connect("wss://example.com/chat", [("Authorization", "Bearer ...")]);
var _ :- socket.Send(WebSocket.Text("hello"));
var answer :- socket.Receive(5000);           // Text(string) or Binary(seq<uint8>); Failure(Timeout) after 5 s
socket.Close();
```

The server's side is `Server.Sockets(path, handler)`: see [`Plus.Http.Server`](../../plus-http-server/src/Server.md).

- `Receive(milliseconds)` waits as long as it takes when nothing is said. After a `Timeout`, nothing is lost: the next `Receive` gets the
  message. One thread receives; any thread can send.
- `Error = Closed(code, reason) | Timeout | ConnectionFailed(message) | Refused(status)`. After `Closed`, everything fails with it.
  Code 1000 is also for a goodbye without a code; 1006 for an end without a goodbye, or after bytes that are no message.
- `Connect` follows no redirect: that is `Refused(302)`, so the headers go to the server that you name and to no other.
- A message that the other side does not take within 30 s ends the connection.
- Messages above `maxMessageBytes` (1 MiB for `Connect`, `Config.maxBodyBytes` on a server) close the connection with code 1009.
- `NewRooms()` makes `Rooms`, for messages that go to many: `Join(socket, "garden")`, `Send(frame, "garden")`, `Leave(socket, "garden")`. Without
  a name it is one room for all. `Send` does not wait for anybody. A
  member that is 1000 messages or 16 MiB behind is cut off, so a client that does not read cannot use up the memory. All
  members get the messages of a room in the same order.
- Every 30 s something is sent on a quiet connection, so that proxies keep it open. A client that vanished without a word is noticed when
  the system gives up sending, which can take several minutes.
- Messages are not compressed.

No trusted contracts beyond the declared types and that `NewRooms` returns a new object.

Tested by `plus-http-server/tests/LiveTests.dfy`: both kinds of messages, timeouts, rooms, closing from either side, refusals,
messages that are too long, and the end of the server.
