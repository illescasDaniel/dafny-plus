// Written by derive, from the datatypes in Commands.dfy. Change those, and run it again.
module TasksCommandsDerived {
  import opened Std.Wrappers
  import opened TasksCommands
  import opened TasksModel
  import opened TasksModelDerived
  import S = Plus.Schema

  const CommandCases: seq<S.Case<Command>> := [Command_Register(), Command_Add(), Command_List(), Command_Show(), Command_Done(), Command_Undo(), Command_Remove(), Command_Projects(), Command_Statistics(), Command_Attach(), Command_Files(), Command_Fetch(), Command_Watch(), Command_Export(), Command_Import()]

  function CommandSchema(): S.Schema<Command> { S.Union("Command", "type", CommandCases) }

  function Command__Number(x: Command): (i: nat)
    ensures i < 15
  {
    match x
    case Register(_) => 0
    case Add(_) => 1
    case List(_) => 2
    case Show(_) => 3
    case Done(_) => 4
    case Undo(_) => 5
    case Remove(_) => 6
    case Projects => 7
    case Statistics => 8
    case Attach(_, _) => 9
    case Files(_) => 10
    case Fetch(_, _) => 11
    case Watch(_) => 12
    case Export => 13
    case Import => 14
  }

  function Command_Register(): S.Case<Command> {
    S.CaseOf("register", S.One("name", S.Strings(), Option.None, ""),
      (a: string) => Command.Register(a),
      (x: Command) => if x.Register? then Option.Some(x.name) else Option.None, "make an account and print its token")
  }

