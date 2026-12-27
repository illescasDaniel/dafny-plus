// The database of the task list: tables, their history, and what the server does with them.
module TasksStore {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Tables
  import opened Plus.Db
  import opened TasksModel

  // ---------------------------------------------------------------- tables

  datatype AccountRow = AccountRow(id: int, name: string, tokenHash: seq<uint8>, created: int)
  datatype ProjectRow = ProjectRow(id: int, account: int, name: string)
  datatype TaskRow = TaskRow(
    id: int, account: int, project: Option<int>, title: string, priority: Priority, due: Option<int>, done: bool,
    created: int)

  const AccountId := Col("accounts", "id", Ints()).Generated()
  const AccountName := Col("accounts", "name", Texts()).Unique()
  const TokenHash := Col("accounts", "token_hash", Blobs()).Unique()
  const AccountCreated := Col("accounts", "created", Ints())

  function AccountTable(): Table<AccountRow> {
    Table4("accounts", AccountId, AccountName, TokenHash, AccountCreated,
           (id: int, name: string, hash: seq<uint8>, created: int) => AccountRow(id, name, hash, created),
           (a: AccountRow) => (a.id, a.name, a.tokenHash, a.created))
  }

  const ProjectId := Col("projects", "id", Ints()).Generated()
  const ProjectAccount := Col("projects", "account", Ints()).References(AccountId, Cascade)
  const ProjectName := Col("projects", "name", Texts())

  function ProjectTable(): Table<ProjectRow> {
    Table3("projects", ProjectId, ProjectAccount, ProjectName,
           (id: int, account: int, name: string) => ProjectRow(id, account, name),
           (p: ProjectRow) => (p.id, p.account, p.name))
  }

  // As numbers, so that the database can sort by priority.
  function Rank(p: Priority): int { match p case Low => 0 case Normal => 1 case High => 2 }
  function OfRank(n: int): Priority { if n <= 0 then Low else if n == 1 then Normal else High }

  const TaskId := Col("tasks", "id", Ints()).Generated()
  const TaskAccount := Col("tasks", "account", Ints()).References(AccountId, Cascade)
  const TaskProject := Col("tasks", "project", Nullable(Ints())).References(ProjectId, SetNull)
  const Title := Col("tasks", "title", Texts())
  const Priority_ := Col("tasks", "priority", As(Ints(), OfRank, Rank))
  const Due := Col("tasks", "due", Nullable(Ints()))
  const Done := Col("tasks", "done", Bools())
  const TaskCreated := Col("tasks", "created", Ints())

  function TaskTable(): Table<TaskRow> {
    Table8("tasks", TaskId, TaskAccount, TaskProject, Title, Priority_, Due, Done, TaskCreated,
           (id: int, account: int, project: Option<int>, title: string, priority: Priority, due: Option<int>, done: bool,
            created: int) => TaskRow(id, account, project, title, priority, due, done, created),
           (t: TaskRow) => (t.id, t.account, t.project, t.title, t.priority, t.due, t.done, t.created))
  }

  function Migrations(): seq<Migration> {
    [Migration("tables", [CreateStatement(AccountTable()), CreateStatement(ProjectTable()), CreateStatement(TaskTable())]),
     Migration("indexes", [IndexStatement("projects_by_name", "projects", [ProjectAccount.ref, ProjectName.ref], true),
                           IndexStatement("tasks_by_account", "tasks", [TaskAccount.ref, Done.ref])])]
  }

  // ---------------------------------------------------------------- queries

  datatype Sorting = ByAge | ByDue | ByPriority

  datatype Filter = Filter(
    done: Option<bool>, project: Option<string>, search: Option<string>, dueBefore: Option<int>, sorting: Sorting)

  const Everything := Filter(None, None, None, None, ByAge)

  function TaskOf(row: (TaskRow, Option<ProjectRow>)): Task {
    var (t, project) := row;
    Task(if t.id < 0 then 0 else t.id, t.title, if project.Some? then Some(project.value.name) else None, t.priority,
         t.due, t.done, t.created)
  }

  function OfAccount(account: int): Query<(TaskRow, Option<ProjectRow>)> {
    LeftJoin(From(TaskTable()), ProjectTable(), TaskProject.Matches(ProjectId)).Where(TaskAccount.Is(account))
  }

  function Filtered<T>(query: Query<T>, filter: Filter): Query<T> {
    query.WhereSome(filter.done, Done.Is).WhereSome(filter.project, ProjectName.Is)
         .WhereSome(filter.search, Title.Contains).WhereSome(filter.dueBefore, DueBefore)
  }

  function DueBefore(time: int): Condition { Due.Below(Some(time)) }

  // Tasks of one account, never of another one: see OnlyOwnTasks.
  function TasksOf(account: int, filter: Filter): Query<Task> {
    var query := Filtered(OfAccount(account), filter);
    var sorted := match filter.sorting
      case ByAge => query
      case ByDue => query.OrderBy(Due.Ascending().EmptyLast())
      case ByPriority => query.OrderBy(Priority_.Descending());
    Map(sorted.OrderBy(TaskId.Ascending()), TaskOf)
  }

