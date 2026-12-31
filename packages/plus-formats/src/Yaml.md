# Plus.Yaml

Reads and writes [YAML 1.2](https://yaml.org), the format of Docker Compose, Kubernetes, GitHub Actions and many settings. Like [Toml](../../plus-core/src/Toml.md), it becomes [`Json`](../../plus-core/src/Json.md), or your own datatype by its [schema](../../plus-core/src/Schema.md). Pure Dafny, no externs.

```dafny
import Plus.Yaml

var server :- Yaml.OfText(ServerSchema(), text);     // Failure("host is missing; port must be at least 1")
Yaml.ToText(ServerSchema(), server)                  // "host: a\nport: 8080\nadmins:\n  - ana\n"

var json :- Yaml.Parse(text);                        // Failure("line 2: a line is indented with spaces, not with tabs")
var all  :- Yaml.ParseAll(text);                     // seq<Json>: the documents between ---
Yaml.Write(json)
```

A file for GitHub Actions is such a text, with `|` for lines, `&name`, `*name` and `<<` for what is said once and used twice, and comments.

| YAML | Json |
|---|---|
| `12` `0x1F` `1.50` | `Number`, exactly |
| `true` `null` `~`, and nothing at all | `Bool`, `Null` |
| `no` `on` `1.2.3` `2026-12-31` | `String`: only YAML 1.1 made `false` of the country code `no` |
| `a: 1`, `{a: 1}`, `? a` | `Object`. Names are texts, as they are written: `1: x` has the name `"1"`, and `0x10: x` has `"0x10"`. A list or table cannot be one |
| `*name` | the value again. `&name` in front of a key is the value that the key would have, so `&port 8080: x` is a number |
| `<<: *name`, `<<: [*a, *b]` | the fields of these that are not there yet, also in `{ }` |

Tags such as `!!str` and `!!int` are understood, also before a text in quotes: `!!int "12"` is a number. A single `!` makes a text of what is one word. Those of one's own are refused, and none can make an object of a program: that is how files in YAML have run code elsewhere.
A short text in which names stand for names stands for thousands of millions of values, the "billion laughs": it is refused when what the names stand for has more than ten times as many characters as the text, and a million more. So are lists in each other more than 200 times, `.inf` and `.nan`.

`Write` puts one field or item in each line, texts of several lines behind `|`, and in quotes what another reader could take for something else, `"no"` and `"12"` too. It gives a `string` and not a `Result` as `Toml.Write` does, since YAML has a way to write every value.

Proved: no object has a name twice (`HasDistinctNames`), and that reading always ends. Not proved: that what is written is read back. It is tested, with 3000 random documents that this module and PyYAML read the same,
and the [official suite](https://github.com/yaml/yaml-test-suite): 264 of its 283 cases are read as it says, 19 are refused (they have lists as names, or tags of their own), none is read as something else, and all 94 invalid ones are refused.
Two libraries for JavaScript on the same cases: js-yaml reads 266, and yaml 276, six as something else, and takes two of the invalid ones.
