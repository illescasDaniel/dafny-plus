// Adds the numbers on standard input, one on each line. Everything with an effect is here.
// Exit code: 0, 1 when something is no number, 64 for wrong usage.
module Main_ {
  import opened Std.Wrappers
  import Plus.Console
  import Plus.Env
  import Plus.Format
  import Total

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    if arguments != [] {
      var _ := Console.WriteErrorLine("usage: total < NUMBERS");
      Env.Exit(64);
    }
    var ended := Run();
    match ended
    case Success(sum) => var _ := Console.WriteLine(Format.Int(sum));
    case Failure(reason) =>
      var _ := Console.WriteErrorLine("total: " + reason);
      Env.Exit(1);
  }

  method Run() returns (r: Result<int, string>)
    decreases *
  {
    var state := Total.Start;
    while true
      decreases *   // standard input can go on forever
    {
      var line := Console.ReadLine();
      match line
      case Failure(_) => return Failure("cannot read standard input");
      case Success(None) => return Success(state.sum);
      case Success(Some(text)) =>
        match Total.Step(state, text) {
          case Failure(reason) => return Failure("line " + Format.Nat(state.lines + 1) + " is " + reason);
          case Success(next) => state := next;
        }
    }
  }
}
