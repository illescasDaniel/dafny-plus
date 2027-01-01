// Streams and WebSockets, with a real client against a real server in one process.
module PlusLiveTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Http.Events
  import Plus.Http.Middleware
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Http.WebSocket
  import Plus.Clock
  import Plus.Compress
  import Plus.Format
  import Plus.Shared
  import Plus.Tcp
  import Plus.Utf8

  const Port := 18475
  const Base := "http://127.0.0.1:18475"
  const Patient := Client.Options(20_000, true)

  function Content(): seq<uint8> { seq(100_000, i requires 0 <= i < 100_000 => (i * i % 151 + i / 1000) as uint8) }

  // Content(), compressed, and only the first half of that.
  method Half(format: Compress.Format) returns (half: seq<uint8>) {
    var all := Compress.Compress(Content(), format);
    half := all[..|all| / 2];
  }

  const Codings := ["gzip", "deflate", "br"]
  const Formats := [Compress.Gzip, Compress.Zlib, Compress.Brotli]

  class Plain extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match request.path
      case "/home" => return EmptyResponse(302).WithHeader("Location", "/who");
      case "/away" => return EmptyResponse(307).WithHeader("Location", "http://localhost:18475/who");
      case "/moved" => return EmptyResponse(301).WithHeader("Location", "/what");
      case "/port" => return EmptyResponse(302).WithHeader("Location", "http://127.0.0.1:18473/who");
      case "/enter" => return EmptyResponse(302).WithHeader("Location", "/who").WithHeader("Set-Cookie", "session=ana");
      case "/what" => return TextResponse(200, MethodName(request.verb) + " " + request.Header("Content-Type").GetOr("-") + " " + Format.Nat(|request.body|));
      case "/loop" => return EmptyResponse(302).WithHeader("Location", "/loop");
      case "/who" =>
        return TextResponse(200, MethodName(request.verb) + " " + request.Header("Cookie").GetOr("-") + " " + request.Header("X-Api-Key").GetOr("-")
                                 + " " + request.Header("Authorization").GetOr("-") + " " + request.Header("Accept").GetOr("-"));
      case "/zipped" =>
        var small := Compress.Compress(seq(100_000, _ => 97), Compress.Gzip);
        return BytesResponse(200, "text/plain", small).WithHeader("Content-Encoding", "gzip");
      case "/twice" =>
        // Two parts, one after the other, are one file; and something that does not belong to it.
        var one := Compress.Compress(Utf8.Encode("one"), Compress.Gzip);
        var two := Compress.Compress(Utf8.Encode("two"), Compress.Gzip);
        return BytesResponse(200, "text/plain", one + two + [0, 0, 7]).WithHeader("Content-Encoding", "Identity, X-GZIP");
      case "/nothing" => return BytesResponse(200, "text/plain", []).WithHeader("Content-Encoding", request.query);
      case "/rubbish" => return TextResponse(200, "not compressed at all").WithHeader("Content-Encoding", request.query);
      case "/whole" =>
        for i := 0 to 3 {
          if request.query == Codings[i] {
            var all := Compress.Compress(Content(), Formats[i]);
            return BytesResponse(200, "text/plain", all).WithHeader("Content-Encoding", request.query);
          }
        }
        return EmptyResponse(404);
      case "/cut" =>
        for i := 0 to 3 {
          if request.query == Codings[i] { var half := Half(Formats[i]); return BytesResponse(200, "text/plain", half).WithHeader("Content-Encoding", request.query); }
        }
        return EmptyResponse(404);
      case "/accept" => return TextResponse(200, request.Header("Accept-Encoding").GetOr("-"));
      case _ => return TextResponse(200, "plain " + request.path + " " + request.client);
    }
  }

  // Reads nothing for a while.
  class Stuck extends Server.StreamHandler {
    constructor () {}
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      Clock.Sleep(3000);
      return Some(TextResponse(200, "late"));
    }
  }

  class Constant extends Server.StreamHandler {
    constructor () {}
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      return Some(TextResponse(200, "here"));
    }
  }

  // Sends back what comes, while it comes.
  class Echo extends Server.StreamHandler {
    constructor () {}
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var started := false;
      while true
        decreases *
      {
        var piece := stream.Read();
        if piece.Failure? { return Some(Server.Refusal(piece.error)); }
        if piece.value == [] { break; }
        if !started {
          var head := stream.Start(BytesResponse(200, "text/plain", []).WithHeader("X-Name", if "name" in parameters then parameters["name"] else ""));
          expect head.Success?, "start";
          var again := stream.Start(EmptyResponse(200));
          expect again == Failure(Server.AlreadyAnswered), "started twice";
          started := true;
        }
        var written := stream.Write(piece.value);
        if written.Failure? { return None; }
      }
      return if started then None else Some(TextResponse(200, "nothing"));
    }
  }

  // Ticks until the client leaves or the server stops; then writes down that it did.
  class Ticks extends Server.StreamHandler {
    const ended: Shared.Variable<nat>
    constructor (ended: Shared.Variable<nat>) { this.ended := ended; }
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var _ := stream.Start(Response(200, [("Content-Type", Events.ContentType)], []));
      var i, open := 0, true;
      while open
        decreases *
      {
        var _ := stream.Write(Events.ToBytes(Events.Event(Format.Nat(i))));
        i := i + 1;
        open := stream.Wait(20);
      }
      var _ := ended.Update(n => (n + 1, ()));
      return None;
    }
  }

  // Goes wrong in different ways.
  class Broken extends Server.StreamHandler {
    constructor () {}
    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      match request.path
      case "/broken/early" => expect false, "on purpose";
      case "/broken/nothing" => return None;
      case "/broken/header" =>
        var r := stream.Start(EmptyResponse(200).WithHeader("a b", "x"));
        return Some(TextResponse(200, if r.Failure? then "refused" else "taken"));
      case "/broken/length" =>
        var _ := stream.Start(EmptyResponse(200).WithHeader("Content-Length", "4"));
        var a := stream.Write([65, 66, 67, 68]);
        var b := stream.Write([69]);
        expect a.Success? && b.Failure?, "length";
        return None;
      case _ =>
        var _ := stream.Write([65]);
        if request.path == "/broken/late" { expect false, "on purpose"; }
        return Some(EmptyResponse(500));
    }
  }

  // Greets, then answers every message with the same; says goodbye when asked to.
  class Talk extends Server.SocketHandler {
    const rooms: WebSocket.Rooms
    constructor (rooms: WebSocket.Rooms) { this.rooms := rooms; }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      return if request.Parameter("key") == Some("no") then Some(TextResponse(401, "who?")) else None;
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      rooms.Join(socket);
      while true
        decreases *
      {
        var r := socket.Receive();
        if r.Failure? { return; }
        match r.value
        case Text("bye") => socket.Close(3001, "as you wish"); return;
        case Text("fail") => expect false, "on purpose";
        case Text("all") => rooms.Send(WebSocket.Text("to all"));
        case Text("upstairs") => rooms.Join(socket, "upstairs"); rooms.Send(WebSocket.Text("up here"), "upstairs");
        case _ => var _ := socket.Send(r.value);
      }
    }
  }

  method Read(url: string) returns (status: nat, text: string)
    decreases *
  {
    var r := Client.Get(url);
    if r.Failure? { return 0, ""; }
    return r.value.status, r.value.BodyText().GetOr("?");
  }

  method Socket(path: string, headers: Headers := []) returns (socket: WebSocket.Socket)
    decreases *
  {
    var r := WebSocket.Connect("ws://127.0.0.1:18475" + path, headers);
    expect r.Success?, "no socket";
    return r.value;
  }

  class Ask extends Server.Program<bool> {
    const ended: Shared.Variable<nat>
    const rooms: WebSocket.Rooms
    constructor (ended: Shared.Variable<nat>, rooms: WebSocket.Rooms) { this.ended, this.rooms := ended, rooms; }

    method Run() returns (result: bool)
      decreases *
    {
      Streams();
      Redirects();
      Waiting();
      RefusedWhileItIsSent();
      Compressed();
      CutOff();
      Failures();
      Leaving();
      Sockets();
      Names();
      // One of each stays open, for the end of the server.
      var open := Client.Open(GET, Base + "/ticks", [], [], Patient);
      expect open.Success?, "ticks";
      var socket := WebSocket.Connect("http://127.0.0.1:18475/talk");
      expect socket.Success?, "talk";
      return true;
    }

    method Streams()
      decreases *
    {
      // Each piece comes back before the next one is sent, so nobody waits for the whole.
      var begun := Client.Begin(POST, Base + "/echo/a%20b", [("X-Test", "1")], Patient);
      expect begun.Success?, "begin";
      var first := begun.value.Write(Utf8.Encode("one"));
      expect first.Success?, "write";
      var second := begun.value.Write(Utf8.Encode("two"));
      expect second.Success?, "write";
      var answer := begun.value.Finish();
      expect answer.Success?, "finish";
      var head := answer.value.Head();
      expect head.status == 200 && head.Header("X-Name") == Some("a b") && head.Header("Content-Length") == None;
      var body := answer.value.ReadAll(6);
      expect body == Success(Utf8.Encode("onetwo")), "echo";

      var big := seq(300_000, i => (i % 251) as uint8);     // more than the limit of the server, less than its own
      var whole := Client.Open(POST, Base + "/echo/x", [], big, Patient);
      expect whole.Success?, "open";
      var back := whole.value.ReadAll(1_000_000);
      expect back == Success(big), "big";
      var small := Client.Open(POST, Base + "/echo/x", [], big, Patient);
      expect small.Success?, "open";
      var over := small.value.ReadAll(1000);
      expect over == Failure(Client.TooLarge(1000)), "limit";
      var closed := small.value.Read();
      expect closed.Failure?, "closed";

      // What counts is how large it is here, and not on its way.
      var zipped := Client.Send(GET, Base + "/zipped", [], [], Patient.(most := 100_000));
      expect zipped.Success? && |zipped.value.body| == 100_000;
      zipped := Client.Send(GET, Base + "/zipped", [], [], Patient.(most := 99_999));
      expect zipped == Failure(Client.TooLarge(99_999));
      zipped := Client.Send(GET, Base + "/zipped", [], [], Patient.(most := 1000, decompress := false));
      expect zipped.Success? && |zipped.value.body| > 2 && zipped.value.body[..2] == [0x1f, 0x8b] && zipped.value.Header("Content-Encoding") == Some("gzip");
      var exact := Client.Open(GET, Base + "/zipped", [], [], Patient.(decompress := false));
      expect exact.Success?;
      var exactly := exact.value.ReadAll(1000);
      expect exactly == Success(zipped.value.body);

      var ordinary := Client.Send(POST, Base + "/other", [], big, Patient);
      expect ordinary.Failure? || ordinary.value.status == 413;
      var none := Client.Send(POST, Base + "/echo/x", [], [], Patient);
      expect none.Success? && none.value.BodyText() == Success("nothing");
      var tooMuch := Client.Send(POST, Base + "/little", [], [1, 2, 3, 4, 5], Patient);
      expect tooMuch.Success? && tooMuch.value.status == 413;
      var status, text := Read(Base + "/echo/x");           // another method, and another path
      expect status == 200 && text == "plain /echo/x 127.0.0.1";
      var canceled := Client.Begin(POST, Base + "/echo/x", [], Patient);
      expect canceled.Success?;
      canceled.value.Cancel();
      var late := canceled.value.Finish();
      expect late.Failure?;
    }

    // The server ends the connection in the middle of the body. What it said before counts, not that the connection is gone.
    method RefusedWhileItIsSent()
      decreases *
    {
      var listener :- expect Tcp.Listen();
      var port := listener.Port();
      expect 0 < port < 65_536;
      var size := 20_000_000;
      var begun :- expect Client.Begin(PUT, "http://127.0.0.1:" + Format.Nat(port) + "/", [("Content-Length", Format.Nat(size))], Client.Options(10_000, true));
      var server :- expect listener.Accept(10_000);
      var line :- expect server.ReadLine();
      while line != []
        decreases *
      {
        line :- expect server.ReadLine();
      }
      var _ :- expect server.Write(Utf8.Encode("HTTP/1.1 100 Continue\r\n\r\n"));
      var piece := seq(100_000, _ => 0);
      var _ :- expect begun.Write(piece);
      var some :- expect server.ReadSome(10);
      expect some != [];
      var _ :- expect server.Write(Utf8.Encode("HTTP/1.1 403 Forbidden\r\nContent-Length: 2\r\nConnection: close\r\n\r\nno"));
      server.Close();
      listener.Stop();
      var written := |piece|;
      while written < size
        decreases size - written
      {
        var more := begun.Write(piece);
        if more.Failure? { break; }
        written := written + |piece|;
      }
      expect written < size;
      var answer :- expect begun.Finish();
      var head := answer.Head();
      expect head.status == 403, head;
      var body :- expect answer.ReadAll(10);
      expect body == Utf8.Encode("no"), body;
    }

    // Half of an answer is no answer, also when the server says that this was all.
    method Compressed()
      decreases *
    {
      var early := Client.ConnectionFailed("the body of the answer ends before its compressed data does");
      for i := 0 to 3 {
        var name := Codings[i];
        var whole := Client.Send(GET, Base + "/whole?" + name, [], [], Patient);
        expect whole.Success? && whole.value.body == Content() && whole.value.Header("Content-Encoding") == None && whole.value.Header("Content-Length") == None, name;
        var cut := Client.Send(GET, Base + "/cut?" + name, [], [], Patient);
        expect cut == Failure(early), (name, cut);
        var open :- expect Client.Open(GET, Base + "/cut?" + name, [], [], Patient);
        var some: seq<uint8> := [];
        var piece := open.Read();
        while piece.Success? && piece.value != []
          decreases *
        { some := some + piece.value; piece := open.Read(); }
        expect piece == Failure(early) && 0 < |some| < 100_000 && some == Content()[..|some|], (name, piece, |some|);
        var half := Half(Formats[i]);
        // And plus-sys says what it says without this package, whose switch changes what .NET does.
        var same := Compress.Compress(seq(100_000, _ => 97), Formats[i]);
        var unpacked := Compress.Decompress(same[..|same| / 2], Formats[i], 1_000_000);
        expect unpacked == Failure(Compress.NotValid("some of the compressed data is missing")), (name, unpacked);
        var exact := Client.Send(GET, Base + "/cut?" + name, [], [], Patient.(decompress := false));
        expect exact.Success? && exact.value.body == half && exact.value.Header("Content-Encoding") == Some(name), name;
        // An answer without a body ends nowhere too early.
        var nothing := Client.Send(GET, Base + "/nothing?" + name, [], [], Patient);
        expect nothing.Success? && nothing.value.body == [], (name, nothing);
        var head := Client.Send(HEAD, Base + "/whole?" + name, [], [], Patient);
        expect head.Success? && head.value.status == 200 && head.value.body == [], (name, head);
        var rubbish := Client.Send(GET, Base + "/rubbish?" + name, [], [], Patient);
        expect rubbish == Failure(Client.ConnectionFailed("the body of the answer is not compressed as it says")), (name, rubbish);
      }
      var twice := Client.Send(GET, Base + "/twice", [], [], Patient);
      expect twice.Success? && twice.value.BodyText() == Success("onetwo") && twice.value.Header("Content-Encoding") == Some("Identity"), twice;
      var accept := Client.Send(GET, Base + "/accept", [], [], Patient);
      expect accept.Success? && accept.value.BodyText() == Success("gzip, deflate, br"), accept;
      accept := Client.Send(GET, Base + "/accept", [("accept-encoding", "br")], [], Patient);
      expect accept.Success? && accept.value.BodyText() == Success("br"), accept;
      accept := Client.Send(GET, Base + "/accept", [], [], Patient.(decompress := false));
      expect accept.Success? && accept.value.BodyText() == Success("-"), accept;
    }

    // An answer without a length ends with the connection, so nothing else tells that half of it is missing. A server that is only slow is a Timeout, as ever.
    method CutOff()
      decreases *
    {
      var half := Half(Compress.Gzip);
      for i := 0 to 2 {
        var listener :- expect Tcp.Listen();
        var port := listener.Port();
        expect 0 < port < 65_536;
        var begun :- expect Client.Begin(POST, "http://127.0.0.1:" + Format.Nat(port) + "/", [("Content-Length", "3")], Client.Options(if i == 0 then 10_000 else 1000, true));
        var server :- expect listener.Accept(10_000);
        var _ :- expect begun.Write([1, 2, 3]);
        var line :- expect server.ReadLine();
        while line != []
          decreases *
        { line :- expect server.ReadLine(); }
        var _ :- expect server.Read(3);
        var _ :- expect server.Write(Utf8.Encode("HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\nConnection: close\r\n\r\n") + half);
        if i == 0 { server.Close(); }
        var answer :- expect begun.Finish();
        var all := answer.ReadAll(1_000_000);
        expect all == Failure(if i == 0 then Client.ConnectionFailed("the body of the answer ends before its compressed data does") else Client.Timeout), (i, all);
        if i == 1 { server.Close(); }
        listener.Stop();
      }
    }

    // What the program says about itself goes to the server that it has named, and to no other.
    method Redirects()
      decreases *
    {
      var secrets := [("Cookie", "a=1"), ("X-Api-Key", "k"), ("Authorization", "Bearer t"), ("Accept", "text/plain")];
      var home := Client.Send(POST, Base + "/home", secrets, [1], Patient);
      expect home.Success? && home.value.BodyText() == Success("GET a=1 k Bearer t text/plain"), home;
      var away := Client.Send(POST, Base + "/away", secrets, [1], Patient);
      expect away.Success? && away.value.BodyText() == Success("POST - - - text/plain"), away;
      // What one user got is not sent with what another one asks, nor anything that nobody gave.
      var enter := Client.Send(GET, Base + "/enter", [("Accept", "a/b")], [], Patient);
      expect enter.Success? && enter.value.BodyText() == Success("GET - - - a/b"), enter;
      enter := Client.Send(GET, Base + "/who", [("Cookie", "user=bo"), ("Accept", "a/b")], [], Patient);
      expect enter.Success? && enter.value.BodyText() == Success("GET user=bo - - a/b"), enter;
      var stays := Client.Send(GET, Base + "/away", secrets, [], Client.Options(20_000, false));
      expect stays.Success? && stays.value.status == 307;
      // What became a GET has no body, and says nothing about one. After a GET, there is nothing to change.
      var typed := [("Content-Type", "text/csv")];
      var moved := Client.Send(POST, Base + "/moved", typed, [1], Patient);
      expect moved.Success? && moved.value.BodyText() == Success("GET - 0"), moved;
      var put := Client.Send(PUT, Base + "/moved", typed, [1], Patient);
      expect put.Success? && put.value.BodyText() == Success("PUT text/csv 1"), put;
      // Another port is another server; nobody is there.
      var port := Client.Send(GET, Base + "/port", secrets, [], Patient);
      expect port.Failure? && port.error.ConnectionFailed?, port;
      // The name and the password of an address are for that one.
      var far := Client.Get("http://me:p%40ss@127.0.0.1:18475/away");
      expect far.Success? && far.value.BodyText() == Success("GET - - - -"), far;
      var loop := Client.Send(GET, Base + "/loop", [], [], Patient);
      expect loop.Failure? && loop.error.ConnectionFailed?;
      var named := Client.Get("http://me:p%40ss@127.0.0.1:18475/who");
      expect named.Success? && named.value.BodyText() == Success("GET - - Basic bWU6cEBzcw== -"), named;
    }

    // A server that does not read holds nobody for longer than was said.
    method Waiting()
      decreases *
    {
      var begun := Client.Begin(POST, Base + "/stuck", [], Client.Options(300, true));
      expect begun.Success?;
      var megabyte := seq(1_000_000, _ => 65 as uint8);
      var before := Clock.Monotonic();
      var written, n := Success(()), 0;
      while written.Success? && n < 100 {
        written := begun.value.Write(megabyte);
        n := n + 1;
      }
      var after := Clock.Monotonic();
      expect written == Failure(Client.Timeout), written;
      expect Clock.MillisecondsBetween(before, after) < 2500;
    }

    method Failures()
      decreases *
    {
      var early, _ := Read(Base + "/broken/early");
      expect early == 500;
      var nothing, _ := Read(Base + "/broken/nothing");
      expect nothing == 500;
      var _, header := Read(Base + "/broken/header");
      expect header == "refused";
      var _, length := Read(Base + "/broken/length");
      expect length == "ABCD";
      var late, _ := Read(Base + "/broken/late");           // 0: the client sees that something is missing
      expect late == 0;
      var response, _ := Read(Base + "/broken/response");
      expect response == 0;
    }

    method Leaving()
      decreases *
    {
      var open := Client.Open(GET, Base + "/ticks", [], [], Patient);
      expect open.Success?, "ticks";
      var reader, events: seq<Events.Event> := Events.NewReader, [];
      while |events| < 3
        decreases *
      {
        var piece := open.value.Read();
        expect piece.Success? && piece.value != [], "tick";
        var (next, more) := reader.Feed(piece.value);
        reader, events := next, events + more;
      }
      expect events[..3] == [Events.Event("0"), Events.Event("1"), Events.Event("2")];
      open.value.Close();
      var tries, n := 0, 0;
      while n == 0 && tries < 200 {
        Clock.Sleep(20);
        n := ended.Read();
        tries := tries + 1;
      }
      expect n == 1, "the handler did not notice";
      var head := Client.Send(HEAD, Base + "/ticks", [], [], Patient);
      expect head.Success? && head.value.Header("Content-Type") == Some(Events.ContentType);
    }

    // Under a name that is not its own, a server answers neither streams nor WebSockets.
    method Names()
      decreases *
    {
      var own, text := Read(Base + "/named/ours/x");
      expect own == 200 && text == "here";
      var strange, _ := Read(Base + "/named/theirs/x");
      expect strange == 421;
      var socket := Socket("/named/ours");
      socket.Close();
      var refused := WebSocket.Connect("ws://127.0.0.1:18475/named/theirs");
      expect refused == Failure(WebSocket.Refused(421)), "a name of others";
    }

    method Sockets()
      decreases *
    {
      var socket := Socket("/talk");
      var quiet := socket.Receive(50);
      expect quiet == Failure(WebSocket.Timeout), "quiet";
      var _ := socket.Send(WebSocket.Text("ñ 😀"));
      var text := socket.Receive();                         // the time that ran out lost nothing
      expect text == Success(WebSocket.Text("ñ 😀")), "text";
      var bytes := seq(40_000, i => (i % 256) as uint8);
      var _ := socket.Send(WebSocket.Binary(bytes));
      var binary := socket.Receive();
      expect binary == Success(WebSocket.Binary(bytes)), "binary";

      var other := Socket("/talk");
      var _ := other.Send(WebSocket.Text("here"));          // so that it is in the room
      var here := other.Receive();
      expect here.Success?;
      var _ := other.Send(WebSocket.Text("all"));
      var a := socket.Receive();
      var b := other.Receive();
      expect a == Success(WebSocket.Text("to all")) && b == a, "all";
      var _ := other.Send(WebSocket.Text("upstairs"));
      b := other.Receive();
      expect b == Success(WebSocket.Text("up here")), "another room";
      var up := rooms.Count("upstairs");
      var down := rooms.Count();
      var nowhere := rooms.Count("cellar");
      expect up == 1 && down == 2 && nowhere == 0;

      var _ := socket.Send(WebSocket.Text("bye"));
      var bye := socket.Receive();
      expect bye == Failure(WebSocket.Closed(3001, "as you wish")), "bye";
      var after := socket.Send(WebSocket.Text("x"));
      expect after.Failure?, "sent after the end";
      var _ := other.Send(WebSocket.Text("fail"));
      var failed := other.Receive();
      expect failed == Failure(WebSocket.Closed(1011, "Internal Server Error")), "fail";

      var long := Socket("/talk");
      var _ := long.Send(WebSocket.Binary(seq(5_000_000, _ => 0)));
      var tooLong := long.Receive();
      expect tooLong.Failure? && tooLong.error.Closed? && tooLong.error.code == 1009, "too long";

      var refused := WebSocket.Connect("ws://127.0.0.1:18475/talk?key=no");
      expect refused == Failure(WebSocket.Refused(401)), "refused";
      var stranger := WebSocket.Connect("ws://127.0.0.1:18475/talk", [("Origin", "https://evil.example")]);
      expect stranger == Failure(WebSocket.Refused(403)), "stranger";
      var friend := Socket("/talk", [("Origin", "https://friend.example")]);
      friend.Close();
      var afterClose := friend.Receive();
      expect afterClose.Failure? && afterClose.error.Closed?;
      var noSocket := WebSocket.Connect("ws://127.0.0.1:18475/other");
      expect noSocket == Failure(WebSocket.Refused(200)), "no socket";
      var status, _ := Read(Base + "/talk");                // no WebSocket: for the ordinary handler
      expect status == 200;
      var nobody := WebSocket.Connect("ws://127.0.0.1:18476/");
      expect nobody.Failure? && nobody.error.ConnectionFailed?;
      var noUrl := WebSocket.Connect("talk");
      expect noUrl.Failure? && noUrl.error.ConnectionFailed?;
      rooms.Send(WebSocket.Text("nobody hears it"));
    }
  }

  method {:test} LiveServer()
    decreases *
  {
    var plain := new Plain();
    var echo := new Echo();
    var broken := new Broken();
    var stuck := new Stuck();
    var ended := Shared.NewVariable<nat>(0);
    var ticks := new Ticks(ended);
    var rooms := WebSocket.NewRooms();
    var talk := new Talk(rooms);
    var ask := new Ask(ended, rooms);
    var live := [
      Server.Streaming(POST, "/echo/{name}", echo, Some(1_000_000)),
      Server.Streaming(POST, "/little", echo, Some(4)),
      Server.Streaming(POST, "/stuck", stuck, Some(1_000_000_000)),
      Server.Streaming(GET, "/ticks", ticks),
      Server.Streaming(GET, "/broken/{how}", broken),
      Server.Sockets("/talk", talk, ["https://friend.example"])];
    var constantly := new Constant();
    var names := [("ours", Middleware.LocalHosts(Port)), ("theirs", ["notes.example.com"])];
    for i := 0 to |names| {
      var (name, hosts) := names[i];
      var stream := Middleware.CheckedLive(Middleware.OnlyHosts(hosts), Server.Streaming(GET, "/named/" + name + "/x", constantly));
      var socket := Middleware.CheckedLive(Middleware.OnlyHosts(hosts), Server.Sockets("/named/" + name, talk));
      live := live + [stream, socket];
    }
    var before := Clock.Monotonic();
    var r := Server.ServeWhile(Server.Local(Port).(maxBodyBytes := 100_000), plain, ask, live);
    expect r == Success(true);
    // Both open connections ended, and their handlers with them: the stream at once, and the socket, whose client does not answer, after 5 s.
    var after := Clock.Monotonic();
    var n := ended.Read();
    expect n == 3, "handlers are still running";
    expect Clock.MillisecondsBetween(before, after) < 25_000;
  }
}
