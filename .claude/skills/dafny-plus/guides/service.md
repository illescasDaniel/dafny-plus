# A service

`LIB` is the dafny-plus checkout, as in the skill.

As in `LIB/templates/service`; keep model, store and API in **separate modules**, because `Plus.Tables` and `Plus.Schema` share
names such as `Ints` and `Nats`. Of your own names, avoid those of `Plus.Schema` (`Names`, `Page`, `Part`, `Problem`) in a module that opens it.

1. **Model**: annotated datatypes, `datatype {:json} {:table "notes"} Note({:generated} id: nat, {:between 1, 100} text: string)`. Rules belong here and nowhere
   else. Write each note on a line of its own above its field, as in `LIB/templates/service/src/Model.dfy`. Then `LIB/scripts/dafny-plus.sh derive src` writes `Model.derived.dfy` with `NoteSchema()`, the table `Notes` and columns such as `NoteText`. Never change
   that file; run it again after each change of the datatypes. Everything with `{:json}` is shown to clients: when a column must not be,
   make a datatype of its own for the row, without `{:json}`, in a module of its own (`LIB/examples/tasks-server/src/Rows.dfy`).
2. **Store**: `Migrations` as a list that only grows, and **a function for each endpoint that
   returns a `Plan`**. Read `LIB/packages/plus-db/src/Plans.md` first. A function on data of a user has the user as its first parameter, and
   every query starts from one that filters by it (`TasksOf` and its lemma `OnlyOwnTasks` in `tasks-server`).
3. **API**: a table of `Get(path, Path("id", Ids()).And(Body(NewNoteSchema())).To(Store.Function)).Returns(schema)`. The function comes last and has no arguments
   there. More than two or three query parameters are a datatype: `QueryOf(FilterSchema())`. For `PATCH`, `{:changes "NoteChange"}` on the row. Ids in paths are `Ids()`,
   not `Nats()`: a database cannot hold every number. The user is `Me(Ids())`; do not read the token yourself, and do not take the user from the
   path or the body. When any user will do, `.Returns(schema).NeedsToken()`.
4. **Main**: open the database, `Web.StartWith(app, db)`. With handlers of your own around it: `NewSite`, then `Serve`.
5. **Tests**: scenarios, as in `LIB/templates/service/tests/NotesTests.dfy`; all words are in `LIB/packages/plus-test/src/Test.md`. A `function {:scenario} Name(): Scenario`, with parameters and
   `{:cases [("", 422), ("milk", 201)]}` when it is about several values, and one `method {:site} Open() returns (site: Site)` with `site := InProcess(TheApp, db)`. `LIB/scripts/dafny-plus.sh test` writes
   the `{:test}` methods. Make steps of your own (`AddNote(text)`, `LoggedIn(name)`) instead of repeating requests. Test refusals, one account reaching for the data of another
   (`LIB/examples/tasks-server/tests/ApiTests.dfy`), and add one scenario with `Explore(TheApp)`. For what needs more, `site.Ask(GET, "/books?limit=2", token := t)` gives an `Answer`.

## Plans

One step for each line, the type of every parameter written, the closing brackets together at the end:

```dafny
function Lend(id: nat, to: string): Plan<Book> {
  Find(Books.Where(Id.Is(id)), "There is no such book.").Then((book: Book) =>
  MustChangeOr(Change(Books, [Lent.To(Some(to))], Id.Is(id).AndAlso(Lent.Is(None))), Taken("It is lent.")).And(
  Tell("", "lent " + book.title).As(book.(lent := Some(to)))))
}
```

- `Then` when the next step is a plan, `Map` when it is a value; `And` and `As` when they do not need what came before. Stop with `Stop(Taken("..."))`, `Check`, `OrStop`, `Find`; the status follows
  from the reason. `IfTaken` for a unique column.
- **Change only if it is still so**, as here: put the condition into the change. Reading first only gives a better answer.
- A list that may grow long: `Continued(query, after, limit)` with `.Returns(Parts("BookPart", BookSchema()))`; `Paged` only when people want page numbers. No `Offset` of your own.
- Prefer a type to a check: `Positives(100)` gives a `Positive`, `Refined` makes your own. Then the function needs no `requires`.
- `Insert` returns the row with its id. Reading it again makes transactions collide on PostgreSQL.
- Many rows: `InsertAll`, not `ForEach` with `Insert`. State from one item to the next: `Fold`.
- **Prove that reading changes nothing** with `OnlyReads(plan)` and the lemmas under *Proved* in `Plans.md` (`AllOnlyReads`, ...). Prove it for the function in the store: with the endpoint around it the proof times out.
  A login of `Plus.Logins` notes now and then when it was last used, so a request with one can change the database.
- Mail, calls of other servers: not in a plan. Write down that it is to be done, and let a method do it.

Everything runs in parallel. For handlers of your own, `Handle` has no `modifies` clause, so changing a field is an error of the verifier: use the
database or `Plus.Shared`. Transactions run again after a conflict, so a `Work` of `Plus.Db` must not send mail or print.

## Tools for models

Name them with a verb (`add_task`), describe when to use each one and which other one is better. Leave out
what a model should not do. Calls go through the same token and input checks as requests.

