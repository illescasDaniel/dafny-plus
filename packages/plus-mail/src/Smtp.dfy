// Plus.Smtp: sends the messages of Plus.Mail through a mail server (RFC 5321). Verified on top of Plus.Tcp: no address, name or text of a message can become a
// command. A password only goes over an encrypted connection: that is not proved, but looked at right before it.
//
//   var server := Smtp.Server("smtp.example.com", login := Some(Smtp.Password("shop", password)));
//   var sent := Smtp.Send(server, message);
module Plus.Smtp {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Base64
  import Clock
  import Format
  import Mail
  import Quoted
  import Random
  import Tcp
  import Text
  import Utf8

  datatype Safety =
    // Begins without encryption and asks for it, most often on port 587. A server that has none, or somebody on the way who says so, gets nothing.
    | StartTls
    // Encrypted from the first byte, most often on port 465.
    | Tls
    // Never encrypted: for a program on the same machine that catches mail while you develop. It gets no password.
    | Plain

  datatype Login =
    | Password(user: string, password: string)
    // An access token of OAuth, for services that take no passwords.
    | Token(user: string, token: string)

  datatype Server = Server(
    host: string,
    port: nat := 587,
    login: Option<Login> := None,
    safety: Safety := StartTls,
    // A PEM file with the certificate that signs the one of the server, when that is one of your own.
    authority: Option<string> := None,
    // For each step.
    timeoutMilliseconds: nat := 30_000,
    // What this machine calls itself.
    name: string := "[127.0.0.1]")

  datatype Error =
    | BadMessage(problem: Mail.Problem)
    | NoConnection(error: Tcp.Error)
    // It does not offer encryption, or there is a login for a connection that is Plain.
    | NotEncrypted
    // The server does not know the ways to log in that there are here.
    | NoWayToLogIn
    // What it said no to, such as "RCPT", with its number and its words. A number that begins with 4 can go well later, with 5 it will not.
    | Refused(command: string, code: nat, text: string)
    // It said something that is no SMTP.
    | NoSmtp

  function Describe(error: Error): string {
    match error
    case BadMessage(problem) => Mail.Describe(problem)
    case NoConnection(e) => Tcp.Describe(e)
    case NotEncrypted => "the connection is not encrypted"
    case NoWayToLogIn => "the server takes no login of this kind"
    case Refused(command, code, text) => "the server said no to " + command + " (" + Format.Nat(code) + "): " + Text.Printable(text)
    case NoSmtp => "this is no mail server"
  }

  // Whether another try, some minutes later, can go better.
  predicate CanTryAgain(error: Error) { (error.Refused? && 400 <= error.code < 500) || (error.NoConnection? && !error.error.NotTrusted?) }

  // The server has taken the message for everybody in it. If it says no to one of them, nobody gets it. When the connection ends just after the message was sent, it can have
  // been taken although this says that there was no connection.
  method Send(server: Server, message: Mail.Message) returns (r: Result<(), Error>) {
    var results := SendAll(server, [message]);
    r := results[0];
  }

  // Many over one connection, which is a lot faster than one by one. A message that is refused does not stop those after it.
  method SendAll(server: Server, messages: seq<Mail.Message>) returns (results: seq<Result<(), Error>>)
    ensures |results| == |messages|
  {
    if messages == [] { return []; }
    var connected := Connected(server);
    if connected.Failure? {
      return seq(|messages|, i requires 0 <= i < |messages| =>
        match Mail.ProblemOf(messages[i]) case Some(problem) => Failure(BadMessage(problem)) case None => Failure(connected.error));
    }
    results := SendOver(connected.value, messages);
    var _ := Ask(connected.value, "QUIT", "QUIT", 200);
    connected.value.Close();
  }

  // Connects and logs in.
  method Connected(server: Server) returns (r: Result<Tcp.Connection, Error>) {
    if server.login.Some? && server.safety.Plain? { return Failure(NotEncrypted); }
    var c := Tcp.Connect(server.host, server.port, if server.safety.Tls? then Tcp.Encrypted(server.authority) else Tcp.Plain, server.timeoutMilliseconds);
    if c.Failure? { return Failure(NoConnection(c.error)); }
    var ready := Begin(c.value, server);
    if ready.Failure? {
      c.value.Close();
      return Failure(ready.error);
    }
    return Success(c.value);
  }

