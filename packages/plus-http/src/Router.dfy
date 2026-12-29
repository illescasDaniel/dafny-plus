// Plus.Http.Router: routes as data, path patterns with parameters, and a total, verified dispatch.
// Pure: a handler is a function from the application state and a request to the new state and a
// response, so a whole API is a state machine that can be reasoned about (see the lemmas).
module Plus.Http.Router {
  import opened Std.Wrappers
  import opened Message
  import opened Std.BoundedInts
  import opened Buffers
  import Text
  import Url

  // ---------------------------------------------------------------- patterns

  datatype Segment = Literal(text: string) | Parameter(name: string)

  // "/users/{id}/notes" is [Literal("users"), Parameter("id"), Literal("notes")].
  type Pattern = seq<Segment>

  // The values captured for the parameters of a pattern.
  type Parameters = map<string, string>

  function ParseSegment(text: string): Segment {
    if |text| >= 2 && text[0] == '{' && text[|text| - 1] == '}' then Parameter(text[1..|text| - 1])
    else Literal(text)
  }

  // Reads a pattern: segments are separated by '/', a segment in braces is a parameter.
  function P(text: string): Pattern {
    var parts := Text.NonEmpty(Text.Split(text, '/'));
    seq(|parts|, i requires 0 <= i < |parts| => ParseSegment(parts[i]))
  }

  // Matches decoded path segments against a pattern. A literal must be equal, a parameter takes
  // any segment; a parameter name used twice must take the same value both times.
  function Match(pattern: Pattern, segments: seq<string>): (r: Option<Parameters>)
    ensures r.Some? ==> |pattern| == |segments|
  {
    if |pattern| != |segments| then None
    else if |pattern| == 0 then Some(map[])
    else
      var rest :- Match(pattern[1..], segments[1..]);
      match pattern[0]
      case Literal(text) => if text == segments[0] then Some(rest) else None
      case Parameter(name) =>
        if name in rest && rest[name] != segments[0] then None else Some(rest[name := segments[0]])
  } by method {
    if |pattern| != |segments| { return None; }
    // Most routes are for other paths, and most of those show it in a literal: no map for them.
    var n := Size(pattern);
    var k: uint32 := 0;
    while k < n
      invariant k <= n
    {
      if pattern[k].Literal? && pattern[k].text != segments[k] {
        assert pattern[k..][0] == pattern[k] && segments[k..][0] == segments[k];
        NoMatchFrom(pattern, segments, k as nat);
        return None;
      }
      k := k + 1;
    }
    var i := n;
    var taken: Parameters := map[];
    while i > 0
      invariant i as nat <= |pattern| && Match(pattern[i..], segments[i..]) == Some(taken)
    {
      i := i - 1;
      assert pattern[i..][1..] == pattern[i + 1..] && segments[i..][1..] == segments[i + 1..];
      match pattern[i] {
        case Literal(text) =>
          if text != segments[i] { NoMatchFrom(pattern, segments, i as nat); return None; }
        case Parameter(name) =>
          if name in taken && taken[name] != segments[i] { NoMatchFrom(pattern, segments, i as nat); return None; }
          taken := taken[name := segments[i]];
      }
    }
    assert pattern[0..] == pattern && segments[0..] == segments;
    return Some(taken);
  }

  // What does not match from some segment on does not match.
  lemma NoMatchFrom(pattern: Pattern, segments: seq<string>, i: nat)
    requires i <= |pattern| == |segments| && Match(pattern[i..], segments[i..]).None?
    ensures Match(pattern, segments).None?
  {
    if i == 0 {
      assert pattern[0..] == pattern && segments[0..] == segments;
    } else {
      assert pattern[i - 1..][1..] == pattern[i..] && segments[i - 1..][1..] == segments[i..];
      NoMatchFrom(pattern, segments, i - 1);
    }
  }

  // The path segments a pattern stands for once its parameters are given: the inverse of Match.
  function Fill(pattern: Pattern, parameters: Parameters): Option<seq<string>> {
    if |pattern| == 0 then Some([])
    else
      var rest :- Fill(pattern[1..], parameters);
      match pattern[0]
      case Literal(text) => Some([text] + rest)
      case Parameter(name) => if name in parameters then Some([parameters[name]] + rest) else None
  }

