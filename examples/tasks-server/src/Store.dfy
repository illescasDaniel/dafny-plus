// The database of the task list: its tables, their history, and what the server does with them. Every function with a Plan
// is something that an endpoint does: a value, performed by the server in one transaction.
module TasksStore {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Plans
  import opened Plus.Tables
  import opened TasksModel
  import opened TasksRows
  import opened TasksRowsDerived
  import TasksSchemas
  import S = Plus.Schema
  import Plus.Db
  import Plus.Format
  import Plus.Hash
  import Plus.Hex
  import Plus.Http.Forms
  import Plus.Http.Sessions
  import Plus.Logins
  import Plus.Utf8

  // ---------------------------------------------------------------- tables

  // A row that is written is read back as the same, also with the priority as a number.
  lemma TaskRowsAreReadBack()
    ensures CorrectFields(Tasks.fields)
  {
    TasksIsCorrect();
  }

  // Written by hand, because one table has two kinds of rows, and a row has an Attachment inside.
  datatype FileRow = FileRow(task: nat, about: Attachment, content: seq<uint8>)

  const FileId := Col("files", "id", Nats()).Generated()
  const FileTask := Col("files", "task", Nats()).References(TaskId, Cascade)
  const FileName := Col("files", "name", Texts())
  const FileSize := Col("files", "size", Nats())
  const Content := Col("files", "content", Blobs())
  const Files: Table<FileRow> := Table5("files",
    FileId.From((f: FileRow) => f.about.id),
    FileTask.From((f: FileRow) => f.task),
    FileName.From((f: FileRow) => f.about.name),
    FileSize.From((f: FileRow) => f.about.size),
    Content.From((f: FileRow) => f.content),
    make := (id, task, name, size, content) => FileRow(task, Attachment(id, name, size), content))

  // The same table without the content: for lists and sums, which should not read whole files.
  const FileInfos: Table<Attachment> := Table3("files",
    FileId.From((a: Attachment) => a.id),
    FileName.From((a: Attachment) => a.name),
    FileSize.From((a: Attachment) => a.size),
    make := (id, name, size) => Attachment(id, name, size))

  const Migrations := [
    Db.Migration("tables", [CreateStatement(Accounts), CreateStatement(Projects), CreateStatement(Tasks)]),
    Db.Migration("indexes", [IndexStatement("projects_by_name", "projects", [ProjectAccount.About(), ProjectName.About()], true),
                             IndexStatement("tasks_by_account", "tasks", [TaskAccount.About(), TaskDone.About()])]),
    Db.Migration("files", [CreateStatement(Files), IndexStatement("files_by_task", "files", [FileTask.About()])])]
    + Logins.Migrations

  // ---------------------------------------------------------------- queries

  datatype Sorting = ByAge | ByDue | ByPriority

  datatype Filter = Filter(
    done: Option<bool>, project: Option<string>, search: Option<string>, dueBefore: Option<int>, sorting: Sorting)

  const Everything := Filter(None, None, None, None, ByAge)

  function TaskOf(row: (TaskRow, Option<ProjectRow>)): Task {
    var (t, project) := row;
    Task(t.id, t.title, if project.Some? then Some(project.value.name) else None, t.priority, t.due, t.done, t.created)
  }

  function OfAccount(account: nat): Query<(TaskRow, Option<ProjectRow>)> {
    LeftJoin(From(Tasks), Projects, TaskProject.Matches(ProjectId)).Where(TaskAccount.Is(account))
  }

  function Filtered<T>(query: Query<T>, filter: Filter): Query<T> {
    query.WhereSome(filter.done, TaskDone.Is).WhereSome(filter.project, ProjectName.Is)
         .WhereSome(filter.search, TaskTitle.Contains).WhereSome(filter.dueBefore, DueBefore)
  }

  function DueBefore(time: int): Condition { TaskDue.Below(Some(time)) }

  // Tasks of one account, never of another one: see OnlyOwnTasks.
  function TasksOf(account: nat, filter: Filter): Query<Task> {
    var query := Filtered(OfAccount(account), filter);
    var sorted := match filter.sorting
      case ByAge => query
      case ByDue => query.OrderBy(TaskDue.Ascending().EmptyLast())
      case ByPriority => query.OrderBy(TaskPriority.Descending());
    Map(sorted.OrderBy(TaskId.Ascending()), TaskOf)
  }

  // Every condition of the filter is added to "the account is this one", with AND.
  predicate Requires(condition: Condition, needed: Condition)
    decreases condition
  {
    condition == needed || (condition.And? && (Requires(condition.left, needed) || Requires(condition.right, needed)))
  }

  lemma OnlyOwnTasks(account: nat, filter: Filter)
    ensures Requires(TasksOf(account, filter).condition, TaskAccount.Is(account))
  {
    var own := TaskAccount.Is(account);
    var all := OfAccount(account);
    assert all.condition == own;
    var a := all.WhereSome(filter.done, TaskDone.Is);
    var b := a.WhereSome(filter.project, ProjectName.Is);
    var c := b.WhereSome(filter.search, TaskTitle.Contains);
    WhereSomeKeeps(all, filter.done, TaskDone.Is, own);
    WhereSomeKeeps(a, filter.project, ProjectName.Is, own);
    WhereSomeKeeps(b, filter.search, TaskTitle.Contains, own);
    WhereSomeKeeps(c, filter.dueBefore, DueBefore, own);
    assert TasksOf(account, filter).condition == Filtered(all, filter).condition;
  }

