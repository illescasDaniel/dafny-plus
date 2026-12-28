// What the server and the client of the task list talk about: values and their JSON, written once for both. The notes in {: }
// are for `derive`, which writes Model.derived.dfy from them.
module TasksModel {
  import opened Std.Wrappers
  import opened Plus.Schema

  datatype {:json} Priority = Low | Normal | High

  datatype {:json} Task = Task(
    id: nat,
    {:between 1, 200} title: string,
    {:between 1, 50} project: Option<string>,
    priority: Priority,
    {:time} due: Option<int>,
    done: bool,
    {:time} created: int)

  datatype {:json} NewTask = NewTask(
    {:between 1, 200} title: string,
    {:between 1, 50} {:about "Made when it does not exist"} project: Option<string>,
    {:default Normal} priority: Priority,
    {:time} due: Option<int>)

  // What is None, or Keep, stays as it is. A task can lose its due time, and nothing else.
  datatype {:json} TaskChange = TaskChange(
    {:between 1, 200} title: Option<string>,
    priority: Option<Priority>,
    {:time} {:about "null removes it"} due: Edit<int>,
    done: Option<bool>)

  datatype {:json} Project = Project({:between 1, 50} name: string, open: nat, done: nat)

  // The token is shown only here: the server keeps nothing that would give it away.
  datatype {:json} Account = Account(name: string, {:about "For the Authorization header"} token: string)

  // A file that belongs to a task. Its content is at /tasks/{task}/files/{id}.
  datatype {:json} Attachment = Attachment(id: nat, name: string, {:about "In bytes"} size: nat)

  // nextDue: of the open tasks. meanSize: of the files, in bytes.
  datatype {:json} Statistics = Statistics(
    open: nat,
    done: nat,
    {:time} {:about "Of the open tasks"} nextDue: Option<int>,
    files: nat,
    {:about "Of all files, in bytes"} size: nat,
    meanSize: Option<nat>)

  // What /live tells while it happens. Many: tasks were imported. Ready comes first: from then on, nothing is missed.
  datatype Happening = Ready | Added(id: nat) | Changed(id: nat) | Removed(id: nat) | Many(count: nat)

  const MaxImport := 5000
}

// The schemas that are written by hand: those that are not one datatype with its fields.
module TasksSchemas {
  import opened Std.Wrappers
  import opened Plus.Schema
  import opened TasksModel
  import opened TasksModelDerived

  function ManyNewTasks(): Schema<seq<NewTask>> { ListOf(NewTaskSchema(), Some(MaxImport)) }

  function TaskPages(): Schema<Page<Task>> { Pages("TaskPage", TaskSchema()) }

  function WhatOf(h: Happening): int {
    match h case Added(_) => 0 case Changed(_) => 1 case Removed(_) => 2 case Many(_) => 3 case Ready => 4
  }

  function NumberOf(h: Happening): nat {
    match h case Added(id) => id case Changed(id) => id case Removed(id) => id case Many(count) => count case Ready => 0
  }

  function HappeningOf(what: int, n: nat): Happening {
    match what case 0 => Added(n) case 1 => Changed(n) case 2 => Removed(n) case 3 => Many(n) case _ => Ready
  }

  function Happenings(): Schema<Happening> {
    Object2("Happening",
      Required("what", Choice([("added", 0), ("changed", 1), ("removed", 2), ("many", 3), ("ready", 4)]), from := WhatOf),
      Required("number", Nats(), from := NumberOf, description := "Of the task, or how many there are"),
      make := HappeningOf)
  }

  function Tokens(): Schema<string> {
    Object1("Token", Required("token", StringsBetween(1, 200), from := (token: string) => token), make := token => token)
  }

  function NewAccounts(): Schema<string> {
    Object1("NewAccount", Required("name", StringsBetween(1, 50), from := (name: string) => name), make := name => name)
  }

  function Counts(): Schema<nat> {
    Object1("Count", Required("count", Nats(), from := (n: nat) => n), make := n => n)
  }

  // Titles that passed have a character at least.
  lemma NewTasksHaveTitles(task: NewTask)
    ensures NewTaskSchema().holds(task) ==> 1 <= |task.title| <= 200
  {}
}
