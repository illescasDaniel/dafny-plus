// http-notes: a small JSON API over HTTP, written as a pure state machine.
//   http-notes [PORT [CERTIFICATE KEY]]
// listens on 127.0.0.1, port 8080 by default; over HTTPS when given a certificate and its key (PEM files).
//
//   GET    /notes                all notes
//   POST   /notes                create a note from the request body (UTF-8 text) -> 201
//   GET    /notes/{id}           one note
//   PUT    /notes/{id}           replace its text
//   DELETE /notes/{id}           remove it -> 204
//
// Everything except Main is pure and verified: the handlers keep the store valid, only answer
// with the statuses listed in Statuses, and a created note can be read back.
module HttpNotes {
  import opened Plus.Http.Message
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Console
  import Plus.Env
  import Plus.Parse
  import Plus.Utf8
  import Std.Strings
  import opened Std.Wrappers

  // ---------------------------------------------------------------- state

  datatype Store = Store(notes: map<nat, string>, nextId: nat)

  // Ids are never reused: every stored id is below the next one to hand out.
  predicate Valid(store: Store) {
    forall id <- store.notes :: id < store.nextId
  }

  const Empty := Store(map[], 1)

  // ---------------------------------------------------------------- JSON output

  function HexDigit(n: nat): char
    requires n < 16
  {
    if n < 10 then ('0' as int + n) as char else ('a' as int + n - 10) as char
  }

  function EscapeChar(c: char): string {
    if c == '"' then "\\\""
    else if c == '\\' then "\\\\"
    else if c == '\n' then "\\n"
    else if c == '\r' then "\\r"
    else if c == '\t' then "\\t"
    else if c as int < 0x20 then "\\u00" + [HexDigit(c as int / 16), HexDigit(c as int % 16)]
    else [c]
  }

  function Escape(s: string): string {
    if |s| == 0 then "" else EscapeChar(s[0]) + Escape(s[1..])
  }

  function NoteJson(id: nat, text: string): string {
    "{\"id\":" + Strings.OfNat(id) + ",\"text\":\"" + Escape(text) + "\"}"
  }

  // The notes with an id below `limit`, in id order, separated by commas.
  function NotesJson(notes: map<nat, string>, limit: nat): string {
    if limit == 0 then ""
    else
      var before := NotesJson(notes, limit - 1);
      var id := limit - 1;
      if id in notes then (if before == "" then "" else before + ",") + NoteJson(id, notes[id]) else before
  }

  // ---------------------------------------------------------------- handlers

  const Statuses: set<nat> := {200, 201, 204, 400, 404}

  // What a handler promises: a valid store stays valid, and the status is one of Statuses.
  predicate Good(before: Store, result: (Store, Response)) {
    (Valid(before) ==> Valid(result.0)) && result.1.status in Statuses
  }

  function NoteId(parameters: Router.Parameters): Option<nat> {
    if "id" in parameters then Parse.Nat(parameters["id"]).ToOption() else None
  }

  function List(store: Store, request: Request, parameters: Router.Parameters): (r: (Store, Response))
    ensures Good(store, r) && r.0 == store
  {
    (store, JsonResponse(200, "[" + NotesJson(store.notes, store.nextId) + "]\n"))
  }

  function Create(store: Store, request: Request, parameters: Router.Parameters): (r: (Store, Response))
    ensures Good(store, r)
    ensures request.BodyText().Success? ==>
              r.1.status == 201 && r.0 == Store(store.notes[store.nextId := request.BodyText().value], store.nextId + 1)
  {
    match request.BodyText()
    case Failure(_) => (store, BadRequestResponse("The body must be UTF-8 text"))
    case Success(text) =>
      var id := store.nextId;
      (Store(store.notes[id := text], id + 1),
       JsonResponse(201, NoteJson(id, text) + "\n").WithHeader("Location", "/notes/" + Strings.OfNat(id)))
  }

  function Read(store: Store, request: Request, parameters: Router.Parameters): (r: (Store, Response))
    ensures Good(store, r) && r.0 == store
    ensures NoteId(parameters).Some? && NoteId(parameters).value in store.notes ==>
              r.1 == JsonResponse(200, NoteJson(NoteId(parameters).value, store.notes[NoteId(parameters).value]) + "\n")
  {
    match NoteId(parameters)
    case None => (store, BadRequestResponse("The note id must be a number"))
    case Some(id) =>
      if id in store.notes then (store, JsonResponse(200, NoteJson(id, store.notes[id]) + "\n"))
      else (store, NotFoundResponse())
  }

