// What the server and the client of the task list talk about: values and their JSON, written once for both.
module TasksModel {
  import opened Std.Wrappers
  import opened Plus.Schema

  datatype Priority = Low | Normal | High

  datatype Task = Task(
    id: nat, title: string, project: Option<string>, priority: Priority, due: Option<int>, done: bool, created: int)

  datatype NewTask = NewTask(title: string, project: Option<string>, priority: Priority, due: Option<int>)

  // What is None, or Keep, stays as it is. A task can lose its due time, and nothing else.
  datatype TaskChange = TaskChange(
    title: Option<string>, priority: Option<Priority>, due: Edit<int>, done: Option<bool>)

  datatype Project = Project(name: string, open: nat, done: nat)

  // The token is shown only here: the server keeps nothing that would give it away.
  datatype Account = Account(name: string, token: string)

  // A file that belongs to a task. Its content is at /tasks/{task}/files/{id}.
  datatype Attachment = Attachment(id: nat, name: string, size: nat)

  // nextDue: of the open tasks. meanSize: of the files, in bytes.
  datatype Statistics = Statistics(open: nat, done: nat, nextDue: Option<int>, files: nat, size: nat, meanSize: Option<nat>)

  // What /live tells while it happens. Many: tasks were imported. Ready comes first: from then on, nothing is missed.
  datatype Happening = Ready | Added(id: nat) | Changed(id: nat) | Removed(id: nat) | Many(count: nat)

  const MaxImport := 5000

  const PriorityNames := [("low", Low), ("normal", Normal), ("high", High)]

  function Titles(): Schema<string> { StringsBetween(1, 200) }
  function ProjectNames(): Schema<string> { StringsBetween(1, 50) }

  function Tasks(): Schema<Task> {
    Object7("Task",
      Required("id", Nats(), from := (t: Task) => t.id),
      Required("title", Titles(), from := (t: Task) => t.title),
      Optional("project", ProjectNames(), from := (t: Task) => t.project),
      Required("priority", Choice(PriorityNames), from := (t: Task) => t.priority),
      Optional("due", Times(), from := (t: Task) => t.due),
      Required("done", Bools(), from := (t: Task) => t.done),
      Required("created", Times(), from := (t: Task) => t.created),
      make := (id, title, project, priority, due, done, created) => Task(id, title, project, priority, due, done, created))
  }

  function NewTasks(): Schema<NewTask> {
    Object4("NewTask",
      Required("title", Titles(), from := (t: NewTask) => t.title),
      Optional("project", ProjectNames(), from := (t: NewTask) => t.project, description := "Made when it does not exist"),
      Default("priority", Choice(PriorityNames), Normal, from := (t: NewTask) => t.priority),
      Optional("due", Times(), from := (t: NewTask) => t.due),
      make := (title, project, priority, due) => NewTask(title, project, priority, due))
  }

  function ManyNewTasks(): Schema<seq<NewTask>> { ListOf(NewTasks(), Some(MaxImport)) }

  function TaskChanges(): Schema<TaskChange> {
    Object4("TaskChange",
      Optional("title", Titles(), from := (c: TaskChange) => c.title),
      Optional("priority", Choice(PriorityNames), from := (c: TaskChange) => c.priority),
      Editable("due", Times(), from := (c: TaskChange) => c.due, description := "null removes it"),
      Optional("done", Bools(), from := (c: TaskChange) => c.done),
      make := (title, priority, due, done) => TaskChange(title, priority, due, done))
  }

  function TaskPages(): Schema<Page<Task>> { Pages("TaskPage", Tasks()) }

  function Projects(): Schema<seq<Project>> {
    ListOf(Object3("Project",
      Required("name", ProjectNames(), from := (p: Project) => p.name),
      Required("open", Nats(), from := (p: Project) => p.open),
      Required("done", Nats(), from := (p: Project) => p.done),
      make := (name, open, done) => Project(name, open, done)))
  }

  function Attachments(): Schema<Attachment> {
    Object3("Attachment",
      Required("id", Nats(), from := (a: Attachment) => a.id),
      Required("name", Strings(), from := (a: Attachment) => a.name),
      Required("size", Nats(), from := (a: Attachment) => a.size, description := "In bytes"),
      make := (id, name, size) => Attachment(id, name, size))
  }

  function StatisticsSchema(): Schema<Statistics> {
    Object6("Statistics",
      Required("open", Nats(), from := (s: Statistics) => s.open),
      Required("done", Nats(), from := (s: Statistics) => s.done),
      Optional("nextDue", Times(), from := (s: Statistics) => s.nextDue, description := "Of the open tasks"),
      Required("files", Nats(), from := (s: Statistics) => s.files),
      Required("size", Nats(), from := (s: Statistics) => s.size, description := "Of all files, in bytes"),
      Optional("meanSize", Nats(), from := (s: Statistics) => s.meanSize),
      make := (open, done, nextDue, files, size, meanSize) => Statistics(open, done, nextDue, files, size, meanSize))
  }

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

  function Accounts(): Schema<Account> {
    Object2("Account",
      Required("name", Strings(), from := (a: Account) => a.name),
      Required("token", Strings(), from := (a: Account) => a.token, description := "For the Authorization header"),
      make := (name, token) => Account(name, token))
  }

  function Counts(): Schema<nat> {
    Object1("Count", Required("count", Nats(), from := (n: nat) => n), make := n => n)
  }

  // Titles that passed have a character at least.
  lemma NewTasksHaveTitles(task: NewTask)
    ensures NewTasks().holds(task) ==> 1 <= |task.title| <= 200
  {}
}
