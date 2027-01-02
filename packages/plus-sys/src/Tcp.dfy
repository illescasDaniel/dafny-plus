// Plus.Tcp: a connection to a program somewhere else, as bytes, with or without encryption. Externs in TcpExterns.cs. For protocols that have no
// module here; for HTTP there are plus-http and plus-http-server.
module Plus.Tcp {
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Error =
    // Nobody answers there, or there is no such name.
    | ConnectionFailed(message: string)
    // The other side cannot show that it is who it should be, or speaks no TLS.
    | NotTrusted(message: string)
    // The connection has ended, in the middle of what was to be read or written.
    | Closed
    // Nothing came, or nothing could be sent, for as long as was given to Connect; or a line did not end in that time. The connection is closed then: what comes later would be taken for something else.
    | Timeout
    // More than the caller wants.
    | TooLong
    | Other(message: string)

  function Describe(error: Error): string {
    match error
    case ConnectionFailed(message) => "no connection: " + message
    case NotTrusted(message) => "the other side is not who it should be: " + message
    case Closed => "the connection has ended"
    case Timeout => "no answer in time"
    case TooLong => "more than expected"
    case Other(message) => message
  }

  datatype Safety =
    // Everybody on the way can read and change it.
    | Plain
    // TLS 1.2 or 1.3. The certificate has to be for the name of the host and of an authority that the system knows, or that is in the PEM file `authority`.
    // Whether an authority has taken it back since is not asked.
    | Encrypted(authority: Option<string> := None)

  // Use it from one thread at a time.
  class {:extern "Connection"} Connection {
    // What has come, at least one byte and at most `most`. Nothing: the other side has said all it wanted to.
    method {:extern "ReadSome"} ReadSome(most: nat) returns (r: Result<seq<uint8>, Error>)

    // Exactly so many bytes.
    method {:extern "Read"} Read(count: nat) returns (r: Result<seq<uint8>, Error>)

    // The bytes up to the next line feed, without it and a carriage return before it; at most `most` of them.
    method {:extern "ReadLine"} ReadLine(most: nat := 65_536) returns (r: Result<seq<uint8>, Error>)

    // Returns when the system has taken them all.
    method {:extern "Write"} Write(bytes: seq<uint8>) returns (r: Result<(), Error>)

    // Begins encryption on a connection that is open, for protocols that say STARTTLS. What came before it and was not read yet is a failure: somebody else could have sent it.
    method {:extern "Encrypt"} EncryptRaw(host: string, hasAuthority: bool, authority: string) returns (r: Result<(), Error>)

    method {:extern "IsEncrypted"} IsEncrypted() returns (r: bool)

    // For good. Nothing happens the second time.
    method {:extern "Close"} Close()
  }

  // `timeoutMilliseconds` is for connecting, and then for each call; 0 means no limit.
  method Connect(host: string, port: nat, safety: Safety := Plain, timeoutMilliseconds: nat := 30_000) returns (r: Result<Connection, Error>) {
    match safety
    case Plain => r := ConnectRaw(host, port, false, false, "", timeoutMilliseconds);
    case Encrypted(authority) => r := ConnectRaw(host, port, true, authority.Some?, authority.GetOr(""), timeoutMilliseconds);
  }

  method Encrypt(connection: Connection, host: string, authority: Option<string> := None) returns (r: Result<(), Error>) {
    r := connection.EncryptRaw(host, authority.Some?, authority.GetOr(""));
  }

  method {:extern "Plus.TcpExterns", "Connect"} ConnectRaw(host: string, port: nat, encrypted: bool, hasAuthority: bool, authority: string, timeoutMilliseconds: nat)
    returns (r: Result<Connection, Error>)

  // Waits for others to connect, one after the other: for tests and small tools. A server for many is plus-http-server.
  class {:extern "Listener"} Listener {
    // The next one that connects.
    method {:extern "Accept"} Accept(timeoutMilliseconds: nat := 30_000) returns (r: Result<Connection, Error>)
    method {:extern "Port"} Port() returns (port: int)
    method {:extern "Stop"} Stop()
  }

  // The IPv4 address of this machine in its local network, such as "192.168.1.20", to tell others where to connect. None: it is in no network.
  // With several networks, it is the one that the system would use to reach the world; a VPN can be that one.
  method {:extern "Plus.TcpExterns", "LanAddress"} LanAddress() returns (address: Option<string>)

  // Only from this machine, unless `address` is another one, such as "0.0.0.0". Port 0 is any that is free.
  method {:extern "Plus.TcpExterns", "Listen"} Listen(port: nat := 0, address: string := "127.0.0.1") returns (r: Result<Listener, Error>)
}
