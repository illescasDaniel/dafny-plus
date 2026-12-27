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

  datatype TaskPage = TaskPage(items: seq<Task>, page: nat, pages: nat, total: nat)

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
    Object7("Task", Required("id", Nats()), Required("title", Titles()), Optional("project", ProjectNames()),
            Required("priority", Choice(PriorityNames)), Optional("due", Times()), Required("done", Bools()),
            Required("created", Times()),
            (id: nat, title: string, project: Option<string>, priority: Priority, due: Option<int>, done: bool,
             created: int) => Task(id, title, project, priority, due, done, created),
            (t: Task) => (t.id, t.title, t.project, t.priority, t.due, t.done, t.created))
  }

  function NewTasks(): Schema<NewTask> {
    Object4("NewTask", Required("title", Titles()), Optional("project", ProjectNames(), "Made when it does not exist"),
            Default("priority", Choice(PriorityNames), Normal), Optional("due", Times()),
            (title: string, project: Option<string>, priority: Priority, due: Option<int>) =>
              NewTask(title, project, priority, due),
            (t: NewTask) => (t.title, t.project, t.priority, t.due))
  }

  function ManyNewTasks(): Schema<seq<NewTask>> { ListOf(NewTasks(), Some(MaxImport)) }

  function TaskChanges(): Schema<TaskChange> {
    Object4("TaskChange", Optional("title", Titles()), Optional("priority", Choice(PriorityNames)),
            Editable("due", Times(), "null removes it"), Optional("done", Bools()),
            (title: Option<string>, priority: Option<Priority>, due: Edit<int>, done: Option<bool>) =>
              TaskChange(title, priority, due, done),
            (c: TaskChange) => (c.title, c.priority, c.due, c.done))
  }

  function TaskPages(): Schema<TaskPage> {
    Object4("TaskPage", Required("items", ListOf(Tasks())), Required("page", Nats()), Required("pages", Nats()),
            Required("total", Nats(), "In all pages"),
            (items: seq<Task>, page: nat, pages: nat, total: nat) => TaskPage(items, page, pages, total),
            (p: TaskPage) => (p.items, p.page, p.pages, p.total))
  }

  function Projects(): Schema<seq<Project>> {
    ListOf(Object3("Project", Required("name", ProjectNames()), Required("open", Nats()), Required("done", Nats()),
                   (name: string, open: nat, done: nat) => Project(name, open, done),
                   (p: Project) => (p.name, p.open, p.done)))
  }

  function Attachments(): Schema<Attachment> {
    Object3("Attachment", Required("id", Nats()), Required("name", Strings()), Required("size", Nats(), "In bytes"),
            (id: nat, name: string, size: nat) => Attachment(id, name, size), (a: Attachment) => (a.id, a.name, a.size))
  }

  function StatisticsSchema(): Schema<Statistics> {
    Object6("Statistics", Required("open", Nats()), Required("done", Nats()), Optional("nextDue", Times(), "Of the open tasks"),
            Required("files", Nats()), Required("size", Nats(), "Of all files, in bytes"), Optional("meanSize", Nats()),
            (open: nat, done: nat, due: Option<int>, files: nat, size: nat, mean: Option<nat>) =>
              Statistics(open, done, due, files, size, mean),
            (s: Statistics) => (s.open, s.done, s.nextDue, s.files, s.size, s.meanSize))
  }

  function Happenings(): Schema<Happening> {
    Object2("Happening", Required("what", Choice([("added", 0), ("changed", 1), ("removed", 2), ("many", 3), ("ready", 4)])),
            Required("number", Nats(), "Of the task, or how many there are"),
            (what: int, n: nat) =>
              if what == 0 then Added(n) else if what == 1 then Changed(n) else if what == 2 then Removed(n) else if what == 3 then Many(n) else Ready,
            (h: Happening) => match h case Added(n) => (0, n) case Changed(n) => (1, n) case Removed(n) => (2, n)
                                      case Many(n) => (3, n) case Ready => (4, 0))
  }

  function Tokens(): Schema<string> {
    Object1("Token", Required("token", StringsBetween(1, 200)), (token: string) => token, (token: string) => token)
  }

  function NewAccounts(): Schema<string> {
    Object1("NewAccount", Required("name", StringsBetween(1, 50)), (name: string) => name, (name: string) => name)
  }

  function Accounts(): Schema<Account> {
    Object2("Account", Required("name", Strings()), Required("token", Strings(), "For the Authorization header"),
            (name: string, token: string) => Account(name, token), (a: Account) => (a.name, a.token))
  }

  function Counts(): Schema<nat> {
    Object1("Count", Required("count", Nats()), (n: nat) => n, (n: nat) => n)
  }

  // Titles that passed have a character at least.
  lemma NewTasksHaveTitles(task: NewTask)
    ensures NewTasks().holds(task) ==> 1 <= |task.title| <= 200
  {}
}
