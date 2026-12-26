// Prototype: Std.IO-style stdin for the Rust target, plus a pure "handler" shape.
module {:extern "StdIn"} StdIn {
  method {:extern} ReadLine() returns (ok: bool, line: string)
}
module App {
  import StdIn
  datatype Request = Request(verb: string, path: string)
  datatype Response = Response(status: int, body: string)
  // Pure, total, verifiable endpoint logic: no I/O.
  function Handle(r: Request): Response
    ensures Handle(r).status in {200, 404}
  {
    if r.verb == "GET" && r.path == "/health" then Response(200, "ok") else Response(404, "not found")
  }
  function Split(s: string, sep: char): seq<string> {
    if |s| == 0 then [""] else
      var rest := Split(s[1..], sep);
      if s[0] == sep then [""] + rest else [[s[0]] + rest[0]] + rest[1..]
  }
  method Main() decreases * {
    while true decreases * {
      var ok, line := StdIn.ReadLine();
      if !ok { break; }
      var parts := Split(line, ' ');
      if |parts| == 2 { var resp := Handle(Request(parts[0], parts[1])); print resp.status, " ", resp.body, "\n"; }
      else { print "400 bad request\n"; }
    }
  }
}
