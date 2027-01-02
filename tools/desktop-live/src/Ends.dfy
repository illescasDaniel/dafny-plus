// A window that ends while its handler runs: `desktop-live ends HOW [left]`. What has to come out of it is in ends.sh.
module Ends {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Clock
  import Plus.Console
  import Plus.Desktop
  import Plus.Http.Handling
  import Plus.Process
  import Plus.Shared
  import Whole

  method Say(text: string) {
    var _ := Console.WriteLine(text);
    var _ := Console.Flush();
  }

  // Says at once when it is true, or after 60 seconds.
  method WaitFor(closed: Shared.Variable<bool>) returns (isClosed: bool) {
    isClosed := closed.Read();
    for i := 0 to 1200 {
      if isClosed { return; }
      Clock.Sleep(50);
      isClosed := closed.Read();
    }
  }

  class Work extends Handling.Handler {
    const how: string
    const isLeft: bool     // somebody else ends the window
    const closed: Shared.Variable<bool>
    constructor (how: string, isLeft: bool, closed: Shared.Variable<bool>) { this.how, this.isLeft, this.closed := how, isLeft, closed; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if request.path != "/work" { return NotFoundResponse(); }
      var child := Process.Begin("sh", ["-c", "echo child $$; exec sleep 60"]);
      Clock.Sleep(300);    // until it has said that
      var isEarly := closed.Read();
      Say(if isEarly then "FAILED closed is true in an open window" else "working");
      if !isLeft { var _ := Whole.Press("close", "Ends", ""); }
      match how {
        case "sleeps" => Clock.Sleep(60_000); Say("the handler slept");
        case "watches" =>
          var isClosed := WaitFor(closed);
          Say(if isClosed then "the handler saw it" else "the handler saw nothing");
          if child.Success? { child.value.Stop(); }
        case _ =>
          Clock.Sleep(2000);
          if child.Success? { child.value.Stop(); }
          Say("the handler ended");
      }
      return EmptyResponse(204);
    }
  }

  method Run(how: string, isLeft: bool)
    decreases *
  {
    var closed := Shared.NewVariable(false);
    var work := new Work(how, isLeft, closed);
    var options := Desktop.Options("Ends", width := 300, height := 200);
    // The user may not close the window that is left to others.
    var closing := if isLeft then Desktop.Asks(Desktop.Done(false)) else Desktop.Closes;
    match how {
      case "nowhere" => Nowhere(options, work);
      case "sleeps" => Desktop.Start(options, page := "web/ends", site := Some(work), closing := closing, closed := Some(closed), endsWithin := Some(1_000));
      case "watches" => Desktop.Start(options, page := "web/ends", site := Some(work), closing := closing, closed := Some(closed), endsWithin := Some(30_000));
      case _ => Desktop.Start(options, page := "web/ends", site := Some(work));
    }
    Say("after Start");
  }

  // Without a display, and with options that are wrong: who looks at `closed` beside the window has to end too.
  method Nowhere(options: Desktop.Options, handler: Handling.Handler)
    decreases *
  {
    for i := 0 to 2 {
      var closed := Shared.NewVariable(false);
      var window := Desktop.New(if i == 0 then options else options.(origins := ["https:"]));
      var ended := window.Run(Desktop.Served(handler), closed := Some(closed), endsWithin := Some(0));
      var isClosed := closed.Read();
      Say(if ended.Failure? && isClosed then "ok closed without a window: " + Desktop.Describe(ended.error) else "FAILED closed without a window");
    }
  }
}
