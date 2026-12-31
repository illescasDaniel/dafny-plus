// Plus.Web: a web service from functions. An endpoint is a path, what to read from the request, and a function of your own
// that gets it, typed and checked. The function returns a Plan (see Plus.Plans): what to do with the database, as a value.
//
//   function Notes(): Endpoints {
//     [Get("/notes", QueryOr("limit", NatsBetween(1, 100), 20).To(Newest)).Returns(ListOf(NoteSchema())),
//      Post("/notes", Body(NewNote()).To(Add)).Creates(NoteSchema(), (note: Note) => "/notes/" + Format.Nat(note.id)),
//      Delete("/notes/{id}", Path("id", Ids()).To(Remove)).ReturnsNothing()]
//   }
//
//   method Main() decreases * {
//     var db := Sqlite.Open("notes.db");
//     StartWith(App("Notes", "1.0", Notes(), migrations := Migrations()), db);
//   }
//
// That is a whole server: with checks of everything that comes in, errors as problem details, OpenAPI documentation at
// /docs, tools for language models at /mcp, a log, and one transaction for each request that changes something.
module Plus.Web {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Http.Message
  import opened Plans
  import Middleware = Http.Middleware
  import Compression = Http.Compression
  import Handling = Http.Handling
  import Origins = Http.Origins
  import RateLimit = Http.RateLimit
  import Router = Http.Router
  import Server = Http.Server
  import WebSocket = Http.WebSocket
  import S = Schema
  import Clock
  import Console
  import Db
  import Env
  import Format
  import Log
  import Mcp
  import Parse
  import Rest
  import RestServer
  import Text
  import Utf8

  // ---------------------------------------------------------------- endpoints

  type Endpoints = seq<Rest.Endpoint<Plan<Response>>>

  // A path with a function behind it. What it answers with is still to be said, with one of the functions in here; that
  // also documents it, so the documentation cannot say anything else.
  datatype Route<!T> = Route(verb: Method, path: string, input: Rest.Input<Plan<T>>)
  {
    // What the function returns, as JSON.
    // `headers` adds some: Returns(NoteSchema(), headers := (note: Note) => [("ETag", TagOf(note))]).
    function Returns(schema: S.Schema<T>, status: nat := 200, description: string := "", headers: T -> Headers := (_: T) => [])
      : Rest.Endpoint<Plan<Response>>
    {
      Answered((x: T) => var response := Rest.Reply(status, schema, x); response.(headers := response.headers + headers(x)))
        .Answers(status, schema, description)
    }

    // 201, with the new thing, and the path where it is from now on. A path without a / at the start goes on from the path
    // of the request: 12 is /tasks/7/files/12 after a POST to /tasks/7/files.
    function Creates(schema: S.Schema<T>, location: T -> string, description: string := ""): Rest.Endpoint<Plan<Response>> {
      Answered((x: T) => Rest.Created(location(x), schema, x)).Answers(201, schema, description)
    }

    // 204, for what is done and has nothing to tell.
    function ReturnsNothing(description: string := ""): Rest.Endpoint<Plan<Response>> {
      Answered((_: T) => Rest.NoContent()).AnswersOnly(204, description)
    }

    // A response of your own: a page, a file, a cookie. It gets this status, and this Content-Type unless it is "".
    function Responds(status: nat, contentType: string, make: T -> Response, description: string := "")
      : Rest.Endpoint<Plan<Response>>
    {
      var endpoint := Answered((x: T) =>
        var response := make(x).(status := status);
        if contentType == "" then response else response.WithHeader("Content-Type", contentType));
      if contentType == "" then endpoint.AnswersOnly(status, description)
      else endpoint.AnswersWith(status, contentType, description)
    }

    function Answered(make: T -> Response): Rest.Endpoint<Plan<Response>> {
      Rest.At(verb, path, Rest.Map(input, (plan: Plan<T>) => plan.Map(make)))
    }
  }

  function Get<T>(path: string, input: Rest.Input<Plan<T>>): Route<T> { Route(GET, path, input) }
  function Post<T>(path: string, input: Rest.Input<Plan<T>>): Route<T> { Route(POST, path, input) }
  function Put<T>(path: string, input: Rest.Input<Plan<T>>): Route<T> { Route(PUT, path, input) }
  function Patch<T>(path: string, input: Rest.Input<Plan<T>>): Route<T> { Route(PATCH, path, input) }
  function Delete<T>(path: string, input: Rest.Input<Plan<T>>): Route<T> { Route(DELETE, path, input) }

