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
    var hints := ToolHints.Hints(file + "(2,29): Error: closeparen expected\n" + file + "(3,40): Error: this is wrong\n" + file + "(99,1): Error: x\n1 parse errors detected in Notes.dfy\n", []);
    var names := ToolHints.Names("calc == { x + 0; }");
    expect names == [];
    names := ToolHints.Names("var x, map = 1");
    expect names == ["map"];
    names := ToolHints.Names("var f := label => x + 1;");
    expect names == ["label"];
    var others := ToolHints.Hints(file + "(2,29): Error: a postcondition could not be proved\n", []);
    var _ := Files.DeleteFolder(folder);
    expect hints == ["Notes.dfy:2: `label` is a word of Dafny and cannot be a name"], hints;
    expect others == [];
  }

  method {:test} WhatDeriveMakes() {
    var hints := ToolHints.Hints("/a/Notes.dfy(4,20): Error: unresolved identifier: NoteSchema\n/a/Notes.dfy(9,20): Error: unresolved identifier: NoteSchema\n", []);
    expect |hints| == 1 && Text.StartsWith(hints[0], "NoteSchema is made by `derive`"), hints;
    hints := ToolHints.Hints("/a/Notes.dfy(4,20): Error: unresolved identifier: Schema\n/a/Notes.dfy(9,20): Error: unresolved identifier: Note\n", []);
    expect hints == [], hints;
  }

  const Goods := "module Shop.Goods {\n  datatype Coin = Gold(weight: nat) | Silver(weight: nat, isOld: bool) { predicate IsHeavy() { weight > 3 } }\n  datatype Option = Option(a: nat)\n"
    + "  function Price(what: string, much: nat := 3): nat { much }\n  lemma PriceIsRight(n: nat) { }\n  module Inner { function Deep(): nat { 1 } }\n}\nmodule Shop.Hidden { export provides F  function F(): nat { 1 } function Gg(): nat { 1 } }\n"
  const Till := "module Shop.Till {\n  import Goods\n  import H = Shop.Hidden\n  import opened In = Goods.Inner\n  function Total(n: nat): nat { n }\n"

  // Each line of code, what Dafny 4.11 says about it, and the hint.
  method {:test} NamesThatAreNearlyRight() {
    var cases := [
      ("Goods.price(1)", "unresolved identifier: price", "Goods has no price. Nearest: Goods.Price. All names: PAGE"),
      ("Goods.PriceOf(1)", "unresolved identifier: PriceOf", "Goods has no PriceOf. Nearest: Goods.Price. All names: PAGE"),
      ("Goods.Length(1)", "unresolved identifier: Length", ""),
      ("Goods.Price(1) + Goods.Prise(1)", "unresolved identifier: Prise", "Goods has no Prise. Nearest: Goods.Price. All names: PAGE"),
      ("Shop.Goods.Prise(1)", "unresolved identifier: Shop", ""),
      ("H.G(1)", "unresolved identifier: G", ""),
      ("Totall(1)", "unresolved identifier: Totall", "There is no Totall here. Nearest: Total"),
      ("Deeep()", "unresolved identifier: Deeep", "There is no Deeep here. Nearest: Deep"),
      ("Price(1)", "unresolved identifier: Price", "There is no Price here. Nearest: Goods.Price"),
      ("totall + 1", "unresolved identifier: totall", ""),
      ("Totall(1) + Goods.Totall(2)", "unresolved identifier: Totall", ""),
      ("Goodss.Price(1)", "unresolved identifier: Goodss", "There is no Goodss here. Nearest: Goods"),
      ("Inner.Deep()", "unresolved identifier: Inner", "Inner is not imported: `import Shop.Goods.Inner`"),
      ("c.wieght", "member 'wieght' does not exist in datatype 'Coin'", ""),
      ("c.weightt", "member 'weightt' does not exist in datatype 'Coin'", "Coin has no weightt. Nearest: weight. All names: PAGE"),
      ("c.IsOld", "member 'IsOld' does not exist in non-null type 'Coin'", "Coin has no IsOld. Nearest: isOld. All names: PAGE"),
      ("c.A", "member 'A' does not exist in datatype 'Option'", ""),
      ("case Silverr(a, b)", "member Silverr does not exist in type Goods.Coin<int>", "Coin has no Silverr. Nearest: Silver. All names: PAGE"),
      ("Goods.Price(Total(1), musch := 2)", "the binding named 'musch' does not correspond to any formal parameter", "Price has no parameter musch. Nearest: much. All names: PAGE"),
      ("x.Price(musch := 2)", "the binding named 'musch' does not correspond to any formal parameter", ""),
      ("var c: Goods.Coins", "module 'Goods' does not declare a type 'Coins'", "Goods has no Coins. Nearest: Goods.Coin. All names: PAGE"),
      ("var c: Coin", "Type or type parameter is not declared in this scope: Coin (did you forget to qualify a name or declare a module import 'opened'?)", "There is no Coin here. Nearest: Goods.Coin"),
      ("import Shop.Goodss", "module Shop does not exist (position 0 in path Shop.Goodss)", "There is no module Shop.Goodss. Nearest: Shop.Goods"),
      ("import Inner", "module Inner does not exist", "There is no module Inner. Nearest: Shop.Goods.Inner"),
      ("import Shop.Other", "module Other does not exist (position 1 in path Shop.Other)", ""),
      ("Goods.Price(1)", "a postcondition could not be proved", "")];
    var folder :- expect Files.MakeTemporary();
    var goods, till, page := Path.Join(folder, "Goods.dfy"), Path.Join(folder, "Till.dfy"), Path.Join(folder, "Goods.md");
    var _ :- expect Files.WriteText(goods, Goods);
    var _ :- expect Files.WriteText(page, "# Goods");
    var wrong := "";
    for i := 0 to |cases| {
      var (code, said, hint) := cases[i];
      var _ :- expect Files.WriteText(till, Till + code + "\n}\n");
      var hints := ToolHints.Hints(till + "(6,3): Error: " + said + "\n", [goods, till]);
      if hints != (if hint == "" then [] else [Text.Replace(hint, "PAGE", page)]) { wrong := wrong + code + ": " + Text.Join(hints, " | ") + "\n"; }
    }
    var _ := Files.DeleteFolder(folder);
    expect wrong == "", wrong;
  }

  method {:test} ASolverThatIsGone() {
    var hints := ToolHints.Hints("/a/A.dfy(2,8): Error: Internal error occurred during verification: Pipe is broken.\n    at System.IO\n/a/A.dfy(9,8): Error: Internal error occurred during verification: Broken pipe\n", []);
    expect |hints| == 1 && Text.Contains(hints[0], "DAFNY_PLUS_PROOFS=1"), hints;
    hints := ToolHints.Hints("/a/A.dfy(2,8): Error: unresolved identifier: Broken pipe\n", []);
    expect hints == [], hints;
  }
}