  // ---------------------------------------------------------------- routes

  // A handler gets the state, the request and the captured parameters; it returns the new state
  // and the response. It is a total function: it cannot fail, block or perform effects.
  type Handler<!State> = (State, Request, Parameters) -> (State, Response)

  datatype Route<!State> = Route(verb: Method, pattern: Pattern, handler: Handler<State>)

  predicate Accepts<State>(route: Route<State>, verb: Method, segments: seq<string>) {
    route.verb == verb && Match(route.pattern, segments).Some?
  }

  // The first route at or after `from` that accepts the request.
  function FirstMatch<State>(routes: seq<Route<State>>, verb: Method, segments: seq<string>, from: nat := 0)
    : (r: Option<nat>)
    requires from <= |routes|
    ensures r.Some? ==> from <= r.value < |routes| && Accepts(routes[r.value], verb, segments)
    ensures r.Some? ==> forall j | from <= j < r.value :: !Accepts(routes[j], verb, segments)
    ensures r.None? ==> forall j | from <= j < |routes| :: !Accepts(routes[j], verb, segments)
    decreases |routes| - from
  {
    if from == |routes| then None
    else if Accepts(routes[from], verb, segments) then Some(from)
    else FirstMatch(routes, verb, segments, from + 1)
  }

  // The methods of the routes whose pattern matches the path, each once.
  function AllowedMethods<State>(routes: seq<Route<State>>, segments: seq<string>): (allowed: seq<Method>)
    ensures forall verb <- allowed :: exists i | 0 <= i < |routes| :: Accepts(routes[i], verb, segments)
    ensures |allowed| == 0 ==> forall i | 0 <= i < |routes| :: Match(routes[i].pattern, segments).None?
  {
    if |routes| == 0 then []
    else
      var rest := AllowedMethods(routes[1..], segments);
      assert forall verb <- rest :: exists i | 0 <= i < |routes[1..]| ::
          Accepts(routes[1..][i], verb, segments) && routes[1..][i] == routes[i + 1];
      assert forall i | 1 <= i < |routes| :: routes[i] == routes[1..][i - 1];
      if Match(routes[0].pattern, segments).Some? then
        assert Accepts(routes[0], routes[0].verb, segments);
        if routes[0].verb in rest then rest else [routes[0].verb] + rest
      else rest
  }

  // AllowedMethods, with HEAD wherever GET is: see Resolve.
  function WithHead(allowed: seq<Method>): (r: seq<Method>)
    ensures |r| == 0 <==> |allowed| == 0
    ensures forall verb <- r :: verb in allowed || (verb == HEAD && GET in allowed)
  {
    if GET in allowed && HEAD !in allowed then allowed + [HEAD] else allowed
  }

  datatype Resolution =
    // Route `index` handles the request, with these parameters.
    | Found(index: nat, parameters: Parameters)
    // The path exists, but not with this method.
    | MethodNotAllowed(allowed: seq<Method>)
    | NotFound
    // The path is not valid percent-encoded UTF-8.
    | BadPath

  // Decides what happens to a request. The first route that accepts it wins. A HEAD request that no
  // route accepts goes to the first GET route that would: the server sends its response without the body.
  function Resolve<State>(routes: seq<Route<State>>, request: Request): (r: Resolution)
    ensures r.Found? ==> r.index < |routes|
  {
    match request.Segments()
    case Failure(_) => BadPath
    case Success(segments) =>
      match FirstMatch(routes, request.verb, segments)
      case Some(index) => Found(index, Match(routes[index].pattern, segments).value)
      case None =>
        var asGet := if request.verb == HEAD then FirstMatch(routes, GET, segments) else None;
        if asGet.Some? then Found(asGet.value, Match(routes[asGet.value].pattern, segments).value) else
        var allowed := WithHead(AllowedMethods(routes, segments));
        if |allowed| == 0 then NotFound else MethodNotAllowed(allowed)
  }

  // Handles one request. Total: every request gets a response.
  function Dispatch<State>(routes: seq<Route<State>>, state: State, request: Request): (State, Response) {
    match Resolve(routes, request)
    case Found(index, parameters) => routes[index].handler(state, request, parameters)
    case MethodNotAllowed(allowed) => (state, MethodNotAllowedResponse(allowed))
    case NotFound => (state, NotFoundResponse())
    case BadPath => (state, BadRequestResponse("Malformed path"))
  }

