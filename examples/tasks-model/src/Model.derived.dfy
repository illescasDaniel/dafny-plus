// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module TasksModelDerived {
  import opened Std.Wrappers
  import opened TasksModel
  import S = Plus.Schema

  const PriorityNames := [("low", Priority.Low), ("normal", Priority.Normal), ("high", Priority.High)]

  function PrioritySchema(): S.Schema<Priority> { S.Choice(PriorityNames) }

  lemma PrioritySchemaIsCorrect()
    ensures S.Correct(PrioritySchema())
  {
    S.ChoiceIsCorrect(PriorityNames);
  }

  function TaskSchema(): S.Schema<Task> {
    S.Object7(
      "Task",
      S.Required("id", S.Nats(), (x: Task) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Task) => x.title),
      S.Optional("project", S.StringsBetween(1, 50), (x: Task) => x.project),
      S.Required("priority", PrioritySchema(), (x: Task) => x.priority),
      S.Optional("due", S.Times(), (x: Task) => x.due),
      S.Required("done", S.Bools(), (x: Task) => x.done),
      S.Required("created", S.Times(), (x: Task) => x.created),
      (id, title, project, priority, due, done, created) => Task.Task(id, title, project, priority, due, done, created))
  }

  lemma TaskSchemaIsCorrect()
    ensures S.Correct(TaskSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "");
    S.BetweenIsCorrect(0, 0, 1, 50);
    S.OptionOfIsCorrect(S.StringsBetween(1, 50));
    S.OneIsCorrect("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "");
    PrioritySchemaIsCorrect();
    S.OneIsCorrect("priority", PrioritySchema(), Option.None, "");
    S.TimesIsCorrect();
    S.OptionOfIsCorrect(S.Times());
    S.OneIsCorrect("due", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    S.OneIsCorrect("done", S.Bools(), Option.None, "");
    S.OneIsCorrect("created", S.Times(), Option.None, "");
    S.Object7IsCorrect(
      "Task",
      S.Required("id", S.Nats(), (x: Task) => x.id),
      S.Required("title", S.StringsBetween(1, 200), (x: Task) => x.title),
      S.Optional("project", S.StringsBetween(1, 50), (x: Task) => x.project),
      S.Required("priority", PrioritySchema(), (x: Task) => x.priority),
      S.Optional("due", S.Times(), (x: Task) => x.due),
      S.Required("done", S.Bools(), (x: Task) => x.done),
      S.Required("created", S.Times(), (x: Task) => x.created),
      (id, title, project, priority, due, done, created) => Task.Task(id, title, project, priority, due, done, created));
  }

  function NewTaskSchema(): S.Schema<NewTask> {
    S.Object4(
      "NewTask",
      S.Required("title", S.StringsBetween(1, 200), (x: NewTask) => x.title),
      S.Optional("project", S.StringsBetween(1, 50), (x: NewTask) => x.project, "Made when it does not exist"),
      S.Default("priority", PrioritySchema(), Normal, (x: NewTask) => x.priority),
      S.Optional("due", S.Times(), (x: NewTask) => x.due),
      (title, project, priority, due) => NewTask.NewTask(title, project, priority, due))
  }

  lemma NewTaskSchemaIsCorrect()
    ensures S.Correct(NewTaskSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "");
    S.BetweenIsCorrect(0, 0, 1, 50);
    S.OptionOfIsCorrect(S.StringsBetween(1, 50));
    S.OneIsCorrect("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "Made when it does not exist");
    PrioritySchemaIsCorrect();
    S.OneIsCorrect("priority", PrioritySchema(), Option.Some(Normal), "");
    S.TimesIsCorrect();
    S.OptionOfIsCorrect(S.Times());
    S.OneIsCorrect("due", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    S.Object4IsCorrect(
      "NewTask",
      S.Required("title", S.StringsBetween(1, 200), (x: NewTask) => x.title),
      S.Optional("project", S.StringsBetween(1, 50), (x: NewTask) => x.project, "Made when it does not exist"),
      S.Default("priority", PrioritySchema(), Normal, (x: NewTask) => x.priority),
      S.Optional("due", S.Times(), (x: NewTask) => x.due),
      (title, project, priority, due) => NewTask.NewTask(title, project, priority, due));
  }

  function TaskChangeSchema(): S.Schema<TaskChange> {
    S.Object4(
      "TaskChange",
      S.Optional("title", S.StringsBetween(1, 200), (x: TaskChange) => x.title),
      S.Optional("priority", PrioritySchema(), (x: TaskChange) => x.priority),
      S.Editable("due", S.Times(), (x: TaskChange) => x.due, "null removes it"),
      S.Optional("done", S.Bools(), (x: TaskChange) => x.done),
      (title, priority, due, done) => TaskChange.TaskChange(title, priority, due, done))
  }

  lemma TaskChangeSchemaIsCorrect()
    ensures S.Correct(TaskChangeSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 200);
    S.OptionOfIsCorrect(S.StringsBetween(1, 200));
    S.OneIsCorrect("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "");
    PrioritySchemaIsCorrect();
    S.OptionOfIsCorrect(PrioritySchema());
    S.OneIsCorrect("priority", S.OptionOf(PrioritySchema()), Option.Some(Option.None), "");
    S.TimesIsCorrect();
    S.EditableIsCorrect("due", S.Times(), "null removes it");
    S.OptionOfIsCorrect(S.Bools());
    S.OneIsCorrect("done", S.OptionOf(S.Bools()), Option.Some(Option.None), "");
    S.Object4IsCorrect(
      "TaskChange",
      S.Optional("title", S.StringsBetween(1, 200), (x: TaskChange) => x.title),
      S.Optional("priority", PrioritySchema(), (x: TaskChange) => x.priority),
      S.Editable("due", S.Times(), (x: TaskChange) => x.due, "null removes it"),
      S.Optional("done", S.Bools(), (x: TaskChange) => x.done),
      (title, priority, due, done) => TaskChange.TaskChange(title, priority, due, done));
  }

  function ProjectSchema(): S.Schema<Project> {
    S.Object3(
      "Project",
      S.Required("name", S.StringsBetween(1, 50), (x: Project) => x.name),
      S.Required("open", S.Nats(), (x: Project) => x.open),
      S.Required("done", S.Nats(), (x: Project) => x.done),
      (name, open, done) => Project.Project(name, open, done))
  }

  lemma ProjectSchemaIsCorrect()
    ensures S.Correct(ProjectSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 50);
    S.OneIsCorrect("name", S.StringsBetween(1, 50), Option.None, "");
    S.OneIsCorrect("open", S.Nats(), Option.None, "");
    S.OneIsCorrect("done", S.Nats(), Option.None, "");
    S.Object3IsCorrect(
      "Project",
      S.Required("name", S.StringsBetween(1, 50), (x: Project) => x.name),
      S.Required("open", S.Nats(), (x: Project) => x.open),
      S.Required("done", S.Nats(), (x: Project) => x.done),
      (name, open, done) => Project.Project(name, open, done));
  }

  function AccountSchema(): S.Schema<Account> {
    S.Object2(
      "Account",
      S.Required("name", S.Strings(), (x: Account) => x.name),
      S.Required("token", S.Strings(), (x: Account) => x.token, "For the Authorization header"),
      (name, token) => Account.Account(name, token))
  }

  lemma AccountSchemaIsCorrect()
    ensures S.Correct(AccountSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("name", S.Strings(), Option.None, "");
    S.OneIsCorrect("token", S.Strings(), Option.None, "For the Authorization header");
    S.Object2IsCorrect(
      "Account",
      S.Required("name", S.Strings(), (x: Account) => x.name),
      S.Required("token", S.Strings(), (x: Account) => x.token, "For the Authorization header"),
      (name, token) => Account.Account(name, token));
  }

  function AttachmentSchema(): S.Schema<Attachment> {
    S.Object3(
      "Attachment",
      S.Required("id", S.Nats(), (x: Attachment) => x.id),
      S.Required("name", S.Strings(), (x: Attachment) => x.name),
      S.Required("size", S.Nats(), (x: Attachment) => x.size, "In bytes"),
      (id, name, size) => Attachment.Attachment(id, name, size))
  }

  lemma AttachmentSchemaIsCorrect()
    ensures S.Correct(AttachmentSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.OneIsCorrect("name", S.Strings(), Option.None, "");
    S.OneIsCorrect("size", S.Nats(), Option.None, "In bytes");
    S.Object3IsCorrect(
      "Attachment",
      S.Required("id", S.Nats(), (x: Attachment) => x.id),
      S.Required("name", S.Strings(), (x: Attachment) => x.name),
      S.Required("size", S.Nats(), (x: Attachment) => x.size, "In bytes"),
      (id, name, size) => Attachment.Attachment(id, name, size));
  }

  function StatisticsSchema(): S.Schema<Statistics> {
    S.Object6(
      "Statistics",
      S.Required("open", S.Nats(), (x: Statistics) => x.open),
      S.Required("done", S.Nats(), (x: Statistics) => x.done),
      S.Optional("nextDue", S.Times(), (x: Statistics) => x.nextDue, "Of the open tasks"),
      S.Required("files", S.Nats(), (x: Statistics) => x.files),
      S.Required("size", S.Nats(), (x: Statistics) => x.size, "Of all files, in bytes"),
      S.Optional("meanSize", S.Nats(), (x: Statistics) => x.meanSize),
      (open, done, nextDue, files, size, meanSize) => Statistics.Statistics(open, done, nextDue, files, size, meanSize))
  }

  lemma StatisticsSchemaIsCorrect()
    ensures S.Correct(StatisticsSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("open", S.Nats(), Option.None, "");
    S.OneIsCorrect("done", S.Nats(), Option.None, "");
    S.TimesIsCorrect();
    S.OptionOfIsCorrect(S.Times());
    S.OneIsCorrect("nextDue", S.OptionOf(S.Times()), Option.Some(Option.None), "Of the open tasks");
    S.OneIsCorrect("files", S.Nats(), Option.None, "");
    S.OneIsCorrect("size", S.Nats(), Option.None, "Of all files, in bytes");
    S.OptionOfIsCorrect(S.Nats());
    S.OneIsCorrect("meanSize", S.OptionOf(S.Nats()), Option.Some(Option.None), "");
    S.Object6IsCorrect(
      "Statistics",
      S.Required("open", S.Nats(), (x: Statistics) => x.open),
      S.Required("done", S.Nats(), (x: Statistics) => x.done),
      S.Optional("nextDue", S.Times(), (x: Statistics) => x.nextDue, "Of the open tasks"),
      S.Required("files", S.Nats(), (x: Statistics) => x.files),
      S.Required("size", S.Nats(), (x: Statistics) => x.size, "Of all files, in bytes"),
      S.Optional("meanSize", S.Nats(), (x: Statistics) => x.meanSize),
      (open, done, nextDue, files, size, meanSize) => Statistics.Statistics(open, done, nextDue, files, size, meanSize));
  }
}