  lemma WhereSomeKeeps<T, V>(query: Query<T>, value: Option<V>, make: V -> Condition, needed: Condition)
    requires Requires(query.condition, needed) && needed.Compare?
    ensures Requires(query.WhereSome(value, make).condition, needed)
  {}

  // Files of one account, never of another one.
  function FilesOf<T>(account: nat, table: Table<T>, task: nat): Query<T> {
    AllFilesOf(account, table).Where(FileTask.Is(task))
  }

  function AllFilesOf<T>(account: nat, table: Table<T>): Query<T> {
    Map(Join(From(table), Tasks, FileTask.Matches(TaskId)).Where(TaskAccount.Is(account)).OrderBy(FileId.Ascending()),
        (row: (T, TaskRow)) => row.0)
  }

  function Own(account: nat, id: nat): Condition { TaskAccount.Is(account).AndAlso(TaskId.Is(id)) }

  // ---------------------------------------------------------------- accounts and logins

  // This server speaks plain HTTP on this machine. With HTTPS, leave out `secure := false`.
  const Policy := Sessions.Policy(secure := false)

  function HashOf(token: string): seq<uint8> { Hash.Sha256(Utf8.Encode(token)) }

  // Makes an account. Its token is told once, and never again: only its digest is kept.
  function Register(name: string): Plan<Account> {
    RandomBytes(32).Then((secret: seq<uint8>) =>
    var token := Hex.OfBytes(secret);
    Now().Then((now: int) =>
    Insert(Accounts, AccountRow(0, name, HashOf(token), now)).IfTaken("The name is taken.").Map((_: AccountRow) =>
    Account(name, token))))
  }

  function AccountOf(token: string): Plan<Option<string>> {
    First(Accounts.Where(AccountTokenHash.Is(HashOf(token)))).Map((found: Option<AccountRow>) =>
      if found.Some? then Some(Format.Nat(found.value.id)) else None)
  }

  // The token of a login, from a cookie, or that of an account.
  function WhoIs(token: string): Plan<Option<string>> {
    Logins.UserOf(token, Policy).Then((user: Option<string>) => if user.Some? then Done(user) else AccountOf(token))
  }

  // Ends in the token of the login, for a cookie.
  function LogIn(token: string, before: Option<string>): Plan<string> {
    AccountOf(token).Then((user: Option<string>) =>
      if user.None? then Stop(Unauthorized("This token is not known.")) else Logins.Begin(user.value, Policy, before))
  }

  function LogOut(account: nat, token: Option<string>): Plan<()> { Logins.End(token) }

  // Is the database there?
  const Health: Plan<()> := Exists(From(Accounts)).As(())

  // ---------------------------------------------------------------- tasks

  // Tells the pages of this account what happened, once it is certain, and ends in `value`.
  function Telling<T>(account: nat, happening: Happening, value: T): Plan<T> {
    Tell(Format.Nat(account), S.ToText(TasksSchemas.Happenings(), happening)).As(value)
  }

  // How many pages of `size` there are; an empty list has one.
  function ListTasks(account: nat, filter: Filter, page: S.Positive, size: S.Positive): Plan<S.Page<Task>> {
    Paged(TasksOf(account, filter), page, size)
  }

  function ReadTask(account: nat, id: nat): Plan<Task> {
    Find(TasksOf(account, Everything).Where(TaskId.Is(id)), "There is no such task.")
  }

  // The projects of an account by name, as far as they are known.
  type Known = map<string, nat>

  // The project with this name, made if there is none.
  function ProjectFor(account: nat, name: Option<string>, known: Known): Plan<(Known, Option<nat>)> {
    if name.None? then Done((known, None))
    else if name.value in known then Done((known, Some(known[name.value])))
    else
      First(Projects.Where(ProjectAccount.Is(account)).Where(ProjectName.Is(name.value))).Then((found: Option<ProjectRow>) =>
      (if found.Some? then Done(found.value) else Insert(Projects, ProjectRow(0, account, name.value))).Map((project: ProjectRow) =>
      (known[name.value := project.id], Some(project.id))))
  }

  function RowOf(account: nat, project: Option<nat>, task: NewTask, now: int): TaskRow {
    TaskRow(0, account, project, task.title, task.priority, task.due, false, now)
  }

  function AddTask(account: nat, task: NewTask): Plan<Task> {
    Now().Then((now: int) =>
    ProjectFor(account, task.project, map[]).Then((project: (Known, Option<nat>)) =>
    Insert(Tasks, RowOf(account, project.1, task, now)).Then((row: TaskRow) =>
    ReadTask(account, row.id).Then((added: Task) =>
    Telling(account, Added(added.id), added)))))
  }