  // Handles requests one after another. Plus.Http.Server.Serve behaves like this on some order of
  // the requests it gets, although it handles them in parallel.
  function Run<State>(routes: seq<Route<State>>, state: State, requests: seq<Request>): (r: (State, seq<Response>))
    ensures |r.1| == |requests|
  {
    if |requests| == 0 then (state, [])
    else
      var (next, response) := Dispatch(routes, state, requests[0]);
      var (final, responses) := Run(routes, next, requests[1..]);
      (final, [response] + responses)
  }

  // ---------------------------------------------------------------- lemmas

  // Parameters that agree with `smaller` on all its names fill a pattern the same way.
  lemma FillWithMore(pattern: Pattern, smaller: Parameters, larger: Parameters)
    requires Fill(pattern, smaller).Some?
    requires forall name <- smaller :: name in larger && larger[name] == smaller[name]
    ensures Fill(pattern, larger) == Fill(pattern, smaller)
  {
    if |pattern| > 0 {
      FillWithMore(pattern[1..], smaller, larger);
    }
  }

  // What Match captured rebuilds exactly the path that was matched.
  lemma FillOfMatch(pattern: Pattern, segments: seq<string>)
    requires Match(pattern, segments).Some?
    ensures Fill(pattern, Match(pattern, segments).value) == Some(segments)
  {
    if |pattern| > 0 {
      var rest := Match(pattern[1..], segments[1..]).value;
      var all := Match(pattern, segments).value;
      FillOfMatch(pattern[1..], segments[1..]);
      FillWithMore(pattern[1..], rest, all);
      assert [segments[0]] + segments[1..] == segments;
    }
  }

  // A found route has the request's method, or is a GET route for a HEAD request that no route accepts.
  // Its pattern matches the path, the parameters are the ones the match captured, and no earlier
  // route accepts the request.
  lemma ResolveFound<State>(routes: seq<Route<State>>, request: Request)
    requires Resolve(routes, request).Found?
    ensures request.Segments().Success?
    ensures var r := Resolve(routes, request);
            var segments := request.Segments().value;
            && (|| routes[r.index].verb == request.verb
                || (&& request.verb == HEAD && routes[r.index].verb == GET
                    && forall j | 0 <= j < |routes| :: !Accepts(routes[j], HEAD, segments)))
            && Match(routes[r.index].pattern, segments) == Some(r.parameters)
            && forall j | 0 <= j < r.index ::
                 !Accepts(routes[j], request.verb, segments) && !Accepts(routes[j], routes[r.index].verb, segments)
  {}

  // NotFound means that no route has a pattern for this path, whatever the method.
  lemma ResolveNotFound<State>(routes: seq<Route<State>>, request: Request)
    requires Resolve(routes, request).NotFound?
    ensures request.Segments().Success?
    ensures forall i | 0 <= i < |routes| :: Match(routes[i].pattern, request.Segments().value).None?
  {}

  // MethodNotAllowed lists only methods that some route accepts for this path (HEAD counts as accepted
  // where GET is), never the request's own.
  lemma ResolveMethodNotAllowed<State>(routes: seq<Route<State>>, request: Request)
    requires Resolve(routes, request).MethodNotAllowed?
    ensures request.Segments().Success?
    ensures var allowed := Resolve(routes, request).allowed;
            && |allowed| > 0
            && request.verb !in allowed
            && forall verb <- allowed ::
                 exists i | 0 <= i < |routes| ::
                   || Accepts(routes[i], verb, request.Segments().value)
                   || (verb == HEAD && Accepts(routes[i], GET, request.Segments().value))
  {
    var segments := request.Segments().value;
    var listed := AllowedMethods(routes, segments);
    if request.verb in listed {
      var i :| 0 <= i < |routes| && Accepts(routes[i], request.verb, segments);
      assert false;
    }
    if request.verb == HEAD && GET in listed {
      var i :| 0 <= i < |routes| && Accepts(routes[i], GET, segments);
      assert false;
    }
  }

  // A request that no route handles leaves the state alone and gets 400, 404 or 405.
  lemma UnroutedRequests<State>(routes: seq<Route<State>>, state: State, request: Request)
    requires !Resolve(routes, request).Found?
    ensures Dispatch(routes, state, request).0 == state
    ensures Dispatch(routes, state, request).1.status in {400, 404, 405}
  {}