  // Every condition of the filter is added to "the account is this one", with AND.
  predicate Requires(condition: Condition, needed: Condition)
    decreases condition
  {
    condition == needed || (condition.And? && (Requires(condition.left, needed) || Requires(condition.right, needed)))
  }

  lemma OnlyOwnTasks(account: int, filter: Filter)
    ensures Requires(TasksOf(account, filter).condition, TaskAccount.Is(account))
  {
    var own := TaskAccount.Is(account);
    var all := OfAccount(account);
    assert all.condition == own;
    var a := all.WhereSome(filter.done, Done.Is);
    var b := a.WhereSome(filter.project, ProjectName.Is);
    var c := b.WhereSome(filter.search, Title.Contains);
    WhereSomeKeeps(all, filter.done, Done.Is, own);
    WhereSomeKeeps(a, filter.project, ProjectName.Is, own);
    WhereSomeKeeps(b, filter.search, Title.Contains, own);
    WhereSomeKeeps(c, filter.dueBefore, DueBefore, own);
    assert TasksOf(account, filter).condition == Filtered(all, filter).condition;
  }

  lemma WhereSomeKeeps<T, V>(query: Query<T>, value: Option<V>, make: V -> Condition, needed: Condition)
    requires Requires(query.condition, needed) && needed.Compare?
    ensures Requires(query.WhereSome(value, make).condition, needed)
  {}

  // ---------------------------------------------------------------- work

  method ProjectFor(session: Session, account: int, name: Option<string>) returns (r: Result<Option<int>, Error>) {
    if name.None? { return Success(None); }
    var found :- First(session, From(ProjectTable()).Where(ProjectAccount.Is(account)).Where(ProjectName.Is(name.value)));
    if found.Some? { return Success(Some(found.value.id)); }
    var made :- Insert(session, ProjectTable(), ProjectRow(0, account, name.value));
    return Success(Some(made.id));
  }

  // Adds tasks, and the projects that they need: all of them, or none.
  class Add extends Work<int> {
    const account: int
    const tasks: seq<NewTask>
    const now: int
    constructor (account: int, tasks: seq<NewTask>, now: int) {
      this.account, this.tasks, this.now := account, tasks, now;
    }

    // Returns the id of the last one.
    method Do(session: Session) returns (r: Result<int, Error>)
      decreases *
    {
      var known: map<string, Option<int>> := map[];
      var rows: seq<TaskRow> := [];
      for i := 0 to |tasks| {
        var task := tasks[i];
        var project := None;
        if task.project.Some? {
          if task.project.value !in known {
            var id :- ProjectFor(session, account, task.project);
            known := known[task.project.value := id];
          }
          project := known[task.project.value];
        }
        rows := rows + [TaskRow(0, account, project, task.title, task.priority, task.due, false, now)];
      }
      if rows == [] { return Success(0); }
      var _ :- InsertAll(session, TaskTable(), rows[..|rows| - 1]);
      var last :- Insert(session, TaskTable(), rows[|rows| - 1]);
      return Success(last.id);
    }
  }

  function Changes(change: TaskChange): seq<Assignment> {
    (if change.title.Some? then [Title.To(change.title.value)] else [])
    + (if change.priority.Some? then [Priority_.To(change.priority.value)] else [])
    + (match change.due case Keep => [] case Clear => [Due.To(None)] case SetTo(time) => [Due.To(Some(time))])
    + (if change.done.Some? then [Done.To(change.done.value)] else [])
  }

  function Own(account: int, id: int): Condition { TaskAccount.Is(account).AndAlso(TaskId.Is(id)) }

  // Open and done tasks for each project, by name.
  method ProjectList(session: Session, account: int) returns (r: Result<seq<Project>, Error>) {
    var projects :- All(session, From(ProjectTable()).Where(ProjectAccount.Is(account)).OrderBy(ProjectName.Ascending()));
    var mine := From(TaskTable()).Where(TaskAccount.Is(account));
    var open :- All(session, CountBy(mine.Where(Done.Is(false)), TaskProject));
    var done :- All(session, CountBy(mine.Where(Done.Is(true)), TaskProject));
    var openOf := ByProject(open);
    var doneOf := ByProject(done);
    return Success(seq(|projects|, i requires 0 <= i < |projects| =>
      var id := projects[i].id;
      Project(projects[i].name, if id in openOf then openOf[id] else 0, if id in doneOf then doneOf[id] else 0)));
  }

  method ByProject(counts: seq<(Option<int>, nat)>) returns (r: map<int, nat>) {
    r := map[];
    for i := 0 to |counts| {
      if counts[i].0.Some? { r := r[counts[i].0.value := counts[i].1]; }
    }
  }
}
