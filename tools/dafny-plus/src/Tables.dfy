// Lists of fixed values in the middle of a function. The program makes them again at each call, and a const once.
module ToolTables {
  import opened DeriveSource
  import Names = ToolNames
  import Needed = ToolNeeded
  import Path = Plus.Path
  import Plus.Format

  // `inside`: the function. `line` is where the list begins, and `count` how many values it has.
  datatype Remark = Remark(file: string, line: nat, inside: string, count: nat)

  // Fewer are hardly ever worth a name of their own: [true, false], the twelve months, the first bytes of a file.
  const Least := 16

  const Ghosts := ["ghost", "twostate", "least", "greatest"]
  const Starts := ["ghost", "twostate", "least", "greatest", "opaque", "static", "abstract", "function", "predicate", "method", "lemma", "const", "var", "constructor", "module", "import",
                   "export", "datatype", "codatatype", "type", "newtype", "class", "trait", "iterator"]

  function Note(remark: Remark): string {
    "note: " + Path.FileName(remark.file) + ":" + Format.Nat(remark.line) + ": these " + Format.Nat(remark.count) + " values are made again at each call of " + remark.inside + "; a const is made once"
  }

  // One for each function, about its longest list. Not about methods: most of them do something that takes much longer, and many run once.
  method Made(file: string, text: string) returns (remarks: seq<Remark>) {
    remarks := [];
    var source := Names.Read(file, text);
    var tokens := source.tokens;
    var members := [];     // what is not the same for all values of a type
    for i := 0 to |source.known| { if source.known[i].kind.Type? { members := members + source.known[i].inside; } }
    for i := 0 to |tokens| {
      if tokens[i].text !in ["function", "predicate"] || !tokens[i].kind.Word? || IsGhost(tokens, i) { continue; }
      var at := Needed.AfterNote(tokens, i + 1);
      var start, end := Body(tokens, at + 1);
      if end <= start || at >= |tokens| || end > |tokens| { continue; }
      var inputs, _ := Names.Parameters(tokens, at + 1);
      var best := Remark(file, 0, tokens[at].text, 0);
      var isProof := false;    // in `assert ...;`
      for k := start to end { if k > 0 && tokens[k - 1].text == "var" { inputs := inputs + [tokens[k].text]; } }
      for k := start to end {
        isProof := tokens[k].text != ";" && (isProof || tokens[k].text == "assert");
        if tokens[k].text in ["[", "{"] && !isProof {
          var count := Count(tokens, k, members + inputs);
          if count > best.count { best := best.(line := tokens[k].line, count := count); }
        }
      }
      if best.count >= Least { remarks := remarks + [best]; }
    }
  }

  // The last braces before the next declaration: those before are sets in a contract. With `by method` the function itself is only for proofs.
  method Body(tokens: seq<Token>, from: nat) returns (start: nat, end: nat) {
    start, end := 0, 0;
    var i := from;
    while i < |tokens| && tokens[i].text !in Starts && tokens[i].text !in Names.Closing
      decreases |tokens| - i
    {
      if tokens[i].text == "by" { return 0, 0; }
      if tokens[i].text in Names.Opening {
        var after := Names.EndOf(tokens, i);
        if tokens[i].text == "{" { start, end := i + 1, after; }
        i := after;
      } else {
        i := i + 1;
      }
    }
  }

  // `ghost static function`
  predicate IsGhost(tokens: seq<Token>, i: nat)
    requires i < |tokens|
  {
    i > 0 && (tokens[i - 1].text in Ghosts || (tokens[i - 1].text in ["opaque", "static"] && IsGhost(tokens, i - 1)))
  }

  // How many values are in this list, set or map. 0: one of them is not always the same, or may not be.
  method Count(tokens: seq<Token>, open: nat, others: seq<string>) returns (count: nat)
    requires open < |tokens|
  {
    var depth: nat := 0;
    count := 1;
    for i := open to |tokens| {
      var text := tokens[i].text;
      if tokens[i].kind.Word? {
        if !IsFixed(text) && (i == 0 || tokens[i - 1].text != "as") { return 0; }
        if text in others { return 0; }
      } else if tokens[i].kind.Sign? {
        if text in Names.Opening { depth := depth + 1; }
        else if text in Names.Closing {
          if depth <= 1 { return if i == open + 1 then 0 else if i > open && tokens[i - 1].text == "," then count - 1 else count; }
          depth := depth - 1;
        }
        else if text !in [",", ".", ":", "=", "-", "+"] { return 0; }
        else if text == "," && depth == 1 { count := count + 1; }
      }
    }
    return 0;
  }

  // A number, or a name with a capital letter: a constructor, a const, a module.
  predicate IsFixed(word: string) { word in ["true", "false", "map", "as"] || (word != "" && ('0' <= word[0] <= '9' || 'A' <= word[0] <= 'Z')) }
}
