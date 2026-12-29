# Plus.Http.Handling

What answers requests, wherever they come from: a network ([Plus.Http.Server](../../plus-http-server/src/Server.md)) or the page in a
window ([Plus.Desktop](../../plus-desktop/src/Desktop.md)). One trait:

```dafny
class Api extends Handling.Handler {
  constructor () {}
  method Handle(request: Request) returns (response: Response) {
    return if request.path == "/greeting" then TextResponse(200, "Hello") else NotFoundResponse();
  }
}
```

`Handle` runs for many requests at the same time, on different threads. It has no `modifies` clause, so Dafny refuses a handler that changes
itself or another object that was there before the call. What handlers share is in `Plus.Shared` or a database:
[handlers in parallel](../../../docs/decisions/parallel-handlers.md).

A `Site` of `Plus.Web`, an `App` of `Plus.RestServer`, the `Folder` of [Assets](Assets.md) and everything in `Plus.Http.Middleware` are handlers, so they
can be put into each other. `Server.Handler`, the older name, is one too.
