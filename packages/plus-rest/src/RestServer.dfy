// Plus.RestServer: serves an API of Plus.Rest over HTTP.
module Plus.RestServer {
  import opened Std.Wrappers
  import opened Message = Http.Message
  import RateLimit = Http.RateLimit
  import Router = Http.Router
  import Server = Http.Server
  import Format
  import Rest
  import OpenApi
  import Utf8

  // What your program does with an action, for an API without users. Handle runs in parallel for different
  // requests, up to Config.handlerThreads at the same time. Like a Server.Handler it cannot change any object that
  // existed before the call; state goes to a database or a Plus.Shared.Cell.
  trait {:termination false} Service<!Action> {
    // What the service may assume about an action: `true`, or a rule that the inputs of the API check.
    // New asks for the proof.
    ghost predicate Accepts(action: Action)

    // `request` is there for what the action does not say, such as its headers.
    method Handle(action: Action, request: Request) returns (response: Response)
      requires Accepts(action)
      decreases *
  }

  // The same for an API with users, who identify themselves with a bearer token, or a cookie (Rest.Api.tokenCookie).
  trait {:termination false} UserService<!Action, !User(!new)> {
    // `user` is Some exactly for the endpoints that need a token. So a service can say which actions need a user,
    // and New asks for the proof that no endpoint forgets it.
    ghost predicate Accepts(action: Action, user: Option<User>)
      decreases action   // so that what Dafny infers for an implementation, (action, user), is below it

    // Whose token this is, or the answer for whoever sent it: Rest.UnauthorizedResponse(...). Called before
    // anything but the path is read, so that strangers cannot make the server work.
    method Identify(token: string) returns (r: Result<User, Response>)
      decreases *

    method Handle(action: Action, user: Option<User>, request: Request) returns (response: Response)
      requires Accepts(action, user)
      decreases *
  }

  // Whatever the endpoints read, the service accepts.
  ghost predicate Fits<Action>(endpoints: seq<Rest.Endpoint<Action>>, service: Service<Action>) {
    forall i, call: Rest.Call | 0 <= i < |endpoints| ::
      endpoints[i].input.read(call).Success? ==> service.Accepts(endpoints[i].input.read(call).value)
  }

  ghost predicate FitsUsers<Action, User(!new)>(
    endpoints: seq<Rest.Endpoint<Action>>, service: UserService<Action, User>)
  {
    forall i, call: Rest.Call, user: Option<User> | 0 <= i < |endpoints| && user.Some? == endpoints[i].needsToken ::
      endpoints[i].input.read(call).Success? ==> service.Accepts(endpoints[i].input.read(call).value, user)
  }

  // What an App works with. One datatype for both kinds of service, as a Service cannot be made into a UserService
  // for any Action: Dafny has no order on values of a type parameter, which Accepts would need.
  datatype Parts_<!Action, !User(!new)> =
    // `name` is what the input Me reads.
    | WithUsers(endpoints: seq<Rest.Endpoint<Action>>, routes: seq<Router.Route<()>>, users: UserService<Action, User>,
                name: Option<User -> string>)
    | WithoutUsers(endpoints: seq<Rest.Endpoint<Action>>, routes: seq<Router.Route<()>>, service: Service<Action>)
  {
    ghost predicate Fit() {
      && |routes| == |endpoints|
      && (WithUsers? ==> FitsUsers(endpoints, users))
      && (WithoutUsers? ==> Fits(endpoints, service))
    }
  }

  // As a subset type, a field can keep what was proved about the parts.
  type Parts<!Action, !User(!new)> = p: Parts_<Action, User> | p.Fit() witness *

  lemma ActionFits<Action, User(!new)>(parts: Parts<Action, User>, i: nat, call: Rest.Call, user: Option<User>)
    requires i < |parts.endpoints| && parts.endpoints[i].input.read(call).Success?
    ensures var action := parts.endpoints[i].input.read(call).value;
            && (parts.WithUsers? && user.Some? == parts.endpoints[i].needsToken ==> parts.users.Accepts(action, user))
            && (parts.WithoutUsers? ==> parts.service.Accepts(action))
  {}

  const DocumentPath := "/openapi.json"
  const PagePath := "/docs"

  // An API and its service as a Server.Handler. Calling Handle needs no network, so tests can ask it directly.
  class App<!Action, !User(!new)> extends Server.Handler {
    const parts: Parts<Action, User>
    const title: string
    const version: string
    const tokenCookie: Option<string>
    const origins: seq<string>
    const document: Response   // for GET /openapi.json
    const page: Response       // for GET /docs
    const client: Request -> string
    const limiters: map<nat, RateLimit.Limiter>   // of the endpoints that have a limit

