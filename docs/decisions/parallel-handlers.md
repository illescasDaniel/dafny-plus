---
id: DOC-010
title: Handlers in parallel without data races
summary: How plus-http-server runs handlers at the same time, why Dafny refuses a handler that changes shared objects, what Shared and the snapshot of a pure service do, and what is trusted
type: decision
status: current
updated: 2026-12-29
verified: 2026-12-29 237a7af
covers: [packages/plus-http-server/src/Server.dfy, packages/plus-http-server/src/ServerExterns.cs, packages/plus-sys/src/Shared.dfy]
related: [DOC-005, DOC-009]
supersedes:
superseded_by:
---

# Handlers in parallel without data races

A server has to answer many requests at once. Dafny knows nothing about threads: its proofs assume that one thing happens at a time. The first version
answered one request after the other, on `HttpListener`, which has no TLS on Linux.

## Choice

- **Kestrel** for HTTP/1.1, HTTP/2 and TLS.
- **Handlers with effects** (`Handling.Handler`): `Handle` has no `modifies` clause, so it can only change objects that it made itself.
  Dafny checks that, and with it the reason why handlers can run side by side.
- **Two threads for each processor,** and more only when handlers wait: while requests are waiting, the server looks every 50 ms whether it keeps half of the
  processors busy, and has twice as many threads when it does not. A thread for each request, as it was at first, made every answer later: 64 threads took turns on 4 processors.
- **Shared state** goes into a database, or into a `Plus.Shared` cell: it changes in one step at a time, and keeps its promise.
- **Pure services** (`Server.Serve`): each handler works on a snapshot of the state. One that changed the state is committed under a lock, and
  run again when somebody else was faster. The result is that of some order one after the other.

## Rejected

- **One request at a time:** simple to trust, but one slow client holds up all others.
- **Locks in Dafny programs:** nothing would check that they are taken.

## Consequences

- Trusted, and not proved: some 30 lines in `ServerExterns.cs` (`Machine`), who takes a request (`Workers`), the lock behind `Shared`, and that the .NET code of Dafny's
  collections can be read by many threads.
- At the end (SIGTERM), requests on their way are still answered, for 30 seconds at most. A handler that never ends keeps the program from ending; a second signal
  ends it.
