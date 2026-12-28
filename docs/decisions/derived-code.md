---
id: DOC-013
title: Schemas and tables are derived from datatypes
summary: Why annotations and a generator write the JSON schemas and tables, why the generator does not have to be trusted, which other forms were tried, and what stays written by hand
type: decision
status: current
updated: 2026-12-28
verified: 2026-12-28 1d7092e
covers: [tools/derive, scripts/derive.sh]
related: [DOC-005, DOC-011, DOC-012]
supersedes:
superseded_by:
---

# Schemas and tables are derived from datatypes

A field used to be written in three to six places: the datatype, the schema, the column, the table, and the function that puts the value together. Dafny has
no reflection and no macros, so a library alone cannot do better.

## Choice

- **Annotations in the datatype,** `datatype {:json} {:table "notes"} Note({:generated} id: nat, ...)`. Dafny allows them everywhere and ignores those that it
  does not know, so the file stays ordinary Dafny for the compiler and for editors.
- **A generator, `tools/derive`,** writes `Model.derived.dfy` next to `Model.dfy`: the calls of `Plus.Schema` and `Plus.Tables` that a person would write, and a
  lemma for each that it is correct. The file is committed.
- **Nobody has to trust the generator.** Dafny proves what it wrote. Swapped, lost or mixed up fields do not pass.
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

## Consequences

- There is a command to run after a change, `scripts/derive.sh`. Dafny cannot see that a derived file is out of date when only a limit changed, so
  `scripts/quick.sh verify` and `scripts/check.sh` compare them.
- A mistake in the name of an annotation is found by `derive`, not by Dafny, and only in a datatype that has `{:json}` or `{:table}`.
- By hand, as before: datatypes with type parameters, constructors with fields when there are several, more than ten fields, JSON of another structure.
- In a first comparison the same task had the same JSON document, the same SQL on three databases and the same speed as by hand.
- The tool is used from a checkout of this repository. How projects get it once the packages are published is open.