  function Replace(store: Store, request: Request, parameters: Router.Parameters): (r: (Store, Response))
    ensures Good(store, r)
  {
    match (NoteId(parameters), request.BodyText())
    case (None, _) => (store, BadRequestResponse("The note id must be a number"))
    case (_, Failure(_)) => (store, BadRequestResponse("The body must be UTF-8 text"))
    case (Some(id), Success(text)) =>
      if id in store.notes then (store.(notes := store.notes[id := text]), JsonResponse(200, NoteJson(id, text) + "\n"))
      else (store, NotFoundResponse())
  }

  function Remove(store: Store, request: Request, parameters: Router.Parameters): (r: (Store, Response))
    ensures Good(store, r)
    ensures NoteId(parameters).Some? ==> NoteId(parameters).value !in r.0.notes
  {
    match NoteId(parameters)
    case None => (store, BadRequestResponse("The note id must be a number"))
    case Some(id) =>
      if id in store.notes then (store.(notes := store.notes - {id}), EmptyResponse(204))
      else (store, NotFoundResponse())
  }

  // The API, as data.
  function Api(): seq<Router.Route<Store>> {
    [ Router.Route(GET,    Router.P("/notes"),      List),
      Router.Route(POST,   Router.P("/notes"),      Create),
      Router.Route(GET,    Router.P("/notes/{id}"), Read),
      Router.Route(PUT,    Router.P("/notes/{id}"), Replace),
      Router.Route(DELETE, Router.P("/notes/{id}"), Remove) ]
  }

  // ---------------------------------------------------------------- what is proved about the API

  lemma ApiIsGood()
    ensures Router.Preserves(Api(), Valid)
    ensures Router.AnswersWith(Api(), Statuses)
  {
    var api := Api();
    forall i, store: Store, request: Request, parameters: Router.Parameters | 0 <= i < |api|
      ensures Good(store, api[i].handler(store, request, parameters))
    {
      if i == 0 { assert api[i].handler == List; }
      else if i == 1 { assert api[i].handler == Create; }
      else if i == 2 { assert api[i].handler == Read; }
      else if i == 3 { assert api[i].handler == Replace; }
      else { assert api[i].handler == Remove; }
    }
  }

  // Whatever requests arrive, in whatever order, the store stays valid...
  lemma StoreStaysValid(requests: seq<Request>)
    ensures Valid(Router.Run(Api(), Empty, requests).0)
  {
    ApiIsGood();
    Router.RunPreserves(Api(), Valid, Empty, requests);
  }

  // ... and every response has one of these statuses.
  lemma OnlyTheseStatuses(store: Store, request: Request)
    ensures Router.Dispatch(Api(), store, request).1.status in Statuses + {405}
  {
    ApiIsGood();
    Router.DispatchAnswersWith(Api(), Statuses, store, request);
  }

  // ---------------------------------------------------------------- shell

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var port := if |arguments| == 0 then Success(8080) else Parse.Nat(arguments[0]);
    if port.Failure? || |arguments| == 2 || |arguments| > 3 {
      var _ := Console.WriteErrorLine("usage: http-notes [PORT [CERTIFICATE KEY]]");
      Env.Exit(64);
    }
    var secure := |arguments| == 3;
    var config := Server.Local(port.value);
    if secure {
      config := config.(security := Server.Tls(arguments[1], arguments[2]));
    }
    var _ := Console.WriteErrorLine(
      "http-notes: " + (if secure then "https" else "http") + "://127.0.0.1:" + Strings.OfNat(port.value) + "/notes");
    var failure := Server.Serve(config, Api(), Empty);   // the only effect; returns on failure
    var reason := match failure
      case AddressInUse => "the port is in use"
      case PermissionDenied => "permission denied"
      case InvalidAddress => "not a usable port"
      case InvalidCertificate(message) => "certificate or key: " + message
      case Other(message) => message
      case _ => "the listener stopped";
    var _ := Console.WriteErrorLine("http-notes: " + reason);
    Env.Exit(1);
  }
}