  // An endpoint that reads nothing from the request has Rest.NoInput(plan).

  // For a function that needs no database: Get("/split", Pure(Query("cents", Nats()).And(...).To(Split))).
  function Pure<T>(input: Rest.Input<T>): Rest.Input<Plan<T>> { Rest.Map(input, (x: T) => Done(x)) }

  // ---------------------------------------------------------------- apps

  // `login`: whose token this is, or None. The answer is what the input Rest.Me reads. Tokens come in the Authorization
  //   header, or in a cookie with the name `cookie`; Plus.Logins has both for a database.
  // `origins`: pages of other sites that may use the cookie. `instructions`: for language models, what this service is for.
  // `feed`: a WebSocket that tells people what plans Tell them. `client`: who counts as one for .Limited(...), see Plus.Rest.Api.
  // `log`: for a line about each request, and what goes wrong in the database; without one, these are plain lines on standard error.
  datatype App = App(
    title: string,
    version: string,
    endpoints: Endpoints,
    migrations: seq<Db.Migration> := [],
    login: Option<string -> Plan<Option<string>>> := None,
    cookie: Option<string> := None,
    origins: seq<string> := [],
    instructions: string := "",
    feed: Option<Feed> := None,
    client: Request -> string := RateLimit.ClientOf,
    log: Option<Log.Log> := None)
  {
    function Api(): Rest.Api<Plan<Response>> { Rest.Api(title, version, endpoints, cookie, origins, client) }
  }

  // At `path`. Everybody hears the news with topic "", and with users also those whose topic is their own name.
  // `hello` is sent when a connection is ready: once it has arrived, nothing is missed any more.
  // Every `checkSeconds` a connection has to be logged in still, or it ends with code 3000; 0 is never.
  datatype Feed = Feed(path: string, hello: string := "", checkSeconds: nat := 30)

  // The answer when a plan stops. The words of the plan are for whoever asked; what went wrong in the database is for the log.
  function ResponseTo(reason: Reason): Response {
    match reason
    case Missing(message) => Rest.ProblemResponse(404, message)
    case Taken(message) => Rest.ProblemResponse(409, message)
    case Forbidden(message) => Rest.ProblemResponse(403, message)
    case Unauthorized(message) => Rest.UnauthorizedResponse(message)
    case NotValid(message) => Rest.ProblemResponse(422, message)
    case Refused(status, message) => Rest.ProblemResponse(status, message)
    case Broken(error) =>
      match error
      case Duplicate(_) => Rest.ProblemResponse(409, "This is there already.")
      case BrokenReference(_) => Rest.ProblemResponse(409, "This belongs to something that is not there, or something else needs it.")
      case OutOfRange(_) => Rest.ProblemResponse(422, "A number is too large.")
      case NotAccepted(_) => Rest.ProblemResponse(422, "The database cannot keep this.")
      case Conflict(_) | Timeout(_) | NoConnection(_) | Closed => Rest.ProblemResponse(503, "Please try again later.")
      case _ => Rest.ProblemResponse(500, "Something went wrong here.")
  }

  // Does somebody have to look at it? Only what is there already is usual.
  predicate IsForTheLog(reason: Reason) { reason.Broken? && !reason.error.Duplicate? }

  // See Creates.
  function Placed(response: Response, path: string): Response {
    match response.Header("Location")
    case Some(place) =>
      if response.status != 201 || place == "" || place[0] == '/' || Text.Contains(place, "://") then response
      else response.WithHeader("Location", (if path != "" && path[|path| - 1] == '/' then path else path + "/") + place)
    case None => response
  }

  // ---------------------------------------------------------------- a site: an app that runs

  // Performs plans. A GET only looks, without a transaction, unless it turns out to change something.
  class Service extends RestServer.UserService<Plan<Response>, string> {
    const app: App
    const db: Option<Db.Database>
    const rooms: WebSocket.Rooms

    constructor (app: App, db: Option<Db.Database>, rooms: WebSocket.Rooms) {
      this.app, this.db, this.rooms := app, db, rooms;
    }

