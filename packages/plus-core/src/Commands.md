# Plus.Commands

The arguments of a command-line program as a value of your own datatype. Its [schema](Schema.md) says what can be asked for, what is wrong
with an argument, and the text that explains it. Pure Dafny, no externs; `Plus.Env.Args()` has the arguments.

```dafny
import Plus.Commands

datatype {:json} Command =
  | {:about "add a task"} Add({:between 1, 200} title: string, {:default Normal} priority: Priority, {:time} due: Option<int>)
  | {:about "say that a task is done"} Done(id: nat)
  | {:about "tell what happens"} Watch({:default false} quiet: bool)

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
| a list that has to be there | all arguments that are left; it can be the last field only |
| any other list | the option, several times |
| another datatype with `{:json}` | its fields, as if they were here: `Add(task: NewTask)` |

- Options can be anywhere after the command. After `--` everything counts by its place.
- A datatype with one constructor is a program without commands: `datatype {:json} Wc = Wc(files: seq<string>, {:default false} words: bool)`.
- `Error` says which argument it is. `Help` is for `--help` alone, and `NoCommand` for a program that was started without any: print the usage then.
- Not here: short options (`-q`), and commands inside of commands.

Proved: a value that is read follows the rules of the schema (`ReadHolds`).