  lemma Command_RegisterIsCorrect()
    ensures S.IsCase(Command_Register(), "type", "register", Command__Number, 0)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    S.CaseIsCorrect("register", S.One("name", S.Strings(), Option.None, ""),
      (a: string) => Command.Register(a),
      (x: Command) => if x.Register? then Option.Some(x.name) else Option.None, "make an account and print its token");
  }

  function Command_Add(): S.Case<Command> {
    S.CaseOf("add", S.One("task", NewTaskSchema(), Option.None, ""),
      (a: NewTask) => Command.Add(a),
      (x: Command) => if x.Add? then Option.Some(x.task) else Option.None, "add a task")
  }

  lemma Command_AddIsCorrect()
    requires S.Correct(NewTaskSchema())
    requires forall x :: !NewTaskSchema().write(x).Null?
    ensures S.IsCase(Command_Add(), "type", "add", Command__Number, 1)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("task", NewTaskSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("task", NewTaskSchema(), Option.None, "");
    }
    S.CaseIsCorrect("add", S.One("task", NewTaskSchema(), Option.None, ""),
      (a: NewTask) => Command.Add(a),
      (x: Command) => if x.Add? then Option.Some(x.task) else Option.None, "add a task");
  }

  function Command_List(): S.Case<Command> {
    S.CaseOf("list", S.One("filter", FilterSchema(), Option.None, ""),
      (a: Filter) => Command.List(a),
      (x: Command) => if x.List? then Option.Some(x.filter) else Option.None, "all tasks, or those that are like this")
  }

  lemma Command_ListIsCorrect()
    requires S.Correct(FilterSchema())
    requires forall x :: !FilterSchema().write(x).Null?
    ensures S.IsCase(Command_List(), "type", "list", Command__Number, 2)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("filter", FilterSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("filter", FilterSchema(), Option.None, "");
    }
    S.CaseIsCorrect("list", S.One("filter", FilterSchema(), Option.None, ""),
      (a: Filter) => Command.List(a),
      (x: Command) => if x.List? then Option.Some(x.filter) else Option.None, "all tasks, or those that are like this");
  }

  function Command_Show(): S.Case<Command> {
    S.CaseOf("show", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Show(a),
      (x: Command) => if x.Show? then Option.Some(x.id) else Option.None, "")
  }

  lemma Command_ShowIsCorrect()
    ensures S.IsCase(Command_Show(), "type", "show", Command__Number, 3)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("show", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Show(a),
      (x: Command) => if x.Show? then Option.Some(x.id) else Option.None, "");
  }

  function Command_Done(): S.Case<Command> {
    S.CaseOf("done", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Done(a),
      (x: Command) => if x.Done? then Option.Some(x.id) else Option.None, "")
  }

  lemma Command_DoneIsCorrect()
    ensures S.IsCase(Command_Done(), "type", "done", Command__Number, 4)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("done", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Done(a),
      (x: Command) => if x.Done? then Option.Some(x.id) else Option.None, "");
  }

  function Command_Undo(): S.Case<Command> {
    S.CaseOf("undo", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Undo(a),
      (x: Command) => if x.Undo? then Option.Some(x.id) else Option.None, "")
  }

  lemma Command_UndoIsCorrect()
    ensures S.IsCase(Command_Undo(), "type", "undo", Command__Number, 5)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("undo", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Undo(a),
      (x: Command) => if x.Undo? then Option.Some(x.id) else Option.None, "");
  }

  function Command_Remove(): S.Case<Command> {
    S.CaseOf("remove", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Remove(a),
      (x: Command) => if x.Remove? then Option.Some(x.id) else Option.None, "")
  }

  lemma Command_RemoveIsCorrect()
    ensures S.IsCase(Command_Remove(), "type", "remove", Command__Number, 6)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("remove", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Remove(a),
      (x: Command) => if x.Remove? then Option.Some(x.id) else Option.None, "");
  }

  function Command_Projects(): S.Case<Command> {
    S.JustName("projects", Command.Projects, (x: Command) => x.Projects?, "each with how many tasks are open and done")
  }

  lemma Command_ProjectsIsCorrect()
    ensures S.IsCase(Command_Projects(), "type", "projects", Command__Number, 7)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("projects", Command.Projects, (x: Command) => x.Projects?, "each with how many tasks are open and done");
  }

  function Command_Statistics(): S.Case<Command> {
    S.JustName("statistics", Command.Statistics, (x: Command) => x.Statistics?, "")
  }

  lemma Command_StatisticsIsCorrect()
    ensures S.IsCase(Command_Statistics(), "type", "statistics", Command__Number, 8)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("statistics", Command.Statistics, (x: Command) => x.Statistics?, "");
  }

  function Command_Attach(): S.Case<Command> {
    S.CaseOf("attach", S.Both(S.One("id", S.Nats(), Option.None, ""), S.One("file", S.Strings(), Option.None, "")),
      (a: (nat, string)) => Command.Attach(a.0, a.1),
      (x: Command) => if x.Attach? then Option.Some((x.id, x.file)) else Option.None, "add a file to a task")
  }

  lemma Command_AttachIsCorrect()
    ensures S.IsCase(Command_Attach(), "type", "attach", Command__Number, 9)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("file", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("file", S.Strings(), Option.None, "");
    }
    S.BothIsCorrect(S.One("id", S.Nats(), Option.None, ""), S.One("file", S.Strings(), Option.None, ""));
    S.CaseIsCorrect("attach", S.Both(S.One("id", S.Nats(), Option.None, ""), S.One("file", S.Strings(), Option.None, "")),
      (a: (nat, string)) => Command.Attach(a.0, a.1),
      (x: Command) => if x.Attach? then Option.Some((x.id, x.file)) else Option.None, "add a file to a task");
  }

  function Command_Files(): S.Case<Command> {
    S.CaseOf("files", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Files(a),
      (x: Command) => if x.Files? then Option.Some(x.id) else Option.None, "the files of a task")
  }

  lemma Command_FilesIsCorrect()
    ensures S.IsCase(Command_Files(), "type", "files", Command__Number, 10)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    S.CaseIsCorrect("files", S.One("id", S.Nats(), Option.None, ""),
      (a: nat) => Command.Files(a),
      (x: Command) => if x.Files? then Option.Some(x.id) else Option.None, "the files of a task");
  }

  function Command_Fetch(): S.Case<Command> {
    S.CaseOf("fetch", S.Both(S.One("id", S.Nats(), Option.None, ""), S.One("number", S.Nats(), Option.None, "")),
      (a: (nat, nat)) => Command.Fetch(a.0, a.1),
      (x: Command) => if x.Fetch? then Option.Some((x.id, x.number)) else Option.None, "what is in a file of a task, to standard output")
  }

  lemma Command_FetchIsCorrect()
    ensures S.IsCase(Command_Fetch(), "type", "fetch", Command__Number, 11)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("number", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("number", S.Nats(), Option.None, "");
    }
    S.BothIsCorrect(S.One("id", S.Nats(), Option.None, ""), S.One("number", S.Nats(), Option.None, ""));
    S.CaseIsCorrect("fetch", S.Both(S.One("id", S.Nats(), Option.None, ""), S.One("number", S.Nats(), Option.None, "")),
      (a: (nat, nat)) => Command.Fetch(a.0, a.1),
      (x: Command) => if x.Fetch? then Option.Some((x.id, x.number)) else Option.None, "what is in a file of a task, to standard output");
  }

  function Command_Watch(): S.Case<Command> {
    S.CaseOf("watch", S.One("count", S.OptionOf(S.Nats()), Option.Some(Option.None), "Stop after so many changes"),
      (a: Option<nat>) => Command.Watch(a),
      (x: Command) => if x.Watch? then Option.Some(x.count) else Option.None, "tell what happens")
  }

  lemma Command_WatchIsCorrect()
    ensures S.IsCase(Command_Watch(), "type", "watch", Command__Number, 12)
  {
    S.SimpleSchemasAreCorrect();
    assert S.CorrectFields(S.One("count", S.OptionOf(S.Nats()), Option.Some(Option.None), "Stop after so many changes")) by {
      S.SimpleSchemasAreCorrect();
      S.OptionOfIsCorrect(S.Nats());
      S.OneIsCorrect("count", S.OptionOf(S.Nats()), Option.Some(Option.None), "Stop after so many changes");
    }
    S.CaseIsCorrect("watch", S.One("count", S.OptionOf(S.Nats()), Option.Some(Option.None), "Stop after so many changes"),
      (a: Option<nat>) => Command.Watch(a),
      (x: Command) => if x.Watch? then Option.Some(x.count) else Option.None, "tell what happens");
  }

  function Command_Export(): S.Case<Command> {
    S.JustName("export", Command.Export, (x: Command) => x.Export?, "all tasks as CSV, to standard output")
  }

  lemma Command_ExportIsCorrect()
    ensures S.IsCase(Command_Export(), "type", "export", Command__Number, 13)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("export", Command.Export, (x: Command) => x.Export?, "all tasks as CSV, to standard output");
  }

  function Command_Import(): S.Case<Command> {
    S.JustName("import", Command.Import, (x: Command) => x.Import?, "add the tasks of a CSV file with a column title, from standard input; they are all open")
  }

  lemma Command_ImportIsCorrect()
    ensures S.IsCase(Command_Import(), "type", "import", Command__Number, 14)
  {
    S.SimpleSchemasAreCorrect();
    S.JustNameIsCorrect("import", Command.Import, (x: Command) => x.Import?, "add the tasks of a CSV file with a column title, from standard input; they are all open");
  }

  lemma CommandSchemaIsCorrect()
    requires S.Correct(NewTaskSchema())
    requires forall x :: !NewTaskSchema().write(x).Null?
    requires S.Correct(FilterSchema())
    requires forall x :: !FilterSchema().write(x).Null?
    ensures S.Correct(CommandSchema()) && forall x :: !CommandSchema().write(x).Null?
  {
    hide *;
    reveal CommandCases, CommandSchema;
    Command_RegisterIsCorrect();
    Command_AddIsCorrect();
    Command_ListIsCorrect();
    Command_ShowIsCorrect();
    Command_DoneIsCorrect();
    Command_UndoIsCorrect();
    Command_RemoveIsCorrect();
    Command_ProjectsIsCorrect();
    Command_StatisticsIsCorrect();
    Command_AttachIsCorrect();
    Command_FilesIsCorrect();
    Command_FetchIsCorrect();
    Command_WatchIsCorrect();
    Command_ExportIsCorrect();
    Command_ImportIsCorrect();
    S.MadeOfIsCorrect("Command", "type", CommandCases, ["register", "add", "list", "show", "done", "undo", "remove", "projects", "statistics", "attach", "files", "fetch", "watch", "export", "import"], Command__Number);
  }
}
