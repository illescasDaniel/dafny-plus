module PlusMailTests {
  import Plus.Format
  import Plus.Mail
  import Plus.Quoted
  import Plus.Smtp
  import Plus.Tcp
  import Plus.Text
  import Plus.Utf8
  import opened Std.Wrappers

  const Ana := Mail.Address("ana@example.com", "Ana Peña")
  const Shop := Mail.Address("shop@example.com", "The shop, Inc.")

  function Simple(): Mail.Message { Mail.Message(from := Shop, to := [Ana], subject := "Your order", text := "It is on its way.\nBye") }

  method LinesOf(message: Mail.Message) returns (lines: seq<string>) {
    expect Mail.ProblemOf(message) == None;
    lines := Mail.Lines(message, 1798702522000, "abc-1");
  }

  method {:test} WritesASimpleMessage() {
    var lines := LinesOf(Simple());
    expect lines == [
      "From: \"The shop, Inc.\" <shop@example.com>",
      "To: =?UTF-8?B?QW5hIFBlw7Fh?=",
      " <ana@example.com>",
      "Subject: Your order",
      "Date: Thu, 31 Dec 2026 07:35:22 +0000",
      "Message-ID: <abc-1@example.com>",
      "MIME-Version: 1.0",
      "Content-Type: text/plain; charset=utf-8",
      "Content-Transfer-Encoding: quoted-printable",
      "",
      "It is on its way.",
      "Bye"], Text.Join(lines, "\n");
  }

  method {:test} WritesPartsAndFiles() {
    var message := Simple().(html := Some("<p>Olá</p>"), cc := [Mail.Address("bo@example.com"), Mail.Address("cy@example.com")], bcc := [Mail.Address("dee@example.com"), Ana],
      replyTo := Some(Mail.Address("help@example.com")), headers := [("X-Shop", "1")],
      attachments := [Mail.Attachment("a.txt", [104, 105], "text/plain"), Mail.Attachment("größe.bin", seq(100, _ => 0))]);
    expect Mail.Recipients(message) == ["ana@example.com", "bo@example.com", "cy@example.com", "dee@example.com"];
    var lines := LinesOf(message);
    var text := Text.Join(lines, "\n");
    expect !Text.Contains(text, "dee@");
    expect Text.Contains(text, "Cc: bo@example.com,\n cy@example.com\nReply-To: help@example.com\n");
    expect Text.Contains(text, "X-Shop: 1\nContent-Type: multipart/mixed;\n boundary=parts\n\n--parts\nContent-Type: multipart/alternative;\n boundary=texts\n\n--texts\n");
    expect Text.Contains(text, "\n<p>Ol=C3=A1</p>\n--texts--\n--parts\nContent-Type: text/plain\nContent-Disposition: attachment;\n filename=\"a.txt\"\n");
    expect Text.Contains(text, "\n\naGk=\n--parts\n");
    expect Text.Contains(text, " filename*=UTF-8''gr%C3%B6%C3%9Fe.bin\n");
    expect Text.EndsWith(text, "==\n--parts--");
  }

  method {:test} NothingGetsOut() {
    var evil := "x\r\nBcc: eve@example.com\r\n\r\n.\r\n--parts--";
    var lines := LinesOf(Simple().(subject := evil, text := evil, html := Some(evil), from := Mail.Address("a@example.com", evil), headers := [("X-A", "1")],
      attachments := [Mail.Attachment(evil, [])]));
    var inHead := true;
    for i := 0 to |lines| {
      if lines[i] == "" { inHead := false; }
      expect !inHead || !Text.StartsWith(lines[i], "Bcc"), lines[i];
      expect lines[i] != ".";
    }
    expect |lines| > 0 && lines[|lines| - 1] == "--parts--";
    expect Text.Count(Text.Join(lines, "\n"), '\r') == 0;
  }

  method {:test} SaysWhatCannotBeSent() {
    var simple := Simple();
    var bad := ["", "a", "@", "a@", "@b", "a b@c", "a@b@c", "a@b..c", "a@-b", "a@b\r\nRCPT TO:<c@d>", "<a@b>", "ñ@b.c", "a@ñ.c", ".a@b.c", "a.@b.c", "a..b@c.d", "=?utf-8?q?admin?=@b.c"];
    for i := 0 to |bad| {
      expect !Mail.IsEmail(bad[i]), bad[i];
      expect Mail.ProblemOf(simple.(to := [Mail.Address(bad[i])])) == Some(Mail.NotAnAddress(bad[i]));
      expect Mail.ProblemOf(simple.(replyTo := Some(Mail.Address(bad[i])))) == Some(Mail.NotAnAddress(bad[i]));
    }
    expect Mail.IsEmail("o'neil+news@mail.example.co.uk") && Mail.IsEmail("root@localhost");
    expect Mail.ProblemOf(simple.(to := [])) == Some(Mail.NoRecipient);
    var names := ["", "To", "bcc", "Content-Type", "X Y", "X:Y", "X\r\nY", "-X"];
    for i := 0 to |names| { expect Mail.ProblemOf(simple.(headers := [("X-Fine", ""), (names[i], "1")])) == Some(Mail.BadHeader(names[i])), names[i]; }
  }

  method {:test} SaysWhatIsNoAttachment() {
    var simple := Simple();
    var types := ["", "text", "/a", "a/", "a/b/c", "multipart/mixed", "message/rfc822", "text/plain\r\nX: y", "Multipart/mixed", "MESSAGE/rfc822", "a/b c"];
    for i := 0 to |types| { expect Mail.ProblemOf(simple.(attachments := [Mail.Attachment("a", [], types[i])])) == Some(Mail.BadAttachment("a")), types[i]; }
    expect Mail.ProblemOf(simple.(attachments := [Mail.Attachment("", [])])) == Some(Mail.BadAttachment(""));
    expect Mail.ProblemOf(simple.(attachments := [Mail.Attachment("../a.txt", [])])).Some? && Mail.ProblemOf(simple.(attachments := [Mail.Attachment("..\\a.txt", [])])).Some?;
  }

  method {:test} NamesFiles() {
    var file := Mail.Attachment("a.xlsm", [], "application/vnd.ms-excel.sheet.macroEnabled.12");
    var lines := Mail.HeadLines(Mail.File(file).headers, 0);
    expect lines == ["Content-Type: application/vnd.ms-excel.sheet.macroEnabled.12", "Content-Disposition: attachment;", " filename=\"a.xlsm\"", "Content-Transfer-Encoding: base64"];
    // A long name is there in pieces (RFC 2231).
    file := Mail.Attachment(seq(141, _ => '日'), []);
    expect Mail.ProblemOf(Simple().(attachments := [file])).None?;
    var n := Mail.FileName(file.name);
    var letters := Text.Join(seq(70, _ => "%E6%97%A5"), "");
    expect n == ["filename*0*=UTF-8''" + letters + ";", "filename*1*=" + letters + ";", "filename*2*=%E6%97%A5"];
    expect Mail.ProblemOf(Simple().(attachments := [Mail.Attachment(seq(256, _ => 'a'), [])])).Some? && Mail.ProblemOf(Simple().(attachments := [Mail.Attachment(seq(255, _ => '\U{1F600}'), [])])).None?;
  }

  method {:test} KeepsLinesShort() {
    var lines := Mail.Lines(Simple().(subject := seq(100, _ => '\U{1F600}'), replyTo := Some(Mail.Address("a@example.com", seq(100, _ => '日')))), 0, "id");
    for i := 0 to |lines| { expect |lines[i]| <= 76, lines[i]; }
  }

  method {:test} WritesToEverybodyOnce() {
    // Different at their ends, as without dafny-plus all texts with one end have one hash.
    var all := Simple().(to := [Mail.Address("b@x.org"), Mail.Address("b@X.org"), Mail.Address("B@x.org")], bcc := seq(50_000, i requires 0 <= i => Mail.Address("a@x.org" + Format.Nat(i))) + [Mail.Address("b@x.ORG")]);
    var to := Mail.Recipients(all);
    expect |to| == 50_002 && to[..3] == ["b@x.org", "B@x.org", "a@x.org0"];
  }

  method {:test} SaysWhatIsNoValue() {
    var simple := Simple();
    var values := ["a\r\nBcc: b@example.com", "é", " a", seq(901, _ => 'a')];
    for i := 0 to |values| { expect Mail.ProblemOf(simple.(headers := [("X-A", values[i])])) == Some(Mail.BadHeader("X-A")), values[i]; }
    expect Mail.IsEmail("a@example.com");
    // What looks as if it was in the other way of writing is written in it, and so stays what it is.
    expect Mail.AddressWords(Mail.Address("a@example.com", "=?UTF-8?B?eA==?=")) != ["\"=?UTF-8?B?eA==?=\" <a@example.com>"];
  }

  method {:test} QuotesTexts() {
    expect Quoted.Lines("") == [""];
    expect Quoted.Lines("a = b\r\n.\n-- \n") == ["a =3D b", "=2E", "=2D-=20", ""];
    var long := Quoted.Lines(seq(100, _ => 'x') + "é");
    expect long == [seq(75, _ => 'x') + "=", seq(25, _ => 'x') + "=C3=A9"];
  }

  // The other side says everything at once, so one thread is enough; what it heard is read afterwards.
  method Spoken(answers: seq<string>, messages: seq<Mail.Message>, login: Option<Smtp.Login>) returns (begun: Result<(), Smtp.Error>, results: seq<Result<(), Smtp.Error>>, heard: string) {
    var listener :- expect Tcp.Listen();
    var port := listener.Port();
    expect port > 0;
    var here :- expect Tcp.Connect("127.0.0.1", port);
    var there :- expect listener.Accept();
    listener.Stop();
    var _ :- expect there.Write(Utf8.Encode(Text.Join(answers, "\r\n") + "\r\n"));
    results := [];
    // The encryption is left out here: this one is for what is said after it.
    var features := Smtp.Greet(here, Smtp.Server("localhost", safety := Smtp.Plain));
    begun := Success(());
    if features.Failure? { begun := Failure(features.error); } else if login.Some? { begun := Smtp.LogIn(here, login.value, features.value); }
    if begun.Success? { results := Smtp.SendOver(here, messages); }
    here.Close();
    heard := "";
    for i := 0 to 1000 {
      var some :- expect there.ReadSome(100_000);
      if some == [] { return; }
      heard := heard + Utf8.DecodeAll(some);
    }
  }

  method {:test} SpeaksWithAServer() {
    var ok := "250 fine";
    var begun, results, heard := Spoken(
      ["220-hello", "220 there", "250-me", "250-AUTH LOGIN plain", "250 SIZE 1000", "235 in",
       ok, ok, "354 go", ok,
       ok, "550 no such user", ok,
       ok, ok, "354 go", ok],
      [Simple(), Simple(), Simple().(to := []), Simple()], Some(Smtp.Password("ana", "secret")));
    expect begun == Success(());
    expect results == [Success(()), Failure(Smtp.Refused("RCPT", 550, "no such user")), Failure(Smtp.BadMessage(Mail.NoRecipient)), Success(())], results;
    expect Text.StartsWith(heard, "EHLO [127.0.0.1]\r\nAUTH PLAIN AGFuYQBzZWNyZXQ=\r\nMAIL FROM:<shop@example.com>\r\nRCPT TO:<ana@example.com>\r\nDATA\r\nFrom: "), heard;
    expect Text.Contains(heard, "\r\nBye\r\n.\r\nMAIL FROM:<shop@example.com>\r\nRCPT TO:<ana@example.com>\r\nRSET\r\nMAIL FROM:");
  }

  method {:test} LogsInInOtherWays() {
    var a, _, heard := Spoken(["220 hi", "250-me", "250 AUTH LOGIN", "334 VXNlcm5hbWU6", "334 UGFzc3dvcmQ6", "235 in"], [], Some(Smtp.Password("ana", "secret")));
    expect a.Success? && Text.EndsWith(heard, "AUTH LOGIN\r\nYW5h\r\nc2VjcmV0\r\n"), heard;
    var b, _, token := Spoken(["220 hi", "250-me", "250 AUTH XOAUTH2", "535-no", "535 way"], [], Some(Smtp.Token("ana", "t")));
    expect b == Failure(Smtp.Refused("AUTH", 535, "no way")) && Text.EndsWith(token, "AUTH XOAUTH2 dXNlcj1hbmEBYXV0aD1CZWFyZXIgdAEB\r\n"), token;
    var c, _, _ := Spoken(["220 hi", "250 me"], [], Some(Smtp.Password("ana", "secret")));
    expect c == Failure(Smtp.NoWayToLogIn);
    var d, _, _ := Spoken(["HTTP/1.1 400 Bad Request"], [], None);
    expect d == Failure(Smtp.NoSmtp);
    // Why a token is not good comes first, and the no after an empty line.
    var f, _, asked := Spoken(["220 hi", "250-me", "250 AUTH XOAUTH2", "334 eyJzdGF0dXMiOiI0MDAifQ==", "535 expired"], [], Some(Smtp.Token("ana", "t")));
    expect f == Failure(Smtp.Refused("AUTH", 535, "expired")) && Text.EndsWith(asked, "dAEB\r\n\r\n"), asked;
    var e := Smtp.Send(Smtp.Server("localhost", 1, login := Some(Smtp.Token("a", "b")), safety := Smtp.Plain), Simple());
    expect e == Failure(Smtp.NotEncrypted);
  }

  // Even when the server said that it is encrypted.
  method {:test} AsksTheConnectionItself() {
    var listener :- expect Tcp.Listen();
    var port := listener.Port();
    expect port > 0;
    var here :- expect Tcp.Connect("127.0.0.1", port);
    var there :- expect listener.Accept();
    listener.Stop();
    var _ :- expect there.Write(Utf8.Encode("220 hi\r\n250-me\r\n250 AUTH PLAIN\r\n"));
    var begun := Smtp.Begin(here, Smtp.Server("localhost", safety := Smtp.Tls, login := Some(Smtp.Password("ana", "secret"))));
    expect begun == Failure(Smtp.NotEncrypted);
  }

  method {:test} GivesNothingWithoutEncryption() {
    var listener :- expect Tcp.Listen();
    var port := listener.Port();
    expect port > 0;
    var here :- expect Tcp.Connect("127.0.0.1", port);
    var there :- expect listener.Accept();
    var _ :- expect there.Write(Utf8.Encode("220 hi\r\n250-me\r\n250 AUTH PLAIN\r\n"));
    var r := Smtp.Begin(here, Smtp.Server("localhost", login := Some(Smtp.Password("a", "b"))));
    expect r == Failure(Smtp.NotEncrypted);
    here.Close();
    var hello :- expect there.ReadLine();
    var end :- expect there.ReadSome(10);
    expect hello == Utf8.Encode("EHLO [127.0.0.1]") && end == [];
    expect Smtp.CanTryAgain(Smtp.Refused("RCPT", 450, "")) && !Smtp.CanTryAgain(Smtp.Refused("RCPT", 550, ""));
    expect Smtp.Describe(Smtp.Refused("RCPT", 550, "no\n")) == "the server said no to RCPT (550): no?";
  }
}