    // Use New or NewWithUsers, which also look for mistakes.
    constructor (api: Rest.Api<Action>, parts: Parts<Action, User>)
    {
      var limiters: map<nat, RateLimit.Limiter> := map[];
      for i := 0 to |parts.endpoints| {
        if parts.endpoints[i].limit.Some? {
          var limiter := new RateLimit.Limiter(parts.endpoints[i].limit.value);
          limiters := limiters[i := limiter];
        }
      }
      this.parts, this.limiters, client := parts, limiters, api.client;
      title, version, tokenCookie, origins := api.title, api.version, api.tokenCookie, api.origins;
      document := JsonResponse(200, OpenApi.Document(api));
      page := BytesResponse(200, "text/html; charset=utf-8", Utf8.Encode(OpenApi.Page(api, DocumentPath)))
        // Nothing in the page can load or run anything, should something get into it all the same.
        .WithHeader("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'")
        .WithHeader("X-Content-Type-Options", "nosniff");
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match Rest.Arrive(parts.endpoints, parts.routes, request) {
        case Refuse(refusal) =>
          // The API's own endpoints come first, should it have one at these paths.
          response := refusal;
          if refusal.status == 404 && request.path in [DocumentPath, PagePath] {
            response := if request.verb !in [GET, HEAD]
              then Rest.ProblemResponse(405, "This path does not take this method.").WithHeader("Allow", "GET, HEAD")
              else if request.path == DocumentPath then document else page;
          }
        case Enter(index, parameters) =>
          var user := Admit(index, request);
          if user.Failure? { return user.error; }
          response := Enter(index, parameters, request, user.value);
      }
    }

    // Everybody comes through Admit and Enter: who it is and what they want is checked in the same way for requests and
    // for the tools of Plus.Mcp.

    // May this request go on to the endpoint, and who sends it? Looks at the headers only, so that strangers cannot make
    // the server work.
    method Admit(index: nat, request: Request) returns (user: Result<Option<User>, Response>)
      requires index < |parts.endpoints|
      ensures user.Success? && parts.WithUsers? ==> user.value.Some? == parts.endpoints[index].needsToken
      decreases *
    {
      if Rest.IsUnasked(request, origins) { return Failure(Rest.ElsewhereResponse()); }
      if index in limiters {
        var decision := limiters[index].Ask(client(request));
        if decision.Refused? {
          return Failure(Rest.ProblemResponse(429, "Too many requests.")
            .WithHeader("Retry-After", Format.Nat((decision.nanoseconds + 999_999_999) / 1_000_000_000)));
        }
      }
      if !parts.endpoints[index].needsToken { return Success(None); }
      var token := Rest.TokenOf(request, tokenCookie, origins);
      if token.Failure? { return Failure(token.error); }
      if parts.WithoutUsers? { return Success(None); }
      var identified := parts.users.Identify(token.value);
      if identified.Failure? { return Failure(identified.error); }
      return Success(Some(identified.value));
    }

    // Answers a request that was admitted to this endpoint.
    method Enter(index: nat, parameters: Router.Parameters, request: Request, user: Option<User>) returns (response: Response)
      requires index < |parts.endpoints|
      requires parts.WithUsers? ==> user.Some? == parts.endpoints[index].needsToken
      decreases *
    {
      var endpoint := parts.endpoints[index];
      var name := if parts.WithUsers? && user.Some? && parts.name.Some? then Some(parts.name.value(user.value)) else None;
      match Rest.ReadAction(endpoint, request, parameters, name) {
        case Respond(refusal) => response := refusal;
        case Do(action) =>
          ghost var call := Rest.Call(request, parameters, request.Parameters().value, Rest.ReadForm(endpoint.input.body, request), name);
          ActionFits(parts, index, call, user);
          match parts {
            case WithUsers(_, _, users, _) => response := users.Handle(action, user, request);
            case WithoutUsers(_, _, service) => response := service.Handle(action, request);
          }
      }
    }
  }

  // An app for an API whose table has no mistakes (see Rest.Mistakes). It also answers GET /openapi.json with
  // the OpenAPI document and GET /docs with a page to read.
  // `name` makes the text of a user that the input Rest.Me reads: an API with that input needs it.
  method NewWithUsers<Action, User(!new)>(api: Rest.Api<Action>, service: UserService<Action, User>, name: Option<User -> string> := None)
    returns (r: Result<App<Action, User>, seq<Rest.Mistake>>)
    requires FitsUsers(api.endpoints, service)
  {
    r := NewApp(api, WithUsers(api.endpoints, Rest.Routes(api.endpoints), service, name));
  }

  // The same for a service without users. An endpoint that NeedsToken gets every request that has one: the
  // service has to look at Rest.BearerToken(request) itself.
  method New<Action>(api: Rest.Api<Action>, service: Service<Action>)
    returns (r: Result<App<Action, ()>, seq<Rest.Mistake>>)
    requires Fits(api.endpoints, service)
  {
    r := NewApp(api, Parts_<Action, ()>.WithoutUsers(api.endpoints, Rest.Routes(api.endpoints), service));
  }

  method NewApp<Action, User(!new)>(api: Rest.Api<Action>, parts: Parts<Action, User>)
    returns (r: Result<App<Action, User>, seq<Rest.Mistake>>)
  {
    var mistakes := Rest.Mistakes(api) + (if parts.WithUsers? && parts.name.Some? then [] else Rest.UsesOfMe(api.endpoints, 0));
    if mistakes != [] { return Failure(mistakes); }
    var app := new App(api, parts);
    return Success(app);
  }
}
