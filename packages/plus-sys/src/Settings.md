# Plus.Settings

The settings of a program as a value of your own datatype: from a file, the environment and the command line, checked by its [schema](../../plus-core/src/Schema.md).

```dafny
datatype {:json} Settings = Settings(
  {:default 8080} {:between 1, 65535} port: nat, {:default false} verbose: bool, {:default []} admins: seq<string>, database: Database)

var settings :- Settings.Load(SettingsSchema(), "notes.toml", "NOTES", arguments);
```

| From | |
|---|---|
| `notes.toml` | `port = 8081`, and `[database]` with `url = "notes.db"` below it. A file that ends with `.json` is read as JSON |
| the environment | `NOTES_PORT=8082`, `NOTES_DATABASE_URL=...` |
| the command line | `--port 8083`, `--database-url=...`, `--verbose` |

The later one wins, setting by setting. All three are optional: leave out the name of the file, the prefix or the arguments. When the file is not there, the others say it all.
Names are those of the fields: `poolSize` in `database` is `--database-pool-size`. Lists are divided at commas, `--admins=ana,bo`, or given one by one, `--admins ana --admins bo`, or written as JSON.
In the environment and on the command line, `yes`, `on` and `1` are `true` as well, and `no`, `off` and `0` are `false`. An empty variable is as none, unless the setting is a text or a list.

`Failure` says everything that is wrong, one line each, with the name as it is where it was said:

```
notes.toml: port must be at most 65535
NOTES_DATABASE_POOL_SIZE must be at least 1
database.url is missing: set database.url in notes.toml or NOTES_DATABASE_URL or --database-url
```

A name in the file, or an option, that means nothing is a mistake too, also in the items of a list, as it is mostly a slip of the pen. Variables of the environment with such a name are not, as others may use them.
Do not give secrets on the command line: other users of the machine can see it.

`Settings.Usage(SettingsSchema(), "NOTES")` is the text for `--help`, one line for each setting. `Load` knows only settings, so look at the others first:

```dafny
if "--help" in arguments { print Settings.Usage(SettingsSchema(), "NOTES"); return; }
```

## Proved

| | Statement |
|---|---|
| `LaterWins` | where a later source says something, that is the value; everything else stays as it was |
| `ReadHolds` | what the program gets follows the rules of its schema, wherever it is from |
