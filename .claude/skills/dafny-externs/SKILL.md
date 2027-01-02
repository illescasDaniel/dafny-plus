---
name: dafny-externs
description: Call .NET from Dafny through C# externs, use a NuGet package, and build native executables or lem packages with them. Use when a Dafny program needs something no Plus.* module offers, when an extern does not compile or crashes under Native AOT, or when making or changing a Dafny package.
---

# C# externs for Dafny

First look whether a `Plus.*` module does it (skill **dafny-plus**). An extern is trusted code: Dafny believes its contract
without a proof. So keep it to a few lines that only move data, and do the thinking in Dafny.

## A complete one

`src/Host.dfy`:

```dafny
module Host {
  import opened Std.Wrappers

  datatype Error = NotAllowed | Other(message: string)

  // The name of this machine.
  method Name() returns (r: Result<string, Error>) {
    var failed, text := NameOrProblem();
    r := if failed then Failure(Other(text)) else Success(text);
  }

  method {:extern "HostExterns", "NameOrProblem"} NameOrProblem() returns (failed: bool, text: string)
}
```

`src/HostExterns.cs`, next to it:

```csharp
public static class HostExterns {
  public static void NameOrProblem(out bool failed, out Dafny.ISequence<Dafny.Rune> text) {
    try {
      failed = false; text = Dafny.Sequence<Dafny.Rune>.UnicodeFromString(System.Environment.MachineName);
    } catch (System.Exception e) {
      failed = true; text = Dafny.Sequence<Dafny.Rune>.UnicodeFromString(e.Message);
    }
  }
}
```

One result is a return value; several are `out` parameters in order. A `package` with externs has `targets = ["cs"]` under
`[package]`. `dafny-plus build` takes the `.cs` files in `src/` by itself. In a file `X.cs` next to `X.dfy` it sees build output and
skips it, so call yours `XExterns.cs`.

## Rules

1. **No exception crosses into Dafny.** Every extern catches everything and says what happened in its result.
2. **Promise little.** An `ensures` on an extern needs `{:axiom}` and is believed blindly. Prefer results without a contract that
   Dafny code checks. List every `{:axiom}` in the `.md` of the module, with the reason why it holds.
   A result of a subset type, such as `nat`, is a promise too, and Dafny wants `{:axiom}` for it. Give back an `int`, and let a few lines of Dafny check it: `LengthOf` in `Files.dfy`.
   Try to prove `false` from it. A promise about **every** type `T` is the dangerous kind: "a value of any type can be put into `Any` and comes out the same" is false for functions from `Any`,
   and `T(==)` does not help, as Dafny does not check it in ghost code. `Pack` in `Ui.dfy` shows a condition that does.
3. **Pure or not:** a `function {:extern}` must give equal results for equal arguments, always. Anything that reads the world is a
   `method`.
4. **Bytes are `seq<uint8>`** (`Std.BoundedInts`), text is `string`; say in the contract how one becomes the other.
5. A file, a socket: `class {:extern} Reader` in Dafny, `partial class` in the namespace that Dafny generates in C#. Example:
   `Plus.Files` with `FilesExterns.cs`. Give it no compiled Dafny methods next to the extern ones.
6. **Threads:** Dafny's sequences can be read by several threads. A function `->` cannot touch the heap, so C# may call it from any
   thread. A Dafny object must not be used by two.
7. Test it through Dafny, with the failures: a file that is not there, a port in use, bytes that are no UTF-8.

## Types in C#

| Dafny | C# |
|---|---|
| `int`, `nat` | `System.Numerics.BigInteger` |
| `bool`, `uint8` | `bool`, `byte` |
| `string` with `--unicode-char` | `Dafny.ISequence<Dafny.Rune>`: `Dafny.Sequence<Dafny.Rune>.UnicodeFromString(s)`, `s.ToVerbatimString(false)` |
| `seq<uint8>` | `Dafny.ISequence<byte>`: `Dafny.Sequence<byte>.FromArray(bytes)` and `CloneAsArray()` both copy |
| `(A, B)`, `Option`, datatypes | possible, but the generated names are clumsy: return primitive values and build the datatype in Dafny |
| `datatype E = One(x: string)` | erased to the string itself, because it has one constructor with one field |

**Speed:** `UnicodeFromString` and `ToVerbatimString` go through one object or call for each character. For texts of more than a few hundred, fill a
`Dafny.Rune[]`. `Interop.cs` of plus-sys has all of that, for externs that are compiled with it: `ToDafny` and `ToNet` for texts, `ToText(bytes)` and `Encode` for UTF-8, `Own(array)`,
which makes an array into a sequence without a copy (**nobody may change it afterwards**, or values in Dafny change), and `Read(sequence)`, the array of a sequence, only to look at. Without it, read a
sequence through one `CloneAsArray()`; its `Elements` is a new array too, each time.

Inside `namespace Plus`, `Console` and `Path` mean Dafny modules: write `System.Console`.

## Native AOT

- No reflection and no code made at run time. Libraries must support trimming; JSON serializers mostly do not without generated
  code. `Plus.Json` does.
- NuGet packages are named in a comment of the extern file, which `dafny-plus build` reads:
  `// nuget: Npgsql 8.0.6`. `// window: app`: the program has windows, so Windows gives it no console. A static library: `// static: e_sqlite3 = libsqlite3.a -lm` (see `SqliteExterns.cs`).
- `lem run` and `lem test` build another C# project. For them the same references go into a `Directory.Build.props`, and `lem test`
  needs `DirectoryBuildPropsPath=$PWD/Directory.Build.props`.
- Try the native executable, not only `lem test`: what trimming removes is only missing there.

- A generic type of values that nobody names in the C# does not exist in the executable: a call with it ends the program. Test there with types that are nested.

## What .NET hides

Each of these was a bug here. The way around is in `packages/plus-sys/src/SystemInterop.cs` and the externs of plus-http.

- `Console.Out` says nothing when nobody reads its output any more. SIGPIPE is ignored, and programs that you start inherit that.
- `FileMode.Append` looks for the end of the file once: two programs that append write over each other. `Path.GetFullPath("link/..")` does not follow the link.
- `HttpClient` follows redirects with the headers of the request, and with `ResponseHeadersRead` its `Timeout` does not count for the body.
- `Dns.GetHostAddresses` refuses `0.0.0.0`. A header with a line break is an exception for some names and is sent for others.

## Packages

- `lem lock` after each change of `lemmata.toml`, `lem build` to prove, `lem pack` to see what would be shipped.
- A package names other packages by version (`plus-core = "^0.5.0"`), also its neighbours in a workspace. Programs outside use
  `{ path = "..." }`, for each package and for those that it needs.
- All modules of a library go under one root module (`Plus.Text`). Inside, siblings are `import Text`; outside, `import Plus.Text`.
- A `.doo` loads only in the Dafny version that made it.
- `lem publish`, `lem login` and `lem namespace claim` act in public and cannot be undone: only when the user asks for exactly that.
