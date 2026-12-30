---
id: DOC-013
title: Schemas and tables are derived from datatypes
summary: Why annotations and a generator write the JSON schemas and tables, why the generator does not have to be trusted, which other forms were tried, and what stays written by hand
type: decision
status: current
updated: 2026-12-30
verified: 2026-12-30 689d4af
covers: [tools/dafny-plus, tools/derive-sample, scripts/dafny-plus.sh, scripts/pack-tool.sh, packages/plus-core/src/Plain.dfy, packages/plus-core/src/Rows.dfy, packages/plus-core/src/Commands.dfy]
related: [DOC-005, DOC-011, DOC-012, DOC-016]
supersedes:
superseded_by:
---

# Schemas and tables are derived from datatypes

A field used to be written in three to six places: the datatype, the schema, the column, the table, and the function that puts the value together. Dafny has
no reflection and no macros, so a library alone cannot do better.

## Choice

- **Annotations in the datatype,** `datatype {:json} {:table "notes"} Note({:generated} id: nat, ...)`. Dafny allows them everywhere and ignores those that it
  does not know, so the file stays ordinary Dafny for the compiler and for editors.
- **A generator, `dafny-plus derive`,** writes `Model.derived.dfy` next to `Model.dfy`: the calls of `Plus.Schema` and `Plus.Tables` that a person would write, and a
  lemma for each that it is correct. The file is committed.
- **Nobody has to trust the generator.** Dafny proves what it wrote. Swapped, lost or mixed up fields do not pass. For types that it does not know, `{:schema}` and
  `{:stored}`, the lemma says in a `requires` what is left to prove.
- **Every annotation does something, or is refused.** One that is ignored without a word is worse than none: `{:between 1, 9}` on a row that has no JSON looks
  like a rule, and no proof would miss it.
- **Functions too.** `{:call}` on a function makes it one that the page of a [desktop program](desktop.md) can call: `derive` writes the schema of its parameters and the list of all of them. What it
  writes has the types of the function, so Dafny refuses a list that does not fit. For a page in Dafny it writes the same functions once more, `Calls.page.derived.dfy`, as questions to the program: a page that calls one with another type does not compile.
- **And tests.** `{:scenario}` on a function that returns a `Scenario` makes it a test: `derive` writes the method with `{:test}` that opens the site and tries it, once for each of its `{:cases ...}`. Why: [scenarios](scenarios.md).
- **JSON and tables are separate annotations.** What is stored and what is shown differ soon. A datatype has both only while they are the same; as soon as
  a column is secret, make two datatypes, as `TaskRow` and `Task` in the task list.

## Rejected

- **Only by hand, with a name for each argument** (`from := (n: Note) => n.id`). It is what the generator writes, and what is left for exceptions. As
  the usual way it is long, and nobody wrote the lemmas: a schema with two fields of the same name passed.
- **A builder,** `Object("Note").Required(...).Make(...)`. Shorter to read and provable, but each field is still named several times, and it would be a second
  way to do the same.
- **One function for all fields,** from an example value. Provable too, but the example value has to be explained to everybody who reads it.
- **A preprocessor** that changes the language: see [plans](plans.md). Here, nothing in the file of the user changes.
- **Direct code instead of calls of the library.** It was not clearly faster, and its proof did not pass by itself.

## One schema for more than JSON

CSV files, command lines and the queries of requests repeated the datatype as well. They do **not** have annotations of their own: a schema already knows the name, the
type, the limits and the default of each field, so `Plus.Rows`, `Plus.Commands` and `Rest.QueryOf` take the schema and work it out while the program
runs. That also serves schemas written by hand, and the generator stays small.

Only two things needed the generator:

- **Datatypes with several constructors that have fields.** A schema by hand had to press them into one object. In the task list that one could not be proved:
  `{"what":"ready","number":7}` was read, and the 7 was lost. Now `Schema.Union` has a lemma, and `derive` writes the calls.
- **`{:changes "TaskChange"}`,** for `PATCH`. The function by hand listed the fields once more, and with one of them left out everything was still proved, while the
  server answered 200 and did nothing. Derived, a field without a column is an error.

## Consequences

- There is a command to run after a change, `dafny-plus derive src`. Dafny cannot see that a derived file is out of date when only a limit changed, so
  `dafny-plus verify`, `build` and `scripts/check.sh` compare them, those of the tests too.
- Mistakes in annotations are found by `dafny-plus`, not by Dafny. In a datatype without `{:json}` or `{:table}` it finds those that only it has, such as `{:between}`, and no others.
- What is not derived on purpose is in [PLAN.md](../../PLAN.md), section 5, point 8.
- By hand, as before: datatypes with type parameters, more than ten fields, JSON of another structure.
- In a first comparison the same task had the same JSON document, the same SQL on three databases and the same speed as by hand.

## Shipping it

Projects get it as a **.NET tool** from NuGet, `dotnet tool install dafny-plus`, and call `dotnet dafny-plus derive src`. Everybody who has Dafny has .NET, and Dafny itself
can be installed this way. It is one file of 0.3 MB for all systems, starts in 0.3 s, and the version is in the project (`.config/dotnet-tools.json`), so that
everybody who works on it writes the same file. `scripts/pack-tool.sh` makes it, and `scripts/check.sh` installs it into a new project each time.

The same tool has the commands `verify`, `test` and `build`, which were shell scripts before. Every project needs them, with one version for all, and they were the
reason why a project needed a checkout. They are written with the packages themselves; only `dafny` and `dotnet` run outside.

What else was tried:

- **As a package of Lemmata,** started with `lem run`. No second registry, but 22 s for each change, and more than two minutes when it is a dependency of a
  service, because `lem run` compiles all packages of a project every time.
- **Native executables** at the releases on GitHub. The quickest, 0.01 s, but one for each system, and no version in the project.
- **Only from a checkout,** `scripts/dafny-plus.sh`. It stays, for work on this repository and until something is published.
