module HintsTests {
  import opened Std.Wrappers
  import Files = Plus.Files
  import Path = Plus.Path
  import Plus.Text
  import ToolHints

  method {:test} WordsThatCannotBeNames() {
    var folder :- expect Files.MakeTemporary();
    var file := Path.Join(folder, "Notes.dfy");
    var _ :- expect Files.WriteText(file, "module Notes {\n  datatype Note = Note(label: string, text: string)\n  function F(s: set<int>): map<int, int> { old }\n}\n");
    var hints := ToolHints.Hints(file + "(2,29): Error: closeparen expected\n" + file + "(3,40): Error: this is wrong\n" + file + "(99,1): Error: x\n1 parse errors detected in Notes.dfy\n");
    var names := ToolHints.Names("calc == { x + 0; }");
    expect names == [];
    names := ToolHints.Names("var x, map = 1");
    expect names == ["map"];
    names := ToolHints.Names("var f := label => x + 1;");
    expect names == ["label"];
    var others := ToolHints.Hints(file + "(2,29): Error: a postcondition could not be proved\n");
    var _ := Files.DeleteFolder(folder);
    expect hints == ["Notes.dfy:2: `label` is a word of Dafny and cannot be a name"], hints;
    expect others == [];
  }

  method {:test} WhatDeriveMakes() {
    var hints := ToolHints.Hints("/a/Notes.dfy(4,20): Error: unresolved identifier: NoteSchema\n/a/Notes.dfy(9,20): Error: unresolved identifier: NoteSchema\n");
    expect |hints| == 1 && Text.StartsWith(hints[0], "NoteSchema is made by `derive`"), hints;
    hints := ToolHints.Hints("/a/Notes.dfy(4,20): Error: unresolved identifier: Schema\n/a/Notes.dfy(9,20): Error: unresolved identifier: Note\n");
    expect hints == [], hints;
  }
}
