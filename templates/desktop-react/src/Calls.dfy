// What the page can call: `await add("milk")`. After a change, `dafny-plus derive src` writes the list of them.
module ListCalls {
  import opened ListModel
  import opened ListModelDerived
  import opened Plus.Desktop
  import opened Std.Wrappers

  const Notes := Cell("notes", ListOf(NoteSchema()), [])

  function {:call} All(): Task<seq<Note>> { Notes.Read() }

  function {:call} Add(text: string): Task<seq<Note>> {
    if text == "" then Stop("Write something first.") else Notes.Change((notes: seq<Note>) => Added(notes, text))
  }

  function {:call} Toggle(id: nat): Task<seq<Note>> { Notes.Change((notes: seq<Note>) => Toggled(notes, id)) }

  // Asks where, and says where it was written. None: the user changed their mind.
  function {:call} ExportNotes(): Task<Option<string>> {
    ChooseNewFile("notes.txt").Then((path: Option<string>) =>
      if path.None? then Done(None)
      else Notes.Read().Then((notes: seq<Note>) => WriteText(path.value, AsText(notes)).As(path)))
  }
}
