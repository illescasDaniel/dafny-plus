// The desktop benchmark with plus-desktop: see ../../page/bench.js for what each answer has to be.

// What the page calls: `await dafny.now(1)`.
module Bench {
  import opened OrderModel
  import opened Plus.Desktop
  import Plus.Format

  function {:call} Now(i: nat): Task<string> { Nanoseconds().Map((n: int) => Format.Nat(i) + " " + Format.Int(n)) }
  function {:call} TotalOf(order: Order): Task<Total> { Done(Total(|order.items|, Sum(order.items))) }
}

module Main_ {
  import opened OrderModel
  import opened OrderModelDerived
  import BenchDerived
  import opened Plus.Http.Message
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import Plus.Clock
  import Plus.Console
  import Plus.Desktop
  import Plus.Env
  import Plus.Format
  import Plus.Http.Assets
  import Plus.Http.Handling
  import Plus.JsonBytes
  import Plus.Parse
  import Plus.Schema
  import Plus.Shared

  const MOST: uint32 := 10_001_000

  method MakeData() returns (data: seq<uint8>) {
    var bytes := new uint8[MOST];
    for i: uint32 := 0 to MOST {
      bytes[i] := ((i * 7 + i / 256) % 251) as uint8;
    }
    return bytes[..];
  }

  class Api extends Handling.Handler {
    const window: Desktop.Window
    const plan: string
    const data: Shared.Variable<seq<uint8>>     // made when the page asks for the first time

    constructor (window: Desktop.Window, plan: string, data: Shared.Variable<seq<uint8>>) {
      this.window, this.plan, this.data := window, plan, data;
    }

    method Handle(request: Request) returns (response: Response) {
      match request.path {
        case "/api/now" =>
          var clock := Clock.Monotonic();
          return TextResponse(200, request.Parameter("i").GetOr("") + " " + Format.Nat(clock.nanoseconds));
        case "/api/data" => response := Data(request.Parameter("size").GetOr(""));
        case "/api/upload" =>
          var body := request.body;
          return TextResponse(200, Format.Nat(|body|) + " " + (if body == [] then "" else Format.Nat(body[|body| - 1] as nat)));
        case "/api/total" => return TotalOf(request);
        case "/api/plan" => return TextResponse(200, plan);
        case "/api/ready" => Say("ready ", request); return EmptyResponse(204);
        case "/api/done" => Say("done ", request); window.Close(); return EmptyResponse(204);
        case _ => return NotFoundResponse();
      }
    }

    method Data(size: string) returns (response: Response) {
      var data := this.data.Read();
      if data == [] {
        data := MakeData();
        Shared.Write(this.data, data);
      }
      match Parse.Nat(size) {
        case Success(n) =>
          if n > |data| { return BadRequestResponse("there is less"); }
          return BytesResponse(200, "application/octet-stream", data[..n]).WithHeader("Cache-Control", "no-store");
        case Failure(_) => return BadRequestResponse("a size is missing");
      }
    }

    static function TotalOf(request: Request): Response {
      match request.BodyText()
      case Failure(_) => BadRequestResponse("the body is not a text")
      case Success(text) =>
        match Schema.OfText(OrderSchema(), text)
        case Failure(error) => BadRequestResponse(Schema.DescribeReadError(error))
        case Success(order) => JsonResponse(200, TotalSchema().write(Total(|order.items|, Sum(order.items))))
    }

    static method Say(what: string, request: Request) {
      var _ := Console.WriteLine(what + request.BodyText().GetOr(""));
      var _ := Console.Flush();
    }
  }

  method Main()
    decreases *
  {
    var files := Assets.Load("web");
    if files.Failure? { print files.error, "\n"; Env.Exit(1); }
    var plan := Env.Get("BENCH_PLAN");
    var data := Shared.NewVariable<seq<uint8>>([]);
    var window := Desktop.New(Desktop.Options("Desktop benchmark", width := 800, height := 600));
    var api := new Api(window, plan.GetOr("{}"), data);
    var page := new Assets.Folder(files.value, Some(api));
    var ended := window.Run(Desktop.Served(page), calls := BenchDerived.Calls());
    if ended.Failure? { print Desktop.Describe(ended.error), "\n"; Env.Exit(1); }
  }
}