  // Adds tasks, and the projects that they need: all of them, or none.
  function ImportTasks(account: nat, tasks: seq<NewTask>): Plan<nat> {
    Now().Then((now: int) =>
    Fold(tasks, (map[], []), (done: (Known, seq<TaskRow>), task: NewTask) =>
      ProjectFor(account, task.project, done.0).Map((project: (Known, Option<nat>)) =>
        (project.0, done.1 + [RowOf(account, project.1, task, now)])))).Then((done: (Known, seq<TaskRow>)) =>
    AddRows(account, done.1))
  }

  function AddRows(account: nat, rows: seq<TaskRow>): Plan<nat> {
    InsertAll(Tasks, rows).And(Telling<nat>(account, Many(|rows|), |rows|))
  }

  function Changes(change: TaskChange): seq<Assignment> {
    (if change.title.Some? then [TaskTitle.To(change.title.value)] else [])
    + (if change.priority.Some? then [TaskPriority.To(change.priority.value)] else [])
    + (match change.due case Keep => [] case Clear => [TaskDue.To(None)] case SetTo(time) => [TaskDue.To(Some(time))])
    + (if change.done.Some? then [TaskDone.To(change.done.value)] else [])
  }

  function ChangeTask(account: nat, id: nat, change: TaskChange): Plan<Task> {
    MustChange(Change(Tasks, Changes(change), Own(account, id)), "There is no such task.").And(
    ReadTask(account, id).Then((task: Task) =>
    Telling(account, Changed(id), task)))
  }

  function RemoveTask(account: nat, id: nat): Plan<()> {
    MustChange(DeleteWhere(Tasks, Own(account, id)), "There is no such task.").And(
    Telling(account, Removed(id), ()))
  }

  // ---------------------------------------------------------------- files

  function AttachFile(account: nat, id: nat, file: Forms.Part): Plan<Attachment> {
    Exists(Tasks.Where(Own(account, id))).Then((isThere: bool) =>
    Check(isThere, Missing("There is no such task.")).And(
    Insert(Files, FileRow(id, Attachment(0, file.fileName.GetOr("file"), |file.body|), file.body)).Then((row: FileRow) =>
    Telling(account, Changed(id), row.about))))
  }

  function ListFiles(account: nat, id: nat): Plan<seq<Attachment>> { All(FilesOf(account, FileInfos, id)) }

  function ReadFile(account: nat, id: nat, number: nat): Plan<FileRow> {
    Find(FilesOf(account, Files, id).Where(FileId.Is(number)), "There is no such file.")
  }

  // ---------------------------------------------------------------- numbers

  // Three questions, answered by the database without reading the tasks and files.
  function ReadStatistics(account: nat): Plan<Statistics> {
    var mine := Tasks.Where(TaskAccount.Is(account));
    Measured(mine.Where(TaskDone.Is(false)), Together(CountRows(), SmallestOf(TaskDue))).Then((open: (nat, Option<Option<int>>)) =>
    Count(mine).Then((all: nat) =>
    Measured(AllFilesOf(account, FileInfos), Together(CountRows(), Together(SumOf(FileSize), MeanOf(FileSize)))).Map(
      (files: (nat, (int, Option<Mean>))) =>
        Statistics(open.0, if open.0 <= all then all - open.0 else 0, open.1.GetOr(None), files.0, NatOf(files.1.0),
                   if files.1.1.Some? then Some(NatOf(files.1.1.value.Rounded(0))) else None))))
  }

  function NatOf(n: int): nat { if n < 0 then 0 else n }

  // Open and done tasks for each project, by name.
  function ListProjects(account: nat): Plan<seq<Project>> {
    var mine := Tasks.Where(TaskAccount.Is(account));
    All(Projects.Where(ProjectAccount.Is(account)).OrderBy(ProjectName.Ascending())).Then((projects: seq<ProjectRow>) =>
    All(CountBy(mine.Where(TaskDone.Is(false)), TaskProject)).Then((open: seq<(Option<nat>, nat)>) =>
    All(CountBy(mine.Where(TaskDone.Is(true)), TaskProject)).Map((done: seq<(Option<nat>, nat)>) =>
    var openOf, doneOf := CountsOf(open), CountsOf(done);
    seq(|projects|, i requires 0 <= i < |projects| =>
      Project(projects[i].name, NumberOf(openOf, projects[i].id), NumberOf(doneOf, projects[i].id))))))
  }

  function CountsOf(counts: seq<(Option<nat>, nat)>): map<Option<nat>, nat> {
    CountsFrom(counts, 0, map[])
  }

  function CountsFrom(counts: seq<(Option<nat>, nat)>, i: nat, done: map<Option<nat>, nat>): map<Option<nat>, nat>
    requires i <= |counts|
    decreases |counts| - i
  {
    if i == |counts| then done else CountsFrom(counts, i + 1, done[counts[i].0 := counts[i].1])
  }

  function NumberOf(counts: map<Option<nat>, nat>, project: nat): nat {
    if Some(project) in counts then counts[Some(project)] else 0
  }
}
