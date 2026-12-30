# The task list

A complete backend in verified Dafny, and the program to learn from: accounts, tasks in projects, file uploads, live events, a page for browsers and tools
for language models, on SQLite, PostgreSQL or MySQL. 16 endpoints, a stream and a WebSocket in some 600 lines.

<p align="center"><img src="../../assets/tasks.svg" alt="The command-line client, a browser and a language model go through one check of token and inputs to the service, live events and export, with SQLite, PostgreSQL or MySQL behind them. The datatypes and their JSON are shared with the client." width="880"></p>

## Four things to look at

### 1. The API is a table

Each line says what an endpoint reads, which function gets it, and what it answers. Checking, error messages, OpenAPI and tools for models follow from it.

<!-- from examples/tasks-server/src/Api.dfy -->
```dafny
Get("/tasks/{id}", Account.And(Id).To(Store.ReadTask))
  .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("One task").Tool("read_task"),
Patch("/tasks/{id}", Account.And(Id).And(Body(Json.TaskChangeSchema())).To(Store.ChangeTask))
  .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("Change some of a task")
```

`Account` is `Me(Ids())`: who is logged in. An endpoint with it needs a token without saying so, and `ReadTask` cannot be called without an account,
so **a forgotten check is not possible**.

### 2. Functions say what to do, and the server does it

A `Plan` is a value. Nothing in this file has an effect, changes a variable or opens a transaction:

<!-- from examples/tasks-server/src/Store.dfy -->
```dafny
function AddTask(account: nat, task: NewTask): Plan<Task> {
  Now().Then((now: int) =>
  ProjectFor(account, task.project, map[]).Then((project: (Known, Option<nat>)) =>
  Insert(Tasks, RowOf(account, project.1, task, now)).Then((row: TaskRow) =>
  Telling(account, Added(row.id), TaskWith(row, task.project)))))
}
```

The server performs it in one transaction. If the last step fails, the project is not there either; if another request got in the way, it starts again; and the pages
of this account hear of the task only when it is certain.

### 3. Nobody sees the tasks of somebody else

Queries are values, so a lemma can talk about them. Whatever filters are added, "the account is this one" stays a condition of the
query:

<!-- from examples/tasks-server/src/Store.dfy -->
```dafny
function Filtered<T>(query: Query<T>, filter: Filter): Query<T> {
  query.WhereSome(filter.done, TaskDone.Is).WhereSome(filter.project, ProjectName.Is)
       .WhereSome(filter.search, TaskTitle.Contains).WhereSome(filter.dueBefore, DueBefore)
}
// ... `TasksOf`: the tasks of the account, filtered and in order
lemma OnlyOwnTasks(account: nat, filter: Filter)
  ensures Requires(TasksOf(account, filter).condition, TaskAccount.Is(account))
```

A search for `'; DROP TABLE tasks; --` is only a search: values never become SQL, which is proved in [plus-db](../../packages/plus-db/README.md).

### 4. Server and client share one description of the data

[`tasks-model`](../tasks-model/src/Model.dfy) has the datatypes and their rules. Reading, checking, writing and documentation
all come from it, on both sides.

<!-- from examples/tasks-model/src/Model.dfy -->
```dafny
datatype {:json} NewTask = NewTask(
  {:between 1, 200}
  title: string,

  {:between 1, 50}
  {:about "Made when it does not exist"}
  project: Option<string>,

  {:default Normal}
  priority: Priority,

  {:time}
  due: Option<int>)
```

[`derive`](../../tools/README.md) writes the schema from the notes, with a proof that what is written is read back. The same schemas also read the
[command line](../tasks-client/src/Commands.dfy) of the client, the query of `GET /tasks`, and the CSV of `import` and `/export`.

## Try it

```bash
scripts/dafny-plus.sh build examples/tasks-server && scripts/dafny-plus.sh build examples/tasks-client
```

```bash
examples/tasks-server/bin/tasks-server
```

It listens on <http://127.0.0.1:8080/>, with its documentation at `/docs`. In another terminal, in `examples/tasks-client/bin`:

```console
$ export TASKS_TOKEN=$(./tasks-client register Ana)
$ ./tasks-client add "Buy milk" --project home --priority high --due 2027-02-01
    1 [ ] ! Buy milk (home) due 2027-02-01
$ ./tasks-client done 1
    1 [x] ! Buy milk (home) due 2027-02-01
$ ./tasks-client projects
home: 0 open, 1 done
$ curl -H "Authorization: Bearer $TASKS_TOKEN" '127.0.0.1:8080/tasks?size=1000&sort=color'
{"title":"Unprocessable Content","status":422, ... "errors":[
  {"in":"query","name":"sort","message":"must be one of: age, due, priority"},
  {"in":"query","name":"size","message":"must be at most 100"}]}
```

The same tools for a language model, here in Claude Code:

```bash
claude mcp add --transport http tasks http://127.0.0.1:8080/mcp --header "Authorization: Bearer $TASKS_TOKEN"
```

Another database is another address, and nothing else: `DATABASE=postgres://user:password@host/tasks`, or `mysql://...`.

## Where to find what

| For | Look at |
|---|---|
| what each endpoint reads and answers | [Api.dfy](src/Api.dfy) |
| tables, migrations, joins, sums; what each endpoint does | [Store.dfy](src/Store.dfy) |
| accounts, tokens, logins of browsers | `Register`, `WhoIs`, `LogIn` |
| many rows in one go, all or none | `ImportTasks` |
| files up and down | `AttachFile`, `ReadFile`, `FileResponse` |
| live events over a WebSocket | `Telling`, and `feed` at the end of `Api.dfy` |
| an export larger than memory; a limit for new accounts; CORS and compression | [Main.dfy](src/Main.dfy) |
| tests as given, when, then: accounts, files, and hundreds of requests made from the API | [ApiTests.dfy](tests/ApiTests.dfy) |
| tests with the database at hand: sessions, live events, many rows | [TasksTests.dfy](tests/TasksTests.dfy) |

CI plays a client, another account that tries to get in, a browser and a model against it, on all three databases:
[`scripts/sessions.sh`](../../scripts/sessions.sh).