  // Every handler keeps `holds`, in every state that satisfies it.
  ghost predicate Preserves<State(!new)>(routes: seq<Route<State>>, holds: State -> bool) {
    forall i, state: State, request: Request, parameters: Parameters | 0 <= i < |routes| && holds(state) ::
      holds(routes[i].handler(state, request, parameters).0)
  }

  // Every handler answers with a status from `statuses`.
  ghost predicate AnswersWith<State(!new)>(routes: seq<Route<State>>, statuses: set<nat>) {
    forall i, state: State, request: Request, parameters: Parameters | 0 <= i < |routes| ::
      routes[i].handler(state, request, parameters).1.status in statuses
  }

  // If every handler keeps a property of the state, so does the router.
  lemma DispatchPreserves<State(!new)>(routes: seq<Route<State>>, holds: State -> bool, state: State, request: Request)
    requires Preserves(routes, holds) && holds(state)
    ensures holds(Dispatch(routes, state, request).0)
  {}

  // ... and so does any sequence of requests.
  lemma RunPreserves<State(!new)>(routes: seq<Route<State>>, holds: State -> bool, state: State, requests: seq<Request>)
    requires Preserves(routes, holds) && holds(state)
    ensures holds(Run(routes, state, requests).0)
  {
    if |requests| > 0 {
      DispatchPreserves(routes, holds, state, requests[0]);
      RunPreserves(routes, holds, Dispatch(routes, state, requests[0]).0, requests[1..]);
    }
  }

  // Running two groups of requests is running the first, then the second from the state it leaves.
  lemma RunOfConcat<State>(routes: seq<Route<State>>, state: State, first: seq<Request>, second: seq<Request>)
    ensures var (middle, firstResponses) := Run(routes, state, first);
            var (final, secondResponses) := Run(routes, middle, second);
            Run(routes, state, first + second) == (final, firstResponses + secondResponses)
  {
    var (middle, firstResponses) := Run(routes, state, first);
    var secondResponses := Run(routes, middle, second).1;
    if |first| == 0 {
      assert first + second == second;
      assert firstResponses + secondResponses == secondResponses;
    } else {
      assert (first + second)[1..] == first[1..] + second;
      var (next, response) := Dispatch(routes, state, first[0]);
      RunOfConcat(routes, next, first[1..], second);
      var rest := Run(routes, next, first[1..]).1;
      assert ([response] + rest) + secondResponses == [response] + (rest + secondResponses);
    }
  }

  // A request that does not change the state it finds can be handled beside the others: leaving it
  // out changes neither the final state nor any other response. This is why the server can answer
  // such requests in parallel, from whatever state is current when they are handled.
  lemma RunWithoutReader<State>(
    routes: seq<Route<State>>, state: State, before: seq<Request>, reader: Request, after: seq<Request>)
    requires var middle := Run(routes, state, before).0; Dispatch(routes, middle, reader).0 == middle
    ensures var (middle, beforeResponses) := Run(routes, state, before);
            var (final, afterResponses) := Run(routes, middle, after);
            && Run(routes, state, before + after) == (final, beforeResponses + afterResponses)
            && Run(routes, state, before + [reader] + after)
               == (final, beforeResponses + [Dispatch(routes, middle, reader).1] + afterResponses)
  {
    var (middle, beforeResponses) := Run(routes, state, before);
    var afterResponses := Run(routes, middle, after).1;
    var response := Dispatch(routes, middle, reader).1;
    RunOfConcat(routes, state, before, after);
    assert before + [reader] + after == before + ([reader] + after);
    RunOfConcat(routes, state, before, [reader] + after);
    assert ([reader] + after)[1..] == after;
    assert beforeResponses + ([response] + afterResponses) == beforeResponses + [response] + afterResponses;
  }

  // The router only adds 400, 404 and 405 to the statuses the handlers can produce.
  lemma DispatchAnswersWith<State(!new)>(routes: seq<Route<State>>, statuses: set<nat>, state: State, request: Request)
    requires AnswersWith(routes, statuses)
    ensures Dispatch(routes, state, request).1.status in statuses + {400, 404, 405}
  {}
}
