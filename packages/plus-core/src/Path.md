# Plus.Path

Pure helpers for slash-separated paths. Paths are plain `string`s; nothing here touches the file
system (that is `Plus.Files` in `plus-sys`). Only `/` is a separator: Windows drive letters and
backslashes are not interpreted.

```dafny
import Plus.Path

Path.Join("a", "b")               // "a/b"     Join("a/", "b") == "a/b"    Join("a", "/b") == "/b"
Path.JoinAll(["/usr", "lib", "x"])// "/usr/lib/x"
Path.FileName("a/b.txt")          // "b.txt"   FileName("a/b/") == "b"     FileName("/") == ""
Path.Parent("a/b")                // Some("a") Parent("/a") == Some("/")   Parent("a") == Some("")   Parent("/") == None
Path.Extension("b.tar.gz")        // Some("gz") Extension("b") == Extension(".profile") == None
Path.Stem("a/b.tar.gz")           // "b.tar"
Path.Components("/usr//lib/")     // ["usr", "lib"]
Path.IsAbsolute("/usr")           // true
```

Trailing separators are ignored by `FileName`, `Parent`, `Extension` and `Stem`. `.` and `..` are
ordinary names: nothing is normalized.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `FileNameOfJoin` | `FileName(Join(base, name)) == name` for a name (non-empty, no `/`) |
| `ParentOfJoin` | `Parent(Join(base, name)) == Some(base)` when `base` has no trailing separator (or is the root) |
| `FileNameIsStemAndExtension` | `FileName(p) == Stem(p) + "." + extension`, or `== Stem(p)` without extension |
| `ExtensionOfAppend` | `Extension(name + "." + ext) == Some(ext)` and `Stem(...) == name` |

Also specified: `FileName` and `Extension` never contain `/`; every element of `Components` is a name.
