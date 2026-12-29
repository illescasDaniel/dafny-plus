// Plus.Http.Handling: what answers requests, wherever they come from: Plus.Http.Server from a network, Plus.Desktop from the page in a window.
module Plus.Http.Handling {
  import opened Message

  // Answers requests, many at the same time, on different threads.
  //
  // Why this is safe: Handle has no `modifies` clause, so Dafny rejects an implementation that changes the handler or any other
  // object that existed before the call. For state that handlers do share, use Plus.Shared or a database.
  trait {:termination false} Handler {
    method Handle(request: Request) returns (response: Response)
      decreases *
  }
}
