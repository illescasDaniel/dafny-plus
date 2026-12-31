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
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("title", S.StringsBetween(1, 200), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 200);
      S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "");
    }
    assert S.CorrectFields(S.One("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 50);
      S.OptionOfIsCorrect(S.StringsBetween(1, 50));
      S.OneIsCorrect("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("priority", PrioritySchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      PrioritySchemaIsCorrect();
      S.OneIsCorrect("priority", PrioritySchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("due", S.OptionOf(S.Times()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("due", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("done", S.Bools(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Bools(), Option.None, "");
    }
    assert S.CorrectFields(S.One("created", S.Times(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OneIsCorrect("created", S.Times(), Option.None, "");
    }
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
    assert S.CorrectFields(S.One("title", S.StringsBetween(1, 200), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 200);
      S.OneIsCorrect("title", S.StringsBetween(1, 200), Option.None, "");
    }
    assert S.CorrectFields(S.One("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "Made when it does not exist")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 50);
      S.OptionOfIsCorrect(S.StringsBetween(1, 50));
      S.OneIsCorrect("project", S.OptionOf(S.StringsBetween(1, 50)), Option.Some(Option.None), "Made when it does not exist");
    }
    assert S.CorrectFields(S.One("priority", PrioritySchema(), Option.Some(Normal), "")) by {
      S.SimpleSchemasAreCorrect();
      PrioritySchemaIsCorrect();
      S.OneIsCorrect("priority", PrioritySchema(), Option.Some(Normal), "");
    }
    assert S.CorrectFields(S.One("due", S.OptionOf(S.Times()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("due", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    }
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
    assert S.CorrectFields(S.One("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 200);
      S.OptionOfIsCorrect(S.StringsBetween(1, 200));
      S.OneIsCorrect("title", S.OptionOf(S.StringsBetween(1, 200)), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("priority", S.OptionOf(PrioritySchema()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      PrioritySchemaIsCorrect();
      S.OptionOfIsCorrect(PrioritySchema());
      S.OneIsCorrect("priority", S.OptionOf(PrioritySchema()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.OneEdit("due", S.Times(), "null removes it")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.EditableIsCorrect("due", S.Times(), "null removes it");
    }
    assert S.CorrectFields(S.One("done", S.OptionOf(S.Bools()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Bools());
      S.OneIsCorrect("done", S.OptionOf(S.Bools()), Option.Some(Option.None), "");
    }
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
    assert S.CorrectFields(S.One("name", S.StringsBetween(1, 50), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 50);
      S.OneIsCorrect("name", S.StringsBetween(1, 50), Option.None, "");
    }
    assert S.CorrectFields(S.One("open", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("open", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("done", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Nats(), Option.None, "");
    }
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
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("token", S.Strings(), Option.None, "For the Authorization header")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("token", S.Strings(), Option.None, "For the Authorization header");
    }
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
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("size", S.Nats(), Option.None, "In bytes")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("size", S.Nats(), Option.None, "In bytes");
    }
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
    assert S.CorrectFields(S.One("open", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("open", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("done", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("done", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("nextDue", S.OptionOf(S.Times()), Option.Some(Option.None), "Of the open tasks")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("nextDue", S.OptionOf(S.Times()), Option.Some(Option.None), "Of the open tasks");
    }
    assert S.CorrectFields(S.One("files", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("files", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("size", S.Nats(), Option.None, "Of all files, in bytes")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("size", S.Nats(), Option.None, "Of all files, in bytes");
    }
    assert S.CorrectFields(S.One("meanSize", S.OptionOf(S.Nats()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Nats());
      S.OneIsCorrect("meanSize", S.OptionOf(S.Nats()), Option.Some(Option.None), "");
    }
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

  const HappeningCases: seq<S.Case<Happening>> := [Happening_Ready(), Happening_Added(), Happening_Changed(), Happening_Removed(), Happening_Many()]

  function HappeningSchema(): S.Schema<Happening> { S.Union("Happening", "type", HappeningCases) }

  function Happening__Number(x: Happening): (i: nat)
    ensures i < 5
  {
    match x
    case Ready => 0
    case Added(_) => 1
    case Changed(_) => 2
    case Removed(_) => 3
    case Many(_) => 4
  }

  function Happening_Ready(): S.Case<Happening> {
    S.JustName("ready", Happening.Ready, (x: Happening) => x.Ready?, "")
  }

  lemma Happening_ReadyIsCorrect()
    ensures S.IsCase(Happening_Ready(), "type", "ready", Happening__Number, 0)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("ready", Happening.Ready, (x: Happening) => x.Ready?, "");
  }

  function Happening_Added(): S.Case<Happening> {
    S.CaseOf("added", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Added(a),
      (x: Happening) => if x.Added? then Option.Some(x.id) else Option.None, "")
  }

  lemma Happening_AddedIsCorrect()
    ensures S.IsCase(Happening_Added(), "type", "added", Happening__Number, 1)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("added", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Added(a),
      (x: Happening) => if x.Added? then Option.Some(x.id) else Option.None, "");
  }

  function Happening_Changed(): S.Case<Happening> {
    S.CaseOf("changed", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Changed(a),
      (x: Happening) => if x.Changed? then Option.Some(x.id) else Option.None, "")
  }

  lemma Happening_ChangedIsCorrect()
    ensures S.IsCase(Happening_Changed(), "type", "changed", Happening__Number, 2)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("changed", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Changed(a),
      (x: Happening) => if x.Changed? then Option.Some(x.id) else Option.None, "");
  }

  function Happening_Removed(): S.Case<Happening> {
    S.CaseOf("removed", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Removed(a),
      (x: Happening) => if x.Removed? then Option.Some(x.id) else Option.None, "")
  }

  lemma Happening_RemovedIsCorrect()
    ensures S.IsCase(Happening_Removed(), "type", "removed", Happening__Number, 3)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("removed", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Removed(a),
      (x: Happening) => if x.Removed? then Option.Some(x.id) else Option.None, "");
  }

  function Happening_Many(): S.Case<Happening> {
    S.CaseOf("many", S.One("count", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Many(a),
      (x: Happening) => if x.Many? then Option.Some(x.count) else Option.None, "")
  }

  lemma Happening_ManyIsCorrect()
    ensures S.IsCase(Happening_Many(), "type", "many", Happening__Number, 4)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("count", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("count", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("many", S.One("count", S.Nats(), Option.None, ""),
      (a: nat) => Happening.Many(a),
      (x: Happening) => if x.Many? then Option.Some(x.count) else Option.None, "");
  }

  lemma HappeningSchemaIsCorrect()
    ensures S.Correct(HappeningSchema()) && forall x :: !HappeningSchema().write(x).Null?
  {
    hide *;
    reveal HappeningCases, HappeningSchema;
    Happening_ReadyIsCorrect();
    Happening_AddedIsCorrect();
    Happening_ChangedIsCorrect();
    Happening_RemovedIsCorrect();
    Happening_ManyIsCorrect();
    S.MadeOfIsCorrect("Happening", "type", HappeningCases, ["ready", "added", "changed", "removed", "many"], Happening__Number);
  }

  const SortingNames := [("age", Sorting.ByAge), ("due", Sorting.ByDue), ("priority", Sorting.ByPriority)]

  function SortingSchema(): S.Schema<Sorting> { S.Choice(SortingNames) }

  lemma SortingSchemaIsCorrect()
    ensures S.Correct(SortingSchema())
  {
    S.ChoiceIsCorrect(SortingNames);
  }

  function FilterSchema(): S.Schema<Filter> {
    S.Object5(
      "Filter",
      S.Optional("done", S.Bools(), (x: Filter) => x.done),
      S.Optional("project", S.Strings(), (x: Filter) => x.project),
      S.Optional("search", S.StringsBetween(1, 100), (x: Filter) => x.search, "Part of the title"),
      S.Optional("dueBefore", S.Times(), (x: Filter) => x.dueBefore),
      S.Default("sort", SortingSchema(), ByAge, (x: Filter) => x.sorting),
      (done, project, search, dueBefore, sorting) => Filter.Filter(done, project, search, dueBefore, sorting))
  }

  lemma FilterSchemaIsCorrect()
    ensures S.Correct(FilterSchema())
  {
    assert S.CorrectFields(S.One("done", S.OptionOf(S.Bools()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Bools());
      S.OneIsCorrect("done", S.OptionOf(S.Bools()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("project", S.OptionOf(S.Strings()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Strings());
      S.OneIsCorrect("project", S.OptionOf(S.Strings()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("search", S.OptionOf(S.StringsBetween(1, 100)), Option.Some(Option.None), "Part of the title")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 100);
      S.OptionOfIsCorrect(S.StringsBetween(1, 100));
      S.OneIsCorrect("search", S.OptionOf(S.StringsBetween(1, 100)), Option.Some(Option.None), "Part of the title");
    }
    assert S.CorrectFields(S.One("dueBefore", S.OptionOf(S.Times()), Option.Some(Option.None), "")) by {
      S.SimpleSchemasAreCorrect();
      S.TimesIsCorrect();
      S.OptionOfIsCorrect(S.Times());
      S.OneIsCorrect("dueBefore", S.OptionOf(S.Times()), Option.Some(Option.None), "");
    }
    assert S.CorrectFields(S.One("sort", SortingSchema(), Option.Some(ByAge), "")) by {
      S.SimpleSchemasAreCorrect();
      SortingSchemaIsCorrect();
      S.OneIsCorrect("sort", SortingSchema(), Option.Some(ByAge), "");
    }
    S.Object5IsCorrect(
      "Filter",
      S.Optional("done", S.Bools(), (x: Filter) => x.done),
      S.Optional("project", S.Strings(), (x: Filter) => x.project),
      S.Optional("search", S.StringsBetween(1, 100), (x: Filter) => x.search, "Part of the title"),
      S.Optional("dueBefore", S.Times(), (x: Filter) => x.dueBefore),
      S.Default("sort", SortingSchema(), ByAge, (x: Filter) => x.sorting),
      (done, project, search, dueBefore, sorting) => Filter.Filter(done, project, search, dueBefore, sorting));
  }
}
