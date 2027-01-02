// Which files a file needs: those with the modules that it imports, and what these import in turn. Dafny reads the names and types of every file that it gets, which takes
// longer than most proofs; and a mistake in a file that nobody needs is no reason to stop.
module ToolNeeded {
  import opened DeriveSource
  import Plus.Text

  type Name = seq<string>    // Plus.Ui is ["Plus", "Ui"]

  // A file, its modules, and those that they name. isOpen: something in it is outside of modules, and all that is outside of modules in other files can use it.
  datatype Unit = Unit(file: string, modules: seq<Name>, wishes: seq<Name>, isOpen: bool)

  // ---------------------------------------------------------------- what is in a file

  // `import A`, `import opened A`, `import B = A.C`, `import A : B`, `module A refines B`, `module A replaces B`; and outside of modules, where nothing has to be imported, `A.F`.
  // Too many names do no harm.
  method UnitOf(file: string, text: string) returns (unit: Unit) {
    var tokens := Tokens(text);
    var modules, wishes := [], [];
    var isOpen, isHead, isInside := false, false, false;     // isHead: between `module` and its brace; isInside: behind that
    var depth: nat := 0;                                     // of braces
    for i := 0 to |tokens| {
      var text := tokens[i].text;
      if !tokens[i].kind.Word? {
        if text == "{" && isHead { isHead, isInside := false, true; }
        if text in ["{", "{:"] { depth := depth + 1; }
        if text == "}" && depth > 0 { depth := depth - 1; isInside := isInside && depth > 0; }
      } else {
        if !isInside && !isHead {
          if text == "module" { isHead := true; }
          else if !(text in ["abstract", "replaceable"]) {
            isOpen := true;
            var name := if i > 0 && tokens[i - 1].text == "." then [] else NameFrom(tokens, i);
            if |name| > 1 && !(name in wishes) { wishes := wishes + [name]; }
          }
        }
        if tokens[i].text == "module" {
          var name := NameFrom(tokens, AfterNote(tokens, i + 1));
          if name != [] { modules := modules + [name]; }
        } else if tokens[i].text in ["import", "refines", "replaces"] {
          var start := if i + 1 < |tokens| && tokens[i + 1].text == "opened" then i + 2 else i + 1;
          var name := NameFrom(tokens, start);
          var next := start + 2 * |name| - 1;
          wishes := wishes + [name];
          if name != [] && 0 <= next < |tokens| && tokens[next].text in ["=", ":"] { wishes := wishes + [NameFrom(tokens, next + 1)]; }
        }
      }
    }
    return Unit(file, modules, Once(wishes), isOpen);
  }

  function Once(names: seq<Name>): seq<Name> {
    if |names| == 0 then [] else (if names[0] == [] || names[0] in names[1..] then [] else [names[0]]) + Once(names[1..])
  }

  // A.B.C, from this token on.
  function NameFrom(tokens: seq<Token>, i: nat): Name
    decreases |tokens| - i
  {
    if i >= |tokens| || !tokens[i].kind.Word? then []
    else [tokens[i].text] + if i + 1 < |tokens| && tokens[i + 1].text == "." then NameFrom(tokens, i + 2) else []
  }

  // `module {:options "..."} A`
  function AfterNote(tokens: seq<Token>, i: nat): nat
    decreases |tokens| - i
  {
    if i < |tokens| && tokens[i].text == "{:" then AfterBrace(tokens, i + 1) else i
  }

  function AfterBrace(tokens: seq<Token>, i: nat): nat
    decreases |tokens| - i
  {
    if i >= |tokens| then i else if tokens[i].text == "}" then AfterNote(tokens, i + 1) else AfterBrace(tokens, i + 1)
  }

  // ---------------------------------------------------------------- who needs whom

  // `import Ui` in Plus.Page can be Plus.Page.Ui, Plus.Ui or Ui; `import A.B` can be in the file of A, and `import A` can mean what A.B says.
  predicate Needs(unit: Unit, other: Unit) {
    || other.isOpen
    || (exists wish <- unit.wishes :: exists name <- other.modules :: exists space <- [[]] + unit.modules :: IsMeant(wish, space, name))
    || (exists space <- unit.modules :: exists name <- other.modules :: |space| < |name| && space <= name)
  }

  // In `space`, or in what that is part of.
  predicate IsMeant(wish: Name, space: Name, name: Name) {
    var whole := space + wish;
    whole <= name || (name <= whole && |space| < |name|) || (space != [] && IsMeant(wish, space[..|space| - 1], name))
  }

  // All that `asked` need, without `asked` themselves: what is needed by one that is needed is among them as well.
  method Needed(asked: seq<Unit>, others: seq<Unit>) returns (needed: seq<Unit>)
    ensures forall unit <- needed :: unit in others
    ensures forall unit <- asked + needed, other <- others :: Needs(unit, other) ==> other in needed
  {
    needed := [];
    var left := others;
    ghost var found := asked;
    var i := 0;
    while i < |asked| + |needed|
      invariant found == asked + needed && i <= |found|
      invariant forall unit <- others :: unit in needed || unit in left
      invariant (forall unit <- needed :: unit in others) && (forall unit <- left :: unit in others)
      invariant forall k, unit | 0 <= k < i && unit in left :: !Needs(found[k], unit)
      decreases |left| + |found| - i
    {
      var one := if i < |asked| then asked[i] else needed[i - |asked|];
      var more, rest := Split(one, left);
      needed, left, i := needed + more, rest, i + 1;
      found := found + more;
      assert found == asked + needed;
    }
  }

  method Split(one: Unit, left: seq<Unit>) returns (more: seq<Unit>, rest: seq<Unit>)
    ensures |more| + |rest| == |left|
    ensures forall unit :: unit in left <==> unit in more || unit in rest
    ensures forall unit <- rest :: !Needs(one, unit)
  {
    more, rest := [], [];
    for i := 0 to |left|
      invariant |more| + |rest| == i
      invariant forall unit :: unit in left[..i] <==> unit in more || unit in rest
      invariant forall unit <- rest :: !Needs(one, unit)
    {
      assert left[..i + 1] == left[..i] + [left[i]];
      if Needs(one, left[i]) { more := more + [left[i]]; } else { rest := rest + [left[i]]; }
    }
    assert left[..|left|] == left;
  }
}
