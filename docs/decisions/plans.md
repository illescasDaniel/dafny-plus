---
id: DOC-012
title: Handlers are functions that return plans
summary: Why an endpoint calls a function and the function returns what to do with the database as a value, what other frameworks do, what it costs, and a mistake of the Dafny compiler to know about
type: decision
status: current
updated: 2026-12-28
verified: 2026-12-28 1d7092e
covers: [packages/plus-db/src/Plans.dfy, packages/plus-web/src]
related: [DOC-009, DOC-010, DOC-011, DOC-013]
supersedes:
superseded_by:
---

# Handlers are functions that return plans

A service used to be written in four places: a datatype of actions, inputs that make them, a method with a `match` that does them, and a proof that
the inputs check what the method takes for granted. It was safe, and much to type. The question was whether it can feel like FastAPI and stay functional.

## Choice

- **An endpoint names a function,** as in FastAPI, Axum or Servant: `Get("/notes/{id}", Input1(Path("id", Ids()), Read))`. The types of the inputs have to be
  those of its parameters.
- **The function returns a `Plan`,** a value that says what to ask the database and how to go on. It is what is called a free monad or an effect elsewhere
  (`ZIO`, `Effect`, Elm's `Cmd`). Lambdas and functions of Dafny cannot call methods, so there is no other way to pass effects along; it also keeps
  everything but one line pure.
- **The server performs it in one transaction.** A plan has no effects of its own, so starting again after a conflict is always safe.
- **Rules are types.** `Me(Ids())` instead of "there is a user", `Positive` instead of "not zero". Then a missing check is a type error, and there is no lemma to write.
- **A plan stops with a reason,** such as `Missing("There is no such note.")`. `Plus.Web` makes a 404 of it. Only `Refused(status, message)`, for what has no
  word of its own, knows of HTTP.

## Rejected

- **Methods as handlers.** They cannot be passed as values, so each would need a class.
- **SQL in the handler, as text:** see [databases](databases.md).
- **More syntax through a preprocessor.** It would be nicer to read than `.Then((x: T) => ...)`, but then it is no longer Dafny, and editors and error messages would suffer.
- **Making the schema of the JSON from the table,** as SQLModel does. What is stored and what is shown differ soon (`tokenHash`), and a mistake there is a leak.
  Both can come [from a datatype](derived-code.md), but each has to be asked for.
- **Any effect in a plan,** such as calls of other servers. In a transaction that can start again, they would happen twice. Those are methods.

## Consequences

- `examples/split-bill` went from about 90 lines to 42, and the task list from 910 to 607, with the same transcripts of its sessions, but for the words of one message.
- Parameters of lambdas need their type written as soon as a member of them is used. A function with a name does not have this problem.
- Each step makes a few small objects. Next to a question to a database that is nothing; for loops over rows in memory use ordinary functions.
- The old way stays, for what does not fit: `Plus.RestServer` with `Plus.Actions`, and the methods of `Plus.Db`.
- **A mistake in Dafny 4.11:** in C#, `x.Constructor?` and `match` on a codatatype with several constructors can be wrong when `x` was not computed yet. `Plan` therefore
  has one constructor, and its state is an ordinary datatype. Do the same with your own codatatypes.
