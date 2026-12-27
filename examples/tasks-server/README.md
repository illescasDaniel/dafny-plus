# The task list

A complete backend in verified Dafny, about 900 lines with its database, and the program to learn from: accounts, tasks in projects, file uploads,
live events, a page for browsers and tools for language models, on SQLite, PostgreSQL or MySQL.

<p align="center"><img src="../../assets/tasks.svg" alt="The command-line client, a browser and a language model go through one check of token and inputs to the service, live events and export, with SQLite, PostgreSQL or MySQL behind them. The datatypes and their JSON are shared with the client." width="880"></p>

## Four things to look at

### 1. The API is a table

Each line says what an endpoint takes, answers, and whether it needs an account. Checking, error messages, OpenAPI and tools for models follow from it.

<!-- from examples/tasks-server/src/Main.dfy -->
```dafny
[Get("/tasks", ListInput()).Summary("Your tasks, page by page").Answers(200, TaskPages()).NeedsToken()
   .Tool("list_tasks", "Lists or searches the tasks of the user. Without arguments: the oldest 20, done or not."),
 Post("/tasks", AddInput()).Summary("Add a task").Answers(201, Tasks()).NeedsToken().Tool("add_task"),
 Get("/tasks/{id}", ReadInput()).Summary("One task").Answers(200, Tasks()).AnswersOnly(404).NeedsToken().Tool("read_task"),
```

### 2. The service says what it relies on, and Dafny checks who calls it

<!-- from examples/tasks-server/src/Main.dfy -->
```dafny
ghost predicate Accepts(action: Action, account: Option<int>) {
  && (IsPublic(action) || account.Some?)
  && (action.ListTasks? ==> 1 <= action.page && 1 <= action.size <= 100)
}
```

So `account.value` below needs no `if`, `Pages(total, size)` cannot divide by zero, and **forgetting `.NeedsToken()` on an
endpoint is a compile error**, not a data leak:

<!-- from examples/tasks-server/src/Main.dfy -->
```dafny
if IsPublic(action) {
  done := DoPublic(action, request, now.unixMilliseconds);
} else {
  done := DoFor(account.value, action, request, now.unixMilliseconds);
}
// ... and in `DoFor`, one case for each action. This is the list:
case ListTasks(filter, page, size) =>
  var query := Store.TasksOf(account, filter);
  var total :- Db.Count(db, query);
  var tasks :- Db.All(db, query.Limit(size).Offset((page - 1) * size));
  return Success(Reply(200, TaskPages(), TaskPage(tasks, page, Pages(total, size), total)));
```

### 3. Nobody sees the tasks of somebody else

Queries are values, so a lemma can talk about them. Whatever filters are added, "the account is this one" stays a condition of the
query:

<!-- from examples/tasks-server/src/Store.dfy -->
```dafny
function Filtered<T>(query: Query<T>, filter: Filter): Query<T> {
  query.WhereSome(filter.done, Done.Is).WhereSome(filter.project, ProjectName.Is)
       .WhereSome(filter.search, Title.Contains).WhereSome(filter.dueBefore, DueBefore)
}
// ... `TasksOf`: the tasks of the account, filtered and in order
lemma OnlyOwnTasks(account: int, filter: Filter)
  ensures Requires(TasksOf(account, filter).condition, TaskAccount.Is(account))
```

A search for `'; DROP TABLE tasks; --` is only a search: values never become SQL, which is proved in [plus-db](../../packages/plus-db/README.md).

### 4. Server and client share one description of the data

[`tasks-model`](../tasks-model/src/Model.dfy) has the datatypes, their JSON and their rules. Reading, checking, writing and documentation
all come from it, on both sides.

<!-- from examples/tasks-model/src/Model.dfy -->
```dafny
function NewTasks(): Schema<NewTask> {
  Object4("NewTask", Required("title", Titles()), Optional("project", ProjectNames(), "Made when it does not exist"),
          Default("priority", Choice(PriorityNames), Normal), Optional("due", Times()),
          (title: string, project: Option<string>, priority: Priority, due: Option<int>) =>
            NewTask(title, project, priority, due),
          (t: NewTask) => (t.title, t.project, t.priority, t.due))
}
```

## Try it

```bash
scripts/dafny-native.sh examples/tasks-server && scripts/dafny-native.sh examples/tasks-client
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

Another database is another address, and nothing else: `TASKS_DATABASE=postgres://user:password@host/tasks`, or `mysql://...`.

## Where to find what

| For | Look at |
|---|---|
| tokens, sessions of browsers, a limit for new accounts | `Service.Identify`, `LogIn` and `NewAccountLimit` in [Main.dfy](src/Main.dfy) |
| transactions, joins, sums, migrations | [Store.dfy](src/Store.dfy) |
| files up and down | `AttachFile`, `ReadFile` |
| an export larger than memory; live events over a WebSocket | `Export`, `Watch` |
| the proof that endpoints and service fit | `ServiceFits` |
| CORS, compression, a log | the end of `Run` |

CI plays a client, another account that tries to get in, a browser and a model against it, on all three databases:
[`scripts/sessions.sh`](../../scripts/sessions.sh).
