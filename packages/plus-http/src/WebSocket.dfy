// Plus.Http.WebSocket: connections on which both sides can send messages at any time (RFC 6455). Externs in
// WebSocketExterns.cs. Connect is the side of the client; for the side of the server, see Server.Live.
module Plus.Http.WebSocket {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message

  // Text is UTF-8 on its way.
  datatype Frame = Text(text: string) | Binary(bytes: seq<uint8>)

  datatype Error =
    // The connection was closed: by the other side, by Close, or because the server stops. 1000 is a normal end,
    // 1001 "going away", 1005 an end without a reason, 1006 an end without a word.
    | Closed(code: nat, reason: string)
    // Nothing came in the given time. The connection is as it was.
    | Timeout
    // The address is not ws://, wss://, http:// or https://, or nobody answers there.
    | ConnectionFailed(message: string)
    // The server does not take a WebSocket here. The status of its answer, or 0 when it is not known.
    | Refused(status: nat)

  // An open connection. One thread receives; any thread can send.
  class {:extern "Socket"} Socket {
    // Waits for the next message, at most so many milliseconds; 0 means as long as it takes. A message above the
    // limit of the connection closes it, with code 1009.
    method {:extern "Receive"} Receive(milliseconds: nat := 0) returns (r: Result<Frame, Error>)

    // Returns when the message is on its way. Messages arrive in the order in which they were sent.
    method {:extern "Send"} Send(frame: Frame) returns (r: Result<(), Error>)

    // Says goodbye, and waits a few seconds for the other side to do the same. The code is 1000, or 3000 to 4999
    // for reasons of your own; any other is sent as 1000. The reason has at most 123 bytes.
    method {:extern "Close"} Close(code: nat := 1000, reason: string := "")
  }

  // Sockets that get the same messages: the people in a chat, the pages that show a table. For any thread.
  class {:extern "Room"} Room {
    // The socket gets everything from now on, until it is closed.
    method {:extern "Join"} Join(socket: Socket)
    method {:extern "Leave"} Leave(socket: Socket)

    // Does not wait: every socket has its own queue. A socket that is 1000 messages or 16 MiB behind is closed (code
    // 1013), so that a client that does not read cannot use up the memory.
    method {:extern "Send"} Send(frame: Frame)

    method {:extern "Count"} Count() returns (sockets: int)
  }

  method {:extern "Plus.Http.WebSocketExterns", "NewRoom"} {:axiom} NewRoom() returns (room: Room)
    ensures fresh(room)

  method {:extern "Plus.Http.WebSocketExterns", "Connect"} ConnectRaw(
    url: string, headers: Headers, timeoutMilliseconds: nat, maxMessageBytes: nat) returns (r: Result<Socket, Error>)

  // Opens a connection. Headers are for things like a token. The time is for connecting, 0 means no limit.
  method Connect(url: string, headers: Headers := [], timeoutMilliseconds: nat := 30_000, maxMessageBytes: nat := 1024 * 1024)
    returns (r: Result<Socket, Error>)
  {
    r := ConnectRaw(url, headers, timeoutMilliseconds, maxMessageBytes);
  }
}
