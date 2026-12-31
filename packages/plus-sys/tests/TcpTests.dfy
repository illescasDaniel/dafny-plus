module PlusTcpTests {
  import Plus.Tcp
  import Plus.Utf8
  import opened Std.Wrappers
  import opened Std.BoundedInts

  // Two ends in one thread: the system keeps what was sent until it is read.
  method Two(time: nat := 5000) returns (here: Tcp.Connection, there: Tcp.Connection) {
    var listener :- expect Tcp.Listen();
    var port := listener.Port();
    expect port > 0;
    here :- expect Tcp.Connect("127.0.0.1", port, timeoutMilliseconds := time);
    there :- expect listener.Accept();
    listener.Stop();
  }

  method {:test} SendsAndReads() {
    var here, there := Two();
    var _ :- expect here.Write(Utf8.Encode("one\r\ntwo\n\nrest"));
    var a :- expect there.ReadLine();
    var b :- expect there.ReadLine();
    var c :- expect there.ReadLine();
    var d :- expect there.Read(2);
    var e :- expect there.ReadSome(100);
    expect [a, b, c, d, e] == [Utf8.Encode("one"), Utf8.Encode("two"), [], Utf8.Encode("re"), Utf8.Encode("st")];
    var nothing :- expect there.Read(0);
    expect nothing == [];
    here.Close();
    here.Close();
    var end :- expect there.ReadSome(100);
    expect end == [];
    var more := there.Read(1);
    expect more == Failure(Tcp.Closed);
    var closed := here.Write([1]);
    expect closed == Failure(Tcp.Closed);
  }

  method {:test} HasLimits() {
    var here, there := Two(200);
    var none := here.Read(1);
    expect none == Failure(Tcp.Timeout);
    var after := here.Read(1);
    expect after == Failure(Tcp.Closed);
    var isEncrypted := here.IsEncrypted();
    expect !isEncrypted;
    here, there := Two();
    var _ :- expect here.Write(seq(30_000, _ => 65) + [10] + seq(10, _ => 66) + [13, 10]);
    var long :- expect there.ReadLine(30_000);
    expect |long| == 30_000;
    var exact := there.ReadLine(9);
    expect exact == Failure(Tcp.TooLong);
  }

  method {:test} SaysWhatIsWrong() {
    var listener :- expect Tcp.Listen();
    var port := listener.Port();
    listener.Stop();
    expect port > 0;
    var nobody := Tcp.Connect("127.0.0.1", port);
    expect nobody.Failure? && nobody.error.ConnectionFailed?;
    var noPort := Tcp.Connect("127.0.0.1", 70_000);
    expect noPort.Failure? && noPort.error.ConnectionFailed?;
    // Whoever speaks no TLS is not trusted, and neither is something that came before it.
    var here, there := Two();
    var _ :- expect there.Write(Utf8.Encode("220 hello\r\n220 injected\r\n"));
    var line :- expect here.ReadLine();
    var early := Tcp.Encrypt(here, "localhost");
    expect early.Failure? && early.error.NotTrusted?;
    here, there := Two();
    there.Close();
    var none := Tcp.Encrypt(here, "localhost");
    expect none.Failure?;
  }
}
