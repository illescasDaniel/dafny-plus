# Plus.Commands

The arguments of a command-line program as a value of your own datatype. Its [schema](Schema.md) says what can be asked for, what is wrong
with an argument, and the text that explains it. Pure Dafny, no externs; `Plus.Env.Args()` has the arguments.

```dafny
import Plus.Commands

datatype {:json} Command =
  | {:about "add a task"}
    Add(
      {:between 1, 200}
      title: string,

      {:default Normal}
      priority: Priority,

      {:time}
      due: Option<int>)
  | {:about "say that a task is done"}
    Done(id: nat)
  | {:about "tell what happens"}
    Watch(
      {:default false}
      quiet: bool)

match Commands.Read(CommandSchema(), arguments)       // `derive` writes CommandSchema
case Success(Add(title, priority, due)) => ...
case Failure(error) => Commands.Describe(error)       // title must have at least 1 character
```

`Commands.Usage("tasks", CommandSchema())` is

```text
usage: tasks COMMAND ...
  add TITLE [--priority low|normal|high] [--due TIME]
                                    add a task
  done ID                           say that a task is done
  watch [--quiet]                   tell what happens
```

| Field | On the command line |
|---|---|
| that has to be there | by its place: `add "Buy milk"` |
| `Option`, or with `{:default ...}` | by its name: `--due 2026-02-01` or `--due=2026-02-01`; `dueBefore` is `--due-before` |
| `bool` with `{:default false}` | a flag without a value: `--quiet` |
| any other `bool` | `true` or `false`, `yes` or `no` |
| a list that has to be there | all arguments that the other fields by place leave: `copy FILES ... FOLDER` |
| any other list | the option, several times |
| another datatype with `{:json}` | its fields, as if they were here: `Add(task: NewTask)` |

- Names are written with dashes: `dueBefore` is `--due-before`, `userID` is `--user-id`, and the constructor `AddTask` is `add-task`.
- A field that could never be given is a mistake in the program, and every `Read` answers with it (`Unusable`): two options with one name, such as in
  `Move(from: Place, to: Place)` when `Place` has an option, or two lists by place.
- Options can be anywhere after the command. After `--` everything counts by its place.
- A datatype with one constructor is a program without commands: `datatype {:json} Wc = Wc(files: seq<string>, {:default false} words: bool)`.
- `Error` says which argument it is. `Help(command)` is for `--help` or `-h` anywhere before `--`, whatever else is wrong; `help` and `help add` are the same in
  a program with commands. Write `Usage(program, schema, command)`, which is about that
  command only. `NoCommand` is for a program that was started without any.
- An option does not take another option as its value. `--title=--due` does.
- Not here: short options (`-q`, which is data as any other text; only `-h` is not), and commands inside of commands.

Proved: a value that is read follows the rules of the schema (`ReadHolds`).