    ghost predicate Accepts(plan: Plan<Response>, user: Option<string>)
      decreases plan
    {
      true
    }

    method Identify(token: string) returns (r: Result<string, Response>)
      decreases *
    {
      r := WhoseIs(token, true);
    }

    // Without `using`, the login only gets looked at: nobody did anything with it, so nothing is written down about it.
    method WhoseIs(token: string, using: bool) returns (r: Result<string, Response>)
      decreases *
    {
      if app.login.None? { return Failure(Rest.UnauthorizedResponse("Nobody can log in here.")); }
      var found := Do(app.login.value(token), true, "login", using);
      return match found
        case Success(Some(user)) => Success(user)
        case Success(None) => Failure(Rest.UnauthorizedResponse("This token is not known."))
        case Failure(response) => Failure(response);
    }

    method Handle(plan: Plan<Response>, user: Option<string>, request: Request) returns (response: Response)
      requires Accepts(plan, user)
      decreases *
    {
      var done := Do(plan, Origins.IsReading(request.verb), MethodName(request.verb) + " " + request.path);
      return match done case Success(response) => Placed(response, request.path) case Failure(response) => response;
    }

    // Performs the plan, tells its news, and writes to the log what the client should not know.
    // `what`: for the log.
    method Do<T>(plan: Plan<T>, looking: bool, what: string, keeping: bool := true) returns (r: Result<T, Response>)
      decreases *
    {
      var done, news := PerformWith(db, plan, looking, keeping := keeping);
      for i := 0 to |news| {
        rooms.Send(WebSocket.Text(news[i].message), news[i].topic);
      }
      match done
      case Success(x) => return Success(x);
      case Failure(reason) =>
        var response := Explain(reason, what);
        return Failure(response);
    }

    // The client gets to know what kind of problem it is, and the log the rest.
    method Explain(reason: Reason, what: string) returns (response: Response) {
      if IsForTheLog(reason) {
        if app.log.Some? { app.log.value.Error(what, [Log.Text("why", Db.Describe(reason.error))]); }
        else { var _ := Console.WriteErrorLine(Text.Printable(app.title + ": " + what + ": " + Db.Describe(reason.error))); }
      }
      return ResponseTo(reason);
    }
  }

  // `text` is the body; empty when it is not text.
  datatype Answer = Answer(status: nat, text: string, response: Response)
  {
    function Header(name: string): Option<string> { response.Header(name) }

    // The value of a cookie that this answer sets.
    function Cookie(name: string): Option<string> { CookieIn(HeaderValues(response.headers, "Set-Cookie"), name) }
  }

  function CookieIn(cookies: seq<string>, name: string): Option<string> {
    if cookies == [] then None
    else
      var start := name + "=";
      if start <= cookies[0] then Some(Text.Split(cookies[0][|start|..], ';')[0]) else CookieIn(cookies[1..], name)
  }

  // Answers the endpoints, the documentation and /mcp. A Server.Handler like any other: a test can call Handle directly.
  class Site extends Server.Handler {
    const app: App
    const service: Service
    const next: Server.Handler

    constructor (app: App, service: Service, next: Server.Handler) { this.app, this.service, this.next := app, service, next; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      response := next.Handle(request);
    }

    // For tests: what a client gets. `target` is a path, with a query if there is one: Ask(GET, "/notes?limit=3"). A `json` body is
    // sent as application/json, a `token` in the Authorization header.
    method Ask(verb: Method, target: string, json: string := "", token: string := "", headers: Headers := []) returns (answer: Answer)
      decreases *
    {
      var mark := Text.IndexOf(target, '?');
      var (path, query) := if mark.Some? then (target[..mark.value], target[mark.value + 1..]) else (target, "");
      var all := headers + (if json == "" then [] else [("Content-Type", "application/json")])
        + (if token == "" then [] else [("Authorization", "Bearer " + token)]);
      var response := Handle(Request(verb, path, query, all, Utf8.Encode(json)));
      return Answer(response.status, response.BodyText().GetOr(""), response);
    }

