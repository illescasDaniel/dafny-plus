# Plus.Mcp

Lets language models use your endpoints as tools, over the Model Context Protocol. Give an endpoint a name, and serve the
app through `Mcp.New`:

```dafny
Get("/notes", ListInput()).Summary("Your notes").Tool("list_notes"),
Patch("/notes/{id}", ChangeInput()).Tool("change_note", "Changes a note. What is left out stays as it is.")

var app := RestServer.NewWithUsers(Notes(), service);
var mcp := Mcp.New(app.value, "The notes of the user.");    // Failure(mistakes) for a wrong table
var failure := Server.ServeHandler(Server.Local(8080), mcp.value);
```

The tools are then at `/mcp`, and everything else goes to the app. Endpoints without a `Tool` stay hidden from models. A
client takes one line, here Claude Code:

```bash
claude mcp add --transport http notes http://127.0.0.1:8080/mcp --header "Authorization: Bearer $TOKEN"
```

## No second way in

A tool call enters the app where a request does. The token, the rules of the inputs and `Accepts` are checked by the same
code, so an endpoint that is safe for your users is as safe for their models. Without a good token, the answer is the 401 of
the app.

`tools/list` is public, like the OpenAPI document. When models should see something else than programs, write a second `Api`
with those endpoints, on the same service.

## What a model sees

| Of the endpoint | In the tool |
|---|---|
| parameters in the path and the query | arguments with the same names, with types and limits. The default of a `QueryOr` is not known here: say it in its description |
| `Body(schema)` of an object | its properties, next to the parameters; or one argument `body` when a name is there twice |
| `Body(schema)` of something else | the argument `body` |
| headers and cookies | nothing: they come from the program that calls |
| `Tool(name, description)`, or else `Summary` | the description; say when to use it, and when another tool is better |
| the only documented answer from 200 to 299, if it is JSON | the output schema; what is not an object is in `result` |
| `GET`, `PUT`, `DELETE` | hints: only reads; can be repeated; destroys |

`null` for a parameter is the same as nothing. An argument with an unknown name is an error, so that a model does not think
that a misspelt filter was used; so is one that is there twice, and an empty text for a part of the path.

| Answer of the endpoint | Result of the tool |
|---|---|
| JSON or text | the text, and the JSON as `structuredContent` |
| an image, a sound, another file | the bytes in base64 |
| nothing (204) | `Done.` |
| not JSON, although the tool has an output schema | `isError`, and that it should not be repeated: document every good answer |
| 400 and more, or arguments that do not fit | `isError`, with the problem as text, so the model can correct itself |

`Mcp.New` refuses: a name that is not 1 to 128 of `A–Z a–z 0–9 _ - .`; the same name twice; two arguments with one name; and
endpoints that take a form or a file, which models cannot send.

## Testing

Without a network, like the rest of an app:

```dafny
var response := mcp.Handle(Request(POST, "/mcp", "",
  [("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream"), ("MCP-Protocol-Version", "2025-11-25")],
  Utf8.Encode("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"list_notes\",\"arguments\":{\"limit\":0}}}")));
expect Text.Contains(response.BodyText().GetOr(""), "\"isError\":true");
```

## Protocol

Streamable HTTP with JSON answers and without sessions, so any number of servers can share the work. Versions 2026-07-28,
2025-11-25, 2025-06-18 and 2025-03-26; the batches of the last one, which later versions dropped, are refused (400). Browsers are refused (403) unless their origin is in `Api.origins`: a page could
otherwise reach a server on your machine through a name of its own (DNS rebinding). That is only for `/mcp`: for the rest of a
server without tokens, add [`Middleware.OnlyHosts`](../../plus-http-server/src/Middleware.md).

Not here: resources, prompts, sampling, the stdio transport, and the metadata for logging in with OAuth. Clients have to be
given a token.

## Proved

| | |
|---|---|
| `Receive` | only a POST from an allowed origin calls a tool, and it is one of the list; since 2026-07-28, it is the one that the header `Mcp-Name` says |
| `ArgumentsArrive` | no argument is dropped or there twice, and the endpoint reads the query texts that were given |
| `SameCaller` | the endpoint sees the token and the cookies of the request that brought the call |
| `App.Admit`, `App.Enter` | the service gets only actions that it accepts, whether they come from a request or a tool |
