// What tasks-client can be asked to do. The notes in {: } are for `derive`, which writes Commands.derived.dfy: Plus.Commands
// reads the arguments with its schema, and explains them.
module TasksCommands {
  import opened Std.Wrappers
  import opened TasksModel
  import opened TasksModelDerived

  datatype {:json} Command =
    | {:about "make an account and print its token"}
      Register(name: string)
    | {:about "add a task"}
      Add(task: NewTask)
    | {:about "all tasks, or those that are like this"}
      List(filter: Filter)
    | Show(id: nat)
    | Done(id: nat)
    | Undo(id: nat)
    | Remove(id: nat)
    | {:about "each with how many tasks are open and done"}
      Projects
    | Statistics
    | {:about "add a file to a task"}
      Attach(id: nat, file: string)
    | {:about "the files of a task"}
      Files(id: nat)
    | {:about "what is in a file of a task, to standard output"}
      Fetch(id: nat, number: nat)
    | {:about "tell what happens"}
      Watch(
        {:about "Stop after so many changes"}
        count: Option<nat>)
    | {:about "all tasks as CSV, to standard output"}
      Export
    | {:about "add the tasks of a CSV file with a column title, from standard input; they are all open"}
      Import
}
