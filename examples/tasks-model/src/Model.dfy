// What the server and the client of the task list talk about: values and their JSON, written once for both. The notes in {: }
// are for `derive`, which writes Model.derived.dfy from them.
module TasksModel {
  import opened Std.Wrappers
  import opened Plus.Schema

  datatype {:json} Priority = Low | Normal | High

  datatype {:json} Task = Task(
    id: nat,

    {:between 1, 200}
    title: string,

    {:between 1, 50}
    project: Option<string>,

    priority: Priority,

    {:time}
    due: Option<int>,

    done: bool,

    {:time}
    created: int)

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

  // What is None, or Keep, stays as it is. A task can lose its due time, and nothing else.
  datatype {:json} TaskChange = TaskChange(
    {:between 1, 200}
    title: Option<string>,

    priority: Option<Priority>,

    {:time}
    {:about "null removes it"}
    due: Edit<int>,

    done: Option<bool>)

  datatype {:json} Project = Project(
    {:between 1, 50}
    name: string,

    open: nat,
    done: nat)

  // The token is shown only here: the server keeps nothing that would give it away.
  datatype {:json} Account = Account(
    name: string,

    {:about "For the Authorization header"}
    token: string)

  // A file that belongs to a task. Its content is at /tasks/{task}/files/{id}.
  datatype {:json} Attachment = Attachment(
    id: nat,
    name: string,

    {:about "In bytes"}
    size: nat)

  // nextDue: of the open tasks. meanSize: of the files, in bytes.
  datatype {:json} Statistics = Statistics(
    open: nat,
    done: nat,

    {:time}
    {:about "Of the open tasks"}
    nextDue: Option<int>,

    files: nat,

    {:about "Of all files, in bytes"}
    size: nat,

    meanSize: Option<nat>)

  // What /live tells while it happens, such as {"type":"added","id":7}. Many: tasks were imported. Ready comes first: from then
  // on, nothing is missed.
  datatype {:json} Happening = Ready | Added(id: nat) | Changed(id: nat) | Removed(id: nat) | Many(count: nat)

  datatype {:json} Sorting =
    | {:name "age"}
      ByAge
    | {:name "due"}
      ByDue
    | {:name "priority"}
      ByPriority

  // Which tasks to list. The server reads it from the query, and the client from its command line.
  datatype {:json} Filter = Filter(
    done: Option<bool>,
    project: Option<string>,

    {:between 1, 100}
    {:about "Part of the title"}
    search: Option<string>,

    {:time}
    dueBefore: Option<int>,

    {:name "sort"}
    {:default ByAge}
    sorting: Sorting)

  const Everything := Filter(None, None, None, None, ByAge)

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