    // Who sends this request, by the same rules as for endpoints: for live handlers of your own. When you ask again later about a
    // connection that is still open, say `using := false`: that it is open does not keep a login alive.
    method Who(request: Request, using: bool := true) returns (r: Result<string, Response>)
      decreases *
    {
      var token :- Rest.TokenOf(request, app.cookie, app.origins);
      r := service.WhoseIs(token, using);
    }
  }

  // An app with its database, which gets the migrations that it has not seen yet. What is wrong with it comes back as text.
  // `isQuiet`: nothing is said about the migrations, for tests, where every database is a new one.
  method NewSite(app: App, db: Option<Db.Database> := None, isQuiet: bool := false) returns (r: Result<Site, string>)
    decreases *
  {
    for i := 0 to |app.endpoints| {
      if app.login.None? && app.endpoints[i].needsToken {
        return Failure(app.endpoints[i].path + " needs a user, and there is no login");
      }
    }
    if app.migrations != [] {
      if db.None? { return Failure("there are migrations, and no database"); }
      var migrated := Db.Migrate(db.value, app.migrations);
      if migrated.Failure? { return Failure("database: " + Db.Describe(migrated.error)); }
      for i := 0 to |migrated.value| {
        if isQuiet { break; }
        var _ := Console.WriteErrorLine(app.title + ": migration \"" + migrated.value[i] + "\" done");
      }
    }
    var rooms := WebSocket.NewRooms();
    var service := new Service(app, db, rooms);
    var api := RestServer.NewWithUsers(app.Api(), service, Some((user: string) => user));
    if api.Failure? { return Failure(if api.error == [] then "wrong API" else Rest.DescribeMistake(api.error[0])); }
    var tools := Mcp.New(api.value, app.instructions);
    if tools.Failure? { return Failure(if tools.error == [] then "wrong tools" else Mcp.DescribeMistake(tools.error[0])); }
    var site := new Site(app, service, tools.value);
    return Success(site);
  }

  class FeedHandler extends Server.SocketHandler {
    const site: Site
    const feed: Feed
    constructor (site: Site, feed: Feed) { this.site, this.feed := site, feed; }

    method Topic(request: Request, using: bool) returns (r: Result<string, Response>)
      decreases *
    {
      if site.app.login.None? { return Success(""); }
      r := site.Who(request, using);
    }

    method Refuse(request: Request, parameters: Router.Parameters) returns (refusal: Option<Response>)
      decreases *
    {
      var topic := Topic(request, true);
      return if topic.Failure? then Some(topic.error) else None;
    }

    method Handle(request: Request, parameters: Router.Parameters, socket: WebSocket.Socket)
      decreases *
    {
      var topic := Topic(request, true);
      if topic.Failure? { return; }
      var topics := if topic.value == "" then [""] else [topic.value, ""];
      for i := 0 to |topics| { site.service.rooms.Join(socket, topics[i]); }
      if feed.hello != "" { var _ := socket.Send(WebSocket.Text(feed.hello)); }
      var received: Result<WebSocket.Frame, WebSocket.Error> := Success(WebSocket.Text(""));
      var asked := Clock.Monotonic();
      // What the other side says does not matter, only that it is there, and still logged in.
      while received.Success? || received.error.Timeout?
        decreases *
      {
        received := socket.Receive(feed.checkSeconds * 1000);
        var now := Clock.Monotonic();
        if feed.checkSeconds > 0 && Clock.MillisecondsBetween(asked, now) >= feed.checkSeconds * 1000 {
          asked := now;
          var again := Topic(request, false);
          // While the database does not answer, nobody is sent away.
          if if again.Success? then again != topic else again.error.status < 500 {
            socket.Close(3000, "not logged in any more");
            break;
          }
        }
      }
      for i := 0 to |topics| { site.service.rooms.Leave(socket, topics[i]); }
    }
  }

  // ---------------------------------------------------------------- serving

  // The environment variable PORT goes before `config.port`, and the names in HOST_NAMES (with commas) come to `hosts`.
  // `hosts`: names of this server besides localhost, such as notes.example.com. They only matter without a login: whoever
  //   reaches such a server can do everything, so no page may reach it under a name of its own (see Middleware.OnlyHosts).
  // `cors`: for pages of other sites. `compressed`: smaller responses. `live`: your own streams and WebSockets.
  datatype Options = Options(
    config: Server.Config := Server.Local(8080),
    hosts: seq<string> := [],
    cors: Option<Middleware.CorsPolicy> := None,
    compressed: bool := false,
    logged: bool := true,
    live: seq<Server.Live> := [])

