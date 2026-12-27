// Plus.RestServer: serves an API of Plus.Rest over HTTP.
module Plus.RestServer {
  import opened Std.Wrappers
  import opened Message = Http.Message
  import Router = Http.Router
  import Server = Http.Server
  import Rest
  import OpenApi
  import Utf8

  // What your program does with an action. Handle runs in parallel for different requests, up to
  // Config.handlerThreads at the same time. Like a Server.Handler it cannot change any object that existed
  // before the call; state goes to a database or a Plus.Shared.Cell.
  trait {:termination false} Service<!Action> {
    // What the service may assume about an action: `true`, or a rule that the inputs of the API check.
    // New asks for the proof.
    ghost predicate Accepts(action: Action)

    // `request` is there for what the action does not say, such as Rest.BearerToken(request).
    method Handle(action: Action, request: Request) returns (response: Response)
      requires Accepts(action)
      decreases *
  }

  // Whatever the endpoints read, the service accepts.
  ghost predicate Fits<Action>(endpoints: seq<Rest.Endpoint<Action>>, service: Service<Action>) {
    forall i, call: Rest.Call | 0 <= i < |endpoints| ::
      endpoints[i].input.read(call).Success? ==> service.Accepts(endpoints[i].input.read(call).value)
  }

  // The parts of an App. As a subset type, a field can keep what was proved about them.
  datatype Parts_<!Action> = Parts(
    endpoints: seq<Rest.Endpoint<Action>>, routes: seq<Router.Route<()>>, service: Service<Action>)

  type Parts<!Action> = p: Parts_<Action> | p.routes == Rest.Routes(p.endpoints) && Fits(p.endpoints, p.service)
    witness *

  const DocumentPath := "/openapi.json"
  const PagePath := "/docs"

  // An API and its service as a Server.Handler. Calling Handle needs no network, so tests can ask it directly.
  class App<!Action> extends Server.Handler {
    const parts: Parts<Action>
    const document: Response   // for GET /openapi.json
    const page: Response       // for GET /docs

    // Use New, which also looks for mistakes.
    constructor (api: Rest.Api<Action>, service: Service<Action>)
      requires Fits(api.endpoints, service)
    {
      parts := Parts(api.endpoints, Rest.Routes(api.endpoints), service);
      document := JsonResponse(200, OpenApi.Document(api));
      page := BytesResponse(200, "text/html; charset=utf-8", Utf8.Encode(OpenApi.Page(api, DocumentPath)));
    }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      match Rest.Decide(parts.endpoints, parts.routes, request) {
        case Respond(refusal) =>
          // The API's own endpoints come first, should it have one at these paths.
          response := refusal;
          if refusal.status == 404 && request.verb in [GET, HEAD] {
            if request.path == DocumentPath { response := document; }
            if request.path == PagePath { response := page; }
          }
        case Do(action) =>
          Rest.DoIsRead(parts.endpoints, request);
          response := parts.service.Handle(action, request);
      }
    }
  }

  // An app for an API whose table has no mistakes (see Rest.Mistakes). It also answers GET /openapi.json with
  // the OpenAPI document and GET /docs with a page to read.
  method New<Action>(api: Rest.Api<Action>, service: Service<Action>)
    returns (r: Result<App<Action>, seq<Rest.Mistake>>)
    requires Fits(api.endpoints, service)
  {
    var mistakes := Rest.Mistakes(api);
    if mistakes != [] { return Failure(mistakes); }
    var app := new App(api, service);
    return Success(app);
  }
}