  // The words before the first message.
  method Begin(connection: Tcp.Connection, server: Server) returns (r: Result<(), Error>) {
    var features :- Greet(connection, server);
    if server.login.None? { return Success(()); }
    // Whatever was said and done until here: this is asked of the connection itself.
    var isEncrypted := connection.IsEncrypted();
    if !isEncrypted { return Failure(NotEncrypted); }
    r := LogIn(connection, server.login.value, features);
  }

  // Ends in what the server can do.
  method Greet(connection: Tcp.Connection, server: Server) returns (r: Result<seq<string>, Error>) {
    var _ :- Answer(connection, "the connection", 200);
    var hello := "EHLO " + PlainOnly(server.name);
    var features :- Ask(connection, "EHLO", hello, 200);
    if server.safety.StartTls? {
      if !Offers(features.lines, "STARTTLS") { return Failure(NotEncrypted); }
      var _ :- Ask(connection, "STARTTLS", "STARTTLS", 200);
      var safe := Tcp.Encrypt(connection, server.host, server.authority);
      if safe.Failure? { return Failure(NoConnection(safe.error)); }
      // What it said before could have been said by somebody else.
      features :- Ask(connection, "EHLO", hello, 200);
    }
    return Success(features.lines);
  }

  method LogIn(connection: Tcp.Connection, login: Login, features: seq<string>) returns (r: Result<(), Error>) {
    match login
    case Password(user, password) =>
      if Offers(features, "AUTH", "PLAIN") {
        var _ :- Ask(connection, "AUTH", "AUTH PLAIN " + Coded("\0" + user + "\0" + password), 200);
      } else if Offers(features, "AUTH", "LOGIN") {
        var _ :- Ask(connection, "AUTH", "AUTH LOGIN", 300);
        var _ :- Ask(connection, "AUTH", Coded(user), 300);
        var _ :- Ask(connection, "AUTH", Coded(password), 200);
      } else {
        return Failure(NoWayToLogIn);
      }
      return Success(());
    case Token(user, token) =>
      if !Offers(features, "AUTH", "XOAUTH2") { return Failure(NoWayToLogIn); }
      var _ :- Ask(connection, "AUTH", "AUTH XOAUTH2 " + Coded("user=" + user + "\U{1}auth=Bearer " + token + "\U{1}\U{1}"), 200, isPatient := true);
      return Success(());
  }

  method SendOver(connection: Tcp.Connection, messages: seq<Mail.Message>) returns (results: seq<Result<(), Error>>)
    ensures |results| == |messages|
  {
    results := [];
    for i := 0 to |messages|
      invariant |results| == i
    {
      var problem := Mail.ProblemOf(messages[i]);
      var one: Result<(), Error>;
      if problem.Some? {
        one := Failure(BadMessage(problem.value));
      } else {
        one := SendOne(connection, messages[i]);
        // After anything else nobody knows which answer belongs to what, so the others are not tried.
        if one.Failure? { if one.error.Refused? { var _ := Ask(connection, "RSET", "RSET", 200); } else { connection.Close(); } }
      }
      results := results + [one];
    }
  }

  method SendOne(connection: Tcp.Connection, message: Mail.Message) returns (r: Result<(), Error>)
    requires Mail.ProblemOf(message).None?
  {
    Mail.EmailIsPlain(message.from.email);
    var _ :- Ask(connection, "MAIL", "MAIL FROM:<" + message.from.email + ">", 200);
    var to := Mail.Recipients(message);
    Mail.RecipientsAreEmails(message);
    for i := 0 to |to| {
      Mail.EmailIsPlain(to[i]);
      var _ :- Ask(connection, "RCPT", "RCPT TO:<" + to[i] + ">", 200);
    }
    var _ :- Ask(connection, "DATA", "DATA", 300);
    var now := Clock.UnixMilliseconds();
    var random := Random.Bytes(18);
    var id := Base64.ForUrl(random);
    Base64.ForUrlIsPlain(random);
    var lines := Mail.Lines(message, now, id);
    // None of the lines is a ".", so the one at the end is the end.
    var sent := connection.Write(Utf8.Encode(Text.Join(lines, "\r\n") + "\r\n.\r\n"));
    if sent.Failure? { return Failure(NoConnection(sent.error)); }
    var _ :- Answer(connection, "the message", 200);
    r := Success(());
  }