  // Serves until the process is asked to end. `next` can be the site itself, or a handler of your own around it.
  method Serve(site: Site, next: Handling.Handler, options: Options := Options()) returns (r: Result<(), string>)
    decreases *
  {
    var portText := Env.Get("PORT");
    var port := options.config.port;
    if portText.Some? && portText.value != "" {
      var read := Parse.Nat(portText.value);
      if read.Failure? || !(1 <= read.value <= 65535) { return Failure("PORT is not a number from 1 to 65535"); }
      port := read.value;
    }
    var live := options.live;
    if site.app.feed.Some? {
      var feed: Server.SocketHandler := new FeedHandler(site, site.app.feed.value);
      if options.logged { feed := new Middleware.LoggedSocket(feed, site.app.log); }
      live := live + [Server.Sockets(site.app.feed.value.path, feed, site.app.origins)];
    }
    var handler: Handling.Handler := next;
    if site.app.login.None? {
      var names := Env.Get("HOST_NAMES");
      var hosts := Middleware.LocalHosts(port) + options.hosts + Trimmed(Text.Split(names.GetOr(""), ','));
      handler := new Middleware.Checked(Middleware.OnlyHosts(hosts), handler);
      var all := live;
      live := [];
      for i := 0 to |all| {
        var checked := Middleware.CheckedLive(Middleware.OnlyHosts(hosts), all[i]);
        live := live + [checked];
      }
    }
    if options.cors.Some? { handler := new Middleware.Cors(options.cors.value, handler); }
    if options.compressed { handler := new Compression.Compressed(handler); }
    if options.logged { handler := new Middleware.Logged(handler, site.app.log); }
    var listening := Server.ListenWith(options.config.(port := port), live);
    if listening.Failure? {
      return Failure(match listening.error
        case AddressInUse => "port " + Format.Nat(port) + " is in use"
        case PermissionDenied => "no permission for port " + Format.Nat(port)
        case InvalidAddress => "not a usable address: " + options.config.host + ", port " + Format.Nat(port)
        case InvalidCertificate(message) => "certificate: " + message
        case Other(message) => message
        case _ => "the server does not start");
    }
    var scheme := if options.config.security.Plain? then "http" else "https";
    var _ := Console.WriteErrorLine(site.app.title + ": " + scheme + "://localhost:" + Format.Nat(port) + "/docs");
    var stopped := Server.RunHandlerOn(listening.value, handler, options.config.handlerThreads);
    return match stopped
      case Stopped => Success(())
      case Other(message) => Failure(message)
      case _ => Failure("the server stopped");
  }

  function Trimmed(names: seq<string>): seq<string> {
    if names == [] then []
    else (if Text.Trim(names[0]) == "" then [] else [Text.Trim(names[0])]) + Trimmed(names[1..])
  }

  // All of a Main, for an app without a database. When it cannot start, it says why, and the program ends with 1.
  method Start(app: App, options: Options := Options())
    decreases *
  {
    var site := NewSite(app);
    var ended := RunSite(site, options);
    EndWith(app, ended);
  }

  // The same with a database: StartWith(app, db), after `var db := Sqlite.Open("notes.db")`.
  method StartWith(app: App, db: Result<Db.Database, Db.Error>, options: Options := Options())
    decreases *
  {
    if db.Failure? {
      EndWith(app, Failure("database: " + Db.Describe(db.error)));
      return;
    }
    var site := NewSite(app, Some(db.value));
    var ended := RunSite(site, options);
    db.value.Close();
    EndWith(app, ended);
  }

  method RunSite(site: Result<Site, string>, options: Options) returns (ended: Result<(), string>)
    decreases *
  {
    if site.Failure? { return Failure(site.error); }
    ended := Serve(site.value, site.value, options);
  }

  // Ends the program with 1 when something went wrong.
  method EndWith(app: App, ended: Result<(), string>) {
    if ended.Failure? {
      var _ := Console.WriteErrorLine(app.title + ": " + ended.error);
      Env.Exit(1);
    }
  }
}
