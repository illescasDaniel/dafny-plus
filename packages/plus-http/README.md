<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-http</h1>

<p align="center"><b>Requests and responses as plain values, with a client, a router and what else HTTP needs.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-http.svg" alt="Requests and responses are plain values in the middle. Router, forms, cookies, origins and events are pure functions over them; only the client and WebSockets touch the network." width="880"></p>

For programs that talk to a web service, and the common ground of the [server](../plus-http-server/README.md). With a schema for each
value, there is no JSON in your program:

```dafny
var service := Service("https://example.com/api", Some(token));
var notes := Ask(service, GET, "/notes?limit=5", S.ListOf(NoteSchema()));          // Result<seq<Note>, Error>
var added := AskWith(service, POST, "/notes", NewNote(), "Buy milk", NoteSchema());
```

Routes are data, and a handler is a function from a state to the next one. So you can prove things about **every sequence of requests**
that could ever arrive, as [`http-notes`](../../examples/http-notes/src/HttpNotes.dfy) does:

<!-- from examples/http-notes/src/HttpNotes.dfy -->
```dafny
// Whatever requests arrive, in whatever order, the store stays valid...
lemma StoreStaysValid(requests: seq<Request>)
  ensures Valid(Router.Run(Api(), Empty, requests).0)
{
  ApiIsGood();
  Router.RunPreserves(Api(), Valid, Empty, requests);
}
```

## Modules

| | | |
|---|---|---|
| [Message](src/Message.md) | requests, responses, headers | pure |
| [Router](src/Router.md) | which handler, or 400, 404, 405 | pure |
| [Forms](src/Forms.md) · [Cookies](src/Cookies.md) · [Origins](src/Origins.md) · [Events](src/Events.md) | forms with files, cookies, which site asks, server-sent events | pure |
| [Handling](src/Handling.md) | the trait of everything that answers, for servers and for windows | pure |
| [Assets](src/Assets.md) | the files of a page, inside of the executable | reads files |
| [Client](src/Client.md) · [JsonClient](src/JsonClient.md) | HTTPS, timeouts, redirects, streams; typed JSON | network |
| [WebSocket](src/WebSocket.md) | both sides, and rooms for many | network |

## Proved, for example

- The router answers every request. A 404 means that no route has a pattern for the path, and `Allow` lists the right methods.
- If every handler keeps a property of the state, so does any run of requests.
- A form or a cookie that is written is read back.
- No path leads to a file that is not part of the page.

## Why it is like this

- **A path stays as it was sent** until somebody reads it, so that a malformed one is a 400 and not a guess.
- **Any status is a success** for `Client`: a 404 is an answer. Errors mean that there was none. `JsonClient` is stricter.
- **The server is a package of its own**, because it needs ASP.NET Core and clients should not. [The decision](../../docs/decisions/packages.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