  // ---------------------------------------------------------------- questions and answers

  datatype Reply = Reply(code: nat, lines: seq<string>)

  // One line, which cannot be two: that is what the proofs are about.
  method Ask(connection: Tcp.Connection, command: string, line: string, wanted: nat, isPatient: bool := false) returns (r: Result<Reply, Error>)
    requires forall c <- line :: Quoted.IsPlain(c)
  {
    var sent := connection.Write(Utf8.Encode(line + "\r\n"));
    if sent.Failure? { return Failure(NoConnection(sent.error)); }
    r := Answer(connection, command, wanted);
    if isPatient && r.Failure? && r.error.Refused? && r.error.code == 334 {
      // It says in a language of its own what is wrong with a token, and says no after an empty line.
      sent := connection.Write(Utf8.Encode("\r\n"));
      if sent.Failure? { return Failure(NoConnection(sent.error)); }
      r := Answer(connection, command, wanted);
    }
  }

  // For all lines of one answer, however slowly they come.
  const LongestAnswer := 300_000

  // Reads what the server says: "250-one", "250 the last". `wanted` is 200 for "done" and 300 for "go on".
  method Answer(connection: Tcp.Connection, command: string, wanted: nat) returns (r: Result<Reply, Error>) {
    var lines: seq<string> := [];
    var start := Clock.Monotonic();
    for i := 0 to 100 {
      var now := Clock.Monotonic();
      if Clock.MillisecondsBetween(start, now) > LongestAnswer { return Failure(NoConnection(Tcp.Timeout)); }
      var bytes := connection.ReadLine(4096);
      if bytes.Failure? { return Failure(if bytes.error.TooLong? then NoSmtp else NoConnection(bytes.error)); }
      var line := Utf8.DecodeAll(bytes.value);
      var code := CodeOf(line);
      if code.None? { return Failure(NoSmtp); }
      lines := lines + [line[if |line| > 3 then 4 else 3..]];
      if |line| == 3 || line[3] == ' ' {
        if wanted <= code.value < wanted + 100 { return Success(Reply(code.value, lines)); }
        return Failure(Refused(command, code.value, Text.Join(lines, " ")));
      }
    }
    return Failure(NoSmtp);
  }

  function CodeOf(line: string): (r: Option<nat>)
    ensures r.Some? ==> |line| >= 3 && r.value < 1000
  {
    if |line| >= 3 && (forall i | 0 <= i < 3 :: '0' <= line[i] <= '9') && (|line| == 3 || line[3] in " -")
    then Some((line[0] as int - 48) * 100 + (line[1] as int - 48) * 10 + line[2] as int - 48) else None
  }

  // Whether one of the lines begins with the word, and has the other one behind it: "AUTH PLAIN LOGIN".
  predicate Offers(lines: seq<string>, word: string, other: string := "") {
    exists line <- lines :: var words := Text.Words(Text.ToUpperAscii(line)); words != [] && words[0] == word && (other == "" || other in words[1..])
  }

  function Coded(text: string): (r: string)
    ensures forall c <- r :: Quoted.IsPlain(c)
  {
    Base64.OfBytesIsPlain(Utf8.Encode(text));
    assert forall c :: Base64.IsForText(c) ==> Quoted.IsPlain(c);
    Base64.OfBytes(Utf8.Encode(text))
  }

  function PlainOnly(text: string): (r: string)
    ensures forall c <- r :: Quoted.IsPlain(c)
  { seq(|text|, i requires 0 <= i < |text| => if Quoted.IsPlain(text[i]) then text[i] else '?') }
}
