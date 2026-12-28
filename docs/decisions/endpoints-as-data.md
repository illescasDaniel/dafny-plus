---
id: DOC-009
title: Endpoints as data, and tools for models through the same door
summary: Why an API is a table of values, how Accepts and Fits turn a missing check into a compile error, and why MCP tool calls enter where requests do
type: decision
status: current
updated: 2026-12-28
verified: 2026-12-28 59cddb1
covers: [packages/plus-rest/src/Rest.dfy, packages/plus-rest/src/RestServer.dfy, packages/plus-rest/src/Mcp.dfy, packages/plus-rest/src/OpenApi.dfy]
related: [DOC-005, DOC-010, DOC-012]
supersedes:
superseded_by:
---

# Endpoints as data, and tools for models through the same door

FastAPI showed how pleasant it is to declare an input once and get checks and documentation. The question was what a verifier can add.

## Choice

- **The table is a value.** An `Endpoint` has its path, its `Input` and its documented answers. Reading requests, the list of problems, OpenAPI
  and tools for models are functions of that table.
- **Inputs make values of your types.** In `Plus.Web` they go to a function of yours ([plans](plans.md)); in `Plus.RestServer` they become actions.
  The rest of this page is about the second.
- **Inputs make actions.** A service never sees a raw request where it expects a number; it gets a value of a datatype of its own.
- **`Accepts` and `Fits`.** The service says what it takes for granted, such as `1 <= limit <= 100` or "there is a user". `RestServer.New`
  requires a proof that every endpoint guarantees it. Forgetting a limit or `.NeedsToken()` is then an error of the verifier.
- **One kind of schema** for bodies and for parameters. There used to be readers for parameters, with the same names and other types.
- **One door.** A call of an MCP tool goes through `App.Admit` and `App.Enter`, as a request does.

## Rejected

- **Annotations on methods,** as in FastAPI: Dafny has nothing that could read them.
- **Checks inside each handler:** nobody would notice when one is missing.
- **A second API for models:** its checks would sooner or later differ from the first.

## Consequences

- There is a proof to write for each service that relies on something. Lemmas such as `BothReads`, `MapReads` and `QueryOrHolds` make it a few lines.
- From about 16 endpoints on, split the proof into one lemma for each part of the table.
- `Answers` is not checked against what the service does. In `Plus.Web`, `Returns` is both, so they cannot differ.
- Most of these proofs turned out to say "there is a user" and "not zero". `Me` and `Positives` say that with types, so `Plus.Web` needs no `Accepts`.
