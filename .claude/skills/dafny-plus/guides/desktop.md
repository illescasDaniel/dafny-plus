# A desktop program

`LIB` is the dafny-plus checkout, as in the skill.

The page calls functions, `await dafny.add("milk")`; mark them with `{:call}` and run `derive`. Each returns a `Task`:

```dafny
function {:call} Export(text: string): Task<Option<string>> {
  ChooseNewFile("notes.txt").Then((path: Option<string>) => if path.None? then Done(None) else WriteText(path.value, text).As(path))
}
```

- State between calls: `Cell(name, schema, initial)`, changed with `Change`, never `Read` and then `Write`. A database: `site := Some(site)` and `Fetch`.
- Say the type of each parameter of a lambda, and use `.As<nat>(n)` where a `Task<nat>` is wanted. A long chain times out: make functions of its parts.
- Test with `Play(task, question => reply)`; prove what a call may ask for with `AsksOnly`. No window is needed for either.
- Never build a script for `Evaluate` out of data; news go to the page with `Tell`. No cookies, WebSockets or streams in a window. `Start` belongs into `Main`.
- A window that is closed while a call or a handler runs: `Start(..., endsWithin := Some(1_000))` ends the program a second later, and a handler that should end well gets `closed`, a `Shared.Variable<bool>`, and uses it in
  `Process.RunUntil(command, arguments, options, closed)` or asks `closed.Read()`. Without them the program goes on, unseen, until all are done.
- `dafny-plus dev` while you write the page. Without a screen: `xvfb-run -a bin/NAME`. All of it: `LIB/packages/plus-desktop/src/Desktop.md`.

## With a page in Dafny

`[page]` in `lemmata.toml` next to a `Main` with `Start(..., page := "page")`. Copy `LIB/examples/jars`: a model that both sides open, `Calls.dfy` with `{:call}`,
`Page.dfy` with `import Program = CallsPage` (written by `derive`), and after a change `use.Reload(...)`. News of the program: `use.On("changed", ...)`.

