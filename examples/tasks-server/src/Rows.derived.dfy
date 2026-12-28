// Written by derive, from the datatypes in Rows.dfy. Change those, and run it again.
module TasksRowsDerived {
  import opened Std.Wrappers
  import opened TasksRows
  import opened Std.BoundedInts
  import opened TasksModel
  import S = Plus.Schema
  import T = Plus.Tables

  const AccountId := T.Col("accounts", "id", T.Nats()).Generated()
  const AccountName := T.Col("accounts", "name", T.Texts()).Unique()
  const AccountTokenHash := T.Col("accounts", "token_hash", T.Blobs()).Unique()
  const AccountCreated := T.Col("accounts", "created", T.Ints())
  const Accounts: T.Table<AccountRow> := T.Table4(
    "accounts",
    AccountId.From((x: AccountRow) => x.id),
    AccountName.From((x: AccountRow) => x.name),
    AccountTokenHash.From((x: AccountRow) => x.tokenHash),
    AccountCreated.From((x: AccountRow) => x.created),
    (id, name, tokenHash, created) => AccountRow.AccountRow(id, name, tokenHash, created))

  lemma AccountsIsCorrect()
    ensures T.CorrectFields(Accounts.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table4IsCorrect(
      "accounts",
      AccountId.From((x: AccountRow) => x.id),
      AccountName.From((x: AccountRow) => x.name),
      AccountTokenHash.From((x: AccountRow) => x.tokenHash),
      AccountCreated.From((x: AccountRow) => x.created),
      (id, name, tokenHash, created) => AccountRow.AccountRow(id, name, tokenHash, created));
  }

  const ProjectId := T.Col("projects", "id", T.Nats()).Generated()
  const ProjectAccount := T.Col("projects", "account", T.Nats()).References(AccountId, T.Cascade)
  const ProjectName := T.Col("projects", "name", T.Texts())
  const Projects: T.Table<ProjectRow> := T.Table3(
    "projects",
    ProjectId.From((x: ProjectRow) => x.id),
    ProjectAccount.From((x: ProjectRow) => x.account),
    ProjectName.From((x: ProjectRow) => x.name),
    (id, account, name) => ProjectRow.ProjectRow(id, account, name))

  lemma ProjectsIsCorrect()
    ensures T.CorrectFields(Projects.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table3IsCorrect(
      "projects",
      ProjectId.From((x: ProjectRow) => x.id),
      ProjectAccount.From((x: ProjectRow) => x.account),
      ProjectName.From((x: ProjectRow) => x.name),
      (id, account, name) => ProjectRow.ProjectRow(id, account, name));
  }

  const TaskId := T.Col("tasks", "id", T.Nats()).Generated()
  const TaskAccount := T.Col("tasks", "account", T.Nats()).References(AccountId, T.Cascade)
  const TaskProject := T.Col("tasks", "project", T.Nullable(T.Nats())).References(ProjectId, T.SetNull)
  const TaskTitle := T.Col("tasks", "title", T.Texts())
  const TaskPriority := T.Col("tasks", "priority", T.As(T.Ints(), OfRank, Rank))
  const TaskDue := T.Col("tasks", "due", T.Nullable(T.Ints()))
  const TaskDone := T.Col("tasks", "done", T.Bools())
  const TaskCreated := T.Col("tasks", "created", T.Ints())
  const Tasks: T.Table<TaskRow> := T.Table8(
    "tasks",
    TaskId.From((x: TaskRow) => x.id),
    TaskAccount.From((x: TaskRow) => x.account),
    TaskProject.From((x: TaskRow) => x.project),
    TaskTitle.From((x: TaskRow) => x.title),
    TaskPriority.From((x: TaskRow) => x.priority),
    TaskDue.From((x: TaskRow) => x.due),
    TaskDone.From((x: TaskRow) => x.done),
    TaskCreated.From((x: TaskRow) => x.created),
    (id, account, project, title, priority, due, done, created) => TaskRow.TaskRow(id, account, project, title, priority, due, done, created))

  lemma TasksIsCorrect()
    requires T.CorrectType(T.As(T.Ints(), OfRank, Rank))
    ensures T.CorrectFields(Tasks.fields)
  {
    T.SimpleTypesAreCorrect();
    T.NullableIsCorrect(T.Nats());
    T.NullableIsCorrect(T.Ints());
    T.Table8IsCorrect(
      "tasks",
      TaskId.From((x: TaskRow) => x.id),
      TaskAccount.From((x: TaskRow) => x.account),
      TaskProject.From((x: TaskRow) => x.project),
      TaskTitle.From((x: TaskRow) => x.title),
      TaskPriority.From((x: TaskRow) => x.priority),
      TaskDue.From((x: TaskRow) => x.due),
      TaskDone.From((x: TaskRow) => x.done),
      TaskCreated.From((x: TaskRow) => x.created),
      (id, account, project, title, priority, due, done, created) => TaskRow.TaskRow(id, account, project, title, priority, due, done, created));
  }

  function TaskChanges(x: TaskChange): (all: seq<T.Assignment>)
    ensures x.title.Some? ==> TaskTitle.To(x.title.value) in all
    ensures x.priority.Some? ==> TaskPriority.To(x.priority.value) in all
    ensures (x.due.Clear? ==> TaskDue.To(Option.None) in all) && (x.due.SetTo? ==> TaskDue.To(Option.Some(x.due.value)) in all)
    ensures x.done.Some? ==> TaskDone.To(x.done.value) in all
  {
    (if x.title.Some? then [TaskTitle.To(x.title.value)] else [])
    + (if x.priority.Some? then [TaskPriority.To(x.priority.value)] else [])
    + (if x.due.Clear? then [TaskDue.To(Option.None)] else if x.due.SetTo? then [TaskDue.To(Option.Some(x.due.value))] else [])
    + (if x.done.Some? then [TaskDone.To(x.done.value)] else [])
  }
}
