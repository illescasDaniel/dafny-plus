// Tokens, mail and jobs, timed: see compare.py. Each command prints one line with one number for each column of its row.
module Services {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Clock
  import Plus.Db
  import Plus.Jobs
  import Plus.Jwt
  import Plus.Mail
  import Plus.Mysql
  import Plus.Parse
  import Plus.Plans
  import Plus.Postgres
  import Plus.Random
  import S = Plus.Schema
  import Plus.Signatures
  import Plus.Smtp
  import Plus.Sql
  import Plus.Sqlite
  import Plus.Text

  method Main(args: seq<string>)
    decreases *
  {
    expect |args| >= 2, "services tokens | mail PORT | jobs ADDRESS";
    if args[1] == "tokens" { Tokens(); }
    else {
      expect |args| == 3;
      if args[1] == "mail" { SendMail(args[2]); } else { DoJobs(args[2]); }
    }
  }

  // Nanoseconds for each: HS256, ES256 and RS256, to check and to sign.
  method Tokens() {
    var now, claims := 1_800_000_000_000, Jwt.Claims(Some("user-12345"), Some(2_000_000_000_000), Some("https://accounts.example.com"), ["shop"], None, Some(1_700_000_000_000));
    var secret := Random.Bytes(32);
    var rules := Jwt.Rules([], Some("shop"), Some("https://accounts.example.com"));
    // The first round is to get warm.
    for round := 0 to 2 {
      var ec := Signatures.NewKey(Signatures.Es256);
      var rsa := Signatures.NewKey(Signatures.Rs256);
      for k := 0 to 3 {
        var token := Jwt.SignWith(claims, secret);
        var known := Jwt.Known(Jwt.Shared(secret));
        if k > 0 {
          var key := if k == 1 then ec else rsa;
          token := Jwt.Sign(claims, key);
          known := Jwt.Known(Jwt.Theirs(key.publicKey));
        }
        var checks, signs := if k == 0 then 20_000 else 2000, if k == 0 then 20_000 else 200;
        var t0 := Clock.Monotonic();
        for i := 0 to checks { var r := Jwt.Check(token, now, rules.(keys := [known])); expect r.Success?; }
        var t1 := Clock.Monotonic();
        for i := 0 to signs { if k == 0 { token := Jwt.SignWith(claims, secret); } else { token := Jwt.Sign(claims, if k == 1 then ec else rsa); } }
        var t2 := Clock.Monotonic();
        if round == 1 { print Clock.NanosecondsBetween(t0, t1) / checks, " ", Clock.NanosecondsBetween(t1, t2) / signs, " "; }
      }
    }
  }

  // Milliseconds for 500 small messages over one connection, and for one with a file of 10 MB.
  method SendMail(port: string) {
    var p :- expect Parse.Nat(port);
    var server := Smtp.Server("127.0.0.1", port := p, safety := Smtp.Plain);
    var small := Mail.Message(from := Mail.Address("shop@example.com", "Größe"), to := [Mail.Address("ana@example.com", "Ana")], subject := "Your order is on its way — 你好",
                              text := "Olá\n\nIt is on its way.\n", html := Some("<p>你好, it is <b>on its way</b>.</p>"), attachments := [Mail.Attachment("a.bin", File(1000))]);
    var large := small.(attachments := [Mail.Attachment("b.bin", File(10_000_000))]);
    expect |large.attachments[0].bytes| == 10_000_000;
    var t0 := Clock.Monotonic();
    var many := Smtp.SendAll(server, seq(500, _ => small));
    var t1 := Clock.Monotonic();
    var one := Smtp.Send(server, large);
    var t2 := Clock.Monotonic();
    expect one.Success? && forall r <- many :: r.Success?;
    print Clock.MillisecondsBetween(t0, t1), " ", Clock.MillisecondsBetween(t1, t2);
  }

  function File(size: nat): seq<uint8> { seq(size, i => (i % 251) as uint8) }

  const Queue := Jobs.Queue("bench_jobs", S.Strings())

  class Nothing extends Jobs.Doer<string> {
    constructor () {}
    method Do(job: string) returns (r: Result<(), string>)
      decreases *
    { r := Success(()); }
  }

  // Jobs in a second that do nothing: with 1, 4 and 16 threads.
  method DoJobs(address: string)
    decreases *
  {
    var opened_: Result<Db.Database, Db.Error>;
    if Text.StartsWith(address, "postgres") { opened_ := Postgres.Open(address); }
    else if Text.StartsWith(address, "mysql") { opened_ := Mysql.Open(address); }
    else { opened_ := Sqlite.Open(address); }
    var db :- expect opened_;
    var threads := [1, 4, 16];
    for i := 0 to 3 {
      var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS bench_jobs"));
      var statements := Queue.Migration().statements;
      for k := 0 to |statements| { var _ :- expect db.Run(statements[k]); }
      var _ :- expect Plans.Perform(db, Plans.InsertAll(Queue.Table(), seq(20_000, _ => Queue.New("hello", 0, None))));
      var doer := new Nothing();
      var t0 := Clock.Monotonic();
      var workers :- expect Jobs.Start(db, Queue, doer, count := threads[i], pollMilliseconds := 10);
      while true
        decreases *
      {
        var left :- expect Plans.Look(db, Queue.Waiting());
        if left == 0 { break; }
        Clock.Sleep(5);
      }
      var t1 := Clock.Monotonic();
      var _ := workers.Stop();
      print 20_000_000 / (Clock.MillisecondsBetween(t0, t1) + 1), " ";
    }
    var _ := db.Run(Sql.Raw("DROP TABLE IF EXISTS bench_jobs"));
  }
}
