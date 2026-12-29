// Plus.Opening: what a statement begins with, behind spaces and comments, and what that says about transactions. Pure and verified.
// Plus.Db asks it about each statement: one that begins or ends a transaction would keep what the program means to undo. It is the
// first of several guards, and looks at words only; see Opening.md for those that ask the database.
module Plus.Opening {
  import opened Std.Wrappers
  import opened Sql

  // The text has `word` at `i`.
  predicate At(text: string, i: nat, word: string) { i + |word| <= |text| && text[i..i + |word|] == word }

  // The end of the line: where the next line break is, at or after `i`. PostgreSQL ends a comment at either of the two.
  function LineEnd(text: string, i: nat): (end: nat)
    requires i <= |text|
    ensures i <= end <= |text|
    decreases |text| - i
  {
    if i == |text| || text[i] == '\n' || text[i] == '\r' then i else LineEnd(text, i + 1)
  }

  // After the comment whose inside begins at `i`: behind its */. PostgreSQL has comments in comments, `depth` of them here.
  // The end of the text when the comment has no end: no database runs that.
  function CommentEnd(text: string, i: nat, nested: bool, depth: nat): (end: nat)
    requires i <= |text|
    ensures i <= end <= |text|
    decreases |text| - i
  {
    if i == |text| then i
    else if At(text, i, "*/") then (if depth == 0 then i + 2 else CommentEnd(text, i + 2, nested, depth - 1))
    else if nested && At(text, i, "/*") then CommentEnd(text, i + 2, nested, depth + 1)
    else CommentEnd(text, i + 1, nested, depth)
  }

  // MySQL runs what is in such a comment.
  predicate IsHidden(text: string, dialect: Dialect, i: nat) { dialect.MySql? && (At(text, i, "/*!") || At(text, i, "/*M!")) }

  // The first place at or after `i` that is not a space, a semicolon, or in a comment.
  function Start(text: string, dialect: Dialect, i: nat): (start: nat)
    requires i <= |text|
    ensures i <= start <= |text|
    decreases |text| - i
  {
    if i == |text| then i
    else if text[i] <= ' ' || text[i] == ';' then Start(text, dialect, i + 1)
    else if At(text, i, "--") || (dialect.MySql? && text[i] == '#') then Start(text, dialect, LineEnd(text, i + 1))
    else if At(text, i, "/*") && !IsHidden(text, dialect, i) then Start(text, dialect, CommentEnd(text, i + 2, dialect.Postgres?, 0))
    else i
  }

  predicate IsLetter(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || c == '_' }

  function Upper(c: char): char { if 'a' <= c <= 'z' then c - 'a' + 'A' else c }

  // The word at `i`, in capital letters; "" when there is none. No keyword that matters here is longer than twenty letters.
  function WordAt(text: string, i: nat, most: nat := 20): (word: string)
    requires i <= |text|
    ensures |word| <= most
    decreases most
  {
    if i == |text| || most == 0 || !IsLetter(text[i]) then "" else [Upper(text[i])] + WordAt(text, i + 1, most - 1)
  }

  function EndOfWord(text: string, i: nat): (end: nat)
    requires i <= |text|
    ensures i <= end <= |text|
    decreases |text| - i
  {
    if i == |text| || !IsLetter(text[i]) then i else EndOfWord(text, i + 1)
  }

  // What a statement does to the transaction that it is in, as far as its first words say.
  datatype Effect =
    | Plain
    | Ends        // begins or ends one, or is a comment that MySQL runs, which can be anything
    | Commits     // MySQL: keeps what was done before it, without being asked
    | Marks       // SAVEPOINT, RELEASE, ROLLBACK TO: only for inside a transaction

  const MySqlCommits := ["CREATE", "DROP", "ALTER", "RENAME", "TRUNCATE", "GRANT", "REVOKE", "ANALYZE", "OPTIMIZE", "REPAIR", "CHECK",
                         "FLUSH", "RESET", "INSTALL", "UNINSTALL", "CACHE", "IMPORT", "PURGE", "STOP", "CHANGE", "CLONE", "RESTART", "SHUTDOWN"]

  function EffectOfWords(first: string, second: string, third: string, dialect: Dialect): Effect {
    if first in ["BEGIN", "START", "COMMIT", "END", "ABORT", "XA"] then Ends
    else if first == "ROLLBACK" then (if second == "TO" || (second in ["WORK", "TRANSACTION"] && third == "TO") then Marks else Ends)
    else if first in ["SAVEPOINT", "RELEASE"] then Marks
    else if first == "PREPARE" && second == "TRANSACTION" then Ends
    else if !dialect.MySql? then Plain
    else if first in ["LOCK", "UNLOCK"] then Ends
    else if first in ["CREATE", "DROP"] && second == "TEMPORARY" then Plain
    else if first in MySqlCommits || (first == "LOAD" && second == "INDEX") then Commits
    else Plain
  }

  // The three words from `a` on, with spaces and comments between them.
  function Words(text: string, dialect: Dialect, a: nat): (string, string, string)
    requires a <= |text|
  {
    var b := Next(text, dialect, a);
    var c := Next(text, dialect, b);
    (WordAt(text, a), WordAt(text, b), WordAt(text, c))
  }

  function EffectOf(text: string, dialect: Dialect): Effect {
    var a := Start(text, dialect, 0);
    if IsHidden(text, dialect, a) then Ends
    else
      var words := Words(text, dialect, a);
      // With autocommit = 0, each statement begins a transaction, and SET autocommit = 1 ends one.
      if dialect.MySql? && words.0 == "SET" && HasWord(text, a, "AUTOCOMMIT") then Ends
      else EffectOfWords(words.0, words.1, words.2, dialect)
  } by method {
    // Most statements, without a look at all of it.
    var n := |text|;
    if n > 4 && ((text[0] == 'S' && text[1] == 'E' && text[2] == 'L') || (text[0] == 'I' && text[1] == 'N' && text[2] == 'S' && text[3] == 'E')
                 || (text[0] == 'U' && text[1] == 'P') || (text[0] == 'D' && text[1] == 'E')) {
      UsualIsPlain(text, dialect);
      return Plain;
    }
    var a := Start(text, dialect, 0);
    if IsHidden(text, dialect, a) { return Ends; }
    var words := Words(text, dialect, a);
    return if dialect.MySql? && words.0 == "SET" && HasWord(text, a, "AUTOCOMMIT") then Ends
           else EffectOfWords(words.0, words.1, words.2, dialect);
  }

  // The letters of `word`, in capitals here, are somewhere at or after `i`.
  predicate HasWord(text: string, i: nat, word: string)
    requires i <= |text|
    decreases |text| - i
  {
    if i + |word| > |text| then false
    else if forall k | 0 <= k < |word| :: Upper(text[i + k]) == word[k] then true
    else if i == |text| then false
    else HasWord(text, i + 1, word)
  }

  // ---------------------------------------------------------------- several statements

  // Behind the quote that ends what begins at `i`. A quote that is there twice is one inside of it: that reads as two texts, one after the other.
  function QuoteEnd(text: string, i: nat, quote: char): (end: nat)
    requires i <= |text|
    ensures i <= end <= |text|
    decreases |text| - i
  {
    if i == |text| then i else if text[i] == quote then i + 1 else QuoteEnd(text, i + 1, quote)
  }

  // MySQL runs all statements of a text, and has no way to ask it for one only. Is there more than one, or a comment that it runs? The
  // other databases say so themselves. Not for definitions of routines, which have statements inside.
  predicate HasSecond(text: string) { SecondFrom(text, 0) }

  predicate SecondFrom(text: string, i: nat)
    requires i <= |text|
    decreases |text| - i
  {
    if i == |text| then false
    else
      var c := text[i];
      if c == '\'' || c == '"' || c == '`' then SecondFrom(text, QuoteEnd(text, i + 1, c))
      // 5--3 is a number here.
      else if c == '#' || (At(text, i, "--") && (i + 2 == |text| || text[i + 2] <= ' ')) then SecondFrom(text, LineEnd(text, i + 1))
      else if IsHidden(text, MySql, i) then true
      else if At(text, i, "/*") then SecondFrom(text, CommentEnd(text, i + 2, false, 0))
      else if c == ';' then Start(text, MySql, i + 1) < |text|
      else SecondFrom(text, i + 1)
  }

  // ---------------------------------------------------------------- proofs

  lemma {:fuel WordAt, 6} UsualIsPlain(text: string, dialect: Dialect)
    requires |text| > 4
    requires "SEL" <= text || "INSE" <= text || "UP" <= text || "DE" <= text
    ensures EffectOf(text, dialect) == Plain
  {
    assert text[0] in "SIUD";
    assert Start(text, dialect, 0) == 0;
    var first := WordAt(text, 0);
    assert first == [text[0]] + WordAt(text, 1, 19);
    assert WordAt(text, 1, 19) == [text[1]] + WordAt(text, 2, 18);
    assert first[0] == text[0] && first[1] == text[1];
    if "SEL" <= text { assert first[2] == 'L'; }
    if "INSE" <= text { assert first[3] == 'E'; }
  }

  lemma HasWordShifted(lead: string, rest: string, i: nat, word: string)
    requires i <= |rest|
    ensures HasWord(lead + rest, |lead| + i, word) == HasWord(rest, i, word)
    decreases |rest| - i
  {
    var whole := lead + rest;
    if i + |word| <= |rest| {
      forall k {:trigger rest[i + k]} | 0 <= k < |word| ensures whole[|lead| + i + k] == rest[i + k] {}
      if i < |rest| { HasWordShifted(lead, rest, i + 1, word); }
    }
  }

  // The text behind a lead is the same text, further on: everything here only looks ahead.
  lemma AtShifted(lead: string, rest: string, i: nat, word: string)
    requires i <= |rest|
    ensures At(lead + rest, |lead| + i, word) == At(rest, i, word)
  {
    if i + |word| <= |rest| { assert (lead + rest)[|lead| + i..|lead| + i + |word|] == rest[i..i + |word|]; }
  }

  lemma HiddenShifted(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i <= |rest|
    ensures IsHidden(lead + rest, dialect, |lead| + i) == IsHidden(rest, dialect, i)
  {
    AtShifted(lead, rest, i, "/*!");
    AtShifted(lead, rest, i, "/*M!");
  }

  lemma LineEndShifted(lead: string, rest: string, i: nat)
    requires i <= |rest|
    ensures LineEnd(lead + rest, |lead| + i) == |lead| + LineEnd(rest, i)
    decreases |rest| - i
  {
    if i < |rest| && rest[i] != '\n' && rest[i] != '\r' { LineEndShifted(lead, rest, i + 1); }
  }

  lemma CommentEndShifted(lead: string, rest: string, i: nat, nested: bool, depth: nat)
    requires i <= |rest|
    ensures CommentEnd(lead + rest, |lead| + i, nested, depth) == |lead| + CommentEnd(rest, i, nested, depth)
    decreases |rest| - i
  {
    AtShifted(lead, rest, i, "*/");
    AtShifted(lead, rest, i, "/*");
    if i < |rest| {
      if At(rest, i, "*/") {
        if depth > 0 { CommentEndShifted(lead, rest, i + 2, nested, depth - 1); }
      } else if nested && At(rest, i, "/*") {
        CommentEndShifted(lead, rest, i + 2, nested, depth + 1);
      } else {
        CommentEndShifted(lead, rest, i + 1, nested, depth);
      }
    }
  }

  lemma StartShifted(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i <= |rest|
    ensures Start(lead + rest, dialect, |lead| + i) == |lead| + Start(rest, dialect, i)
    decreases |rest| - i
  {
    var whole := lead + rest;
    if i < |rest| {
      AtShifted(lead, rest, i, "--");
      AtShifted(lead, rest, i, "/*");
      HiddenShifted(lead, rest, dialect, i);
      assert whole[|lead| + i] == rest[i];
      if rest[i] <= ' ' || rest[i] == ';' {
        StartShifted(lead, rest, dialect, i + 1);
      } else if At(rest, i, "--") || (dialect.MySql? && rest[i] == '#') {
        LineEndShifted(lead, rest, i + 1);
        StartShifted(lead, rest, dialect, LineEnd(rest, i + 1));
      } else if At(rest, i, "/*") && !IsHidden(rest, dialect, i) {
        CommentEndShifted(lead, rest, i + 2, dialect.Postgres?, 0);
        StartShifted(lead, rest, dialect, CommentEnd(rest, i + 2, dialect.Postgres?, 0));
      }
    }
  }

  lemma WordShifted(lead: string, rest: string, i: nat, most: nat)
    requires i <= |rest|
    ensures WordAt(lead + rest, |lead| + i, most) == WordAt(rest, i, most)
    decreases most
  {
    if i < |rest| && most > 0 && IsLetter(rest[i]) { WordShifted(lead, rest, i + 1, most - 1); }
  }

  lemma EndShifted(lead: string, rest: string, i: nat)
    requires i <= |rest|
    ensures EndOfWord(lead + rest, |lead| + i) == |lead| + EndOfWord(rest, i)
    decreases |rest| - i
  {
    if i < |rest| && IsLetter(rest[i]) { EndShifted(lead, rest, i + 1); }
  }

  // Where the next word begins.
  function Next(text: string, dialect: Dialect, a: nat): (b: nat)
    requires a <= |text|
    ensures b <= |text|
  {
    Start(text, dialect, EndOfWord(text, a))
  }

  lemma NextShifted(lead: string, rest: string, dialect: Dialect, a: nat)
    requires a <= |rest|
    ensures Next(lead + rest, dialect, |lead| + a) == |lead| + Next(rest, dialect, a)
  {
    EndShifted(lead, rest, a);
    StartShifted(lead, rest, dialect, EndOfWord(rest, a));
  }

  lemma {:fuel Start, 0} {:fuel WordAt, 0} {:fuel EndOfWord, 0} {:fuel Next, 0} WordsShifted(lead: string, rest: string, dialect: Dialect, a: nat)
    requires a <= |rest|
    ensures Words(lead + rest, dialect, |lead| + a) == Words(rest, dialect, a)
  {
    var whole := lead + rest;
    var b := Next(rest, dialect, a);
    var c := Next(rest, dialect, b);
    NextShifted(lead, rest, dialect, a);
    NextShifted(lead, rest, dialect, b);
    WordShifted(lead, rest, a, 20);
    WordShifted(lead, rest, b, 20);
    WordShifted(lead, rest, c, 20);
    assert Words(rest, dialect, a) == (WordAt(rest, a), WordAt(rest, b), WordAt(rest, c));
    assert Words(whole, dialect, |lead| + a) == (WordAt(whole, |lead| + a), WordAt(whole, |lead| + b), WordAt(whole, |lead| + c));
  }

  // A lead: what Start passes over as a whole, such as spaces, semicolons and comments that have their end.
  predicate IsLead(lead: string, dialect: Dialect) { Passes(lead, dialect, 0) }

  // From `i` on, there are only spaces, semicolons and comments that end in `lead`.
  predicate Passes(lead: string, dialect: Dialect, i: nat)
    requires i <= |lead|
    decreases |lead| - i
  {
    if i == |lead| then true
    else if lead[i] <= ' ' || lead[i] == ';' then Passes(lead, dialect, i + 1)
    else if At(lead, i, "--") || (dialect.MySql? && lead[i] == '#') then
      LineEnd(lead, i + 1) < |lead| && Passes(lead, dialect, LineEnd(lead, i + 1))
    else if At(lead, i, "/*") && !IsHidden(lead, dialect, i) then
      Closed(lead, i + 2, dialect.Postgres?, 0) && Passes(lead, dialect, CommentEnd(lead, i + 2, dialect.Postgres?, 0))
    else false
  }

  // The comment whose inside begins at `i` has its end in the text.
  predicate Closed(text: string, i: nat, nested: bool, depth: nat)
    requires i <= |text|
    decreases |text| - i
  {
    if i == |text| then false
    else if At(text, i, "*/") then depth == 0 || Closed(text, i + 2, nested, depth - 1)
    else if nested && At(text, i, "/*") then Closed(text, i + 2, nested, depth + 1)
    else Closed(text, i + 1, nested, depth)
  }

  // In front of other text, a word that is whole in the lead is the same word.
  lemma AtInLead(lead: string, rest: string, i: nat, word: string)
    requires i + |word| <= |lead|
    ensures At(lead + rest, i, word) == At(lead, i, word)
  {
    assert (lead + rest)[i..i + |word|] == lead[i..i + |word|];
  }

  lemma LineEndInLead(lead: string, rest: string, i: nat)
    requires i <= |lead| && LineEnd(lead, i) < |lead|
    ensures LineEnd(lead + rest, i) == LineEnd(lead, i)
    decreases |lead| - i
  {
    assert (lead + rest)[i] == lead[i];
    if lead[i] != '\n' && lead[i] != '\r' { LineEndInLead(lead, rest, i + 1); }
  }

  // A comment that is closed has two characters at every place before its end.
  lemma ClosedHasTwo(lead: string, i: nat, nested: bool, depth: nat)
    requires i <= |lead| && Closed(lead, i, nested, depth)
    ensures i + 2 <= |lead|
  {
    if i + 1 == |lead| {
      assert !At(lead, i, "*/") && !At(lead, i, "/*");
      assert Closed(lead, i + 1, nested, depth);
    }
  }

  lemma CommentEndInLead(lead: string, rest: string, i: nat, nested: bool, depth: nat)
    requires i <= |lead| && Closed(lead, i, nested, depth)
    ensures CommentEnd(lead + rest, i, nested, depth) == CommentEnd(lead, i, nested, depth)
    decreases |lead| - i
  {
    ClosedHasTwo(lead, i, nested, depth);
    AtInLead(lead, rest, i, "*/");
    AtInLead(lead, rest, i, "/*");
    if At(lead, i, "*/") {
      if depth > 0 { CommentEndInLead(lead, rest, i + 2, nested, depth - 1); }
    } else if nested && At(lead, i, "/*") {
      CommentEndInLead(lead, rest, i + 2, nested, depth + 1);
    } else {
      CommentEndInLead(lead, rest, i + 1, nested, depth);
    }
  }

  // A comment that is closed in the lead is hidden code or not, whatever comes behind the lead.
  lemma HiddenInLead(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i + 2 <= |lead| && Closed(lead, i + 2, dialect.Postgres?, 0)
    ensures IsHidden(lead + rest, dialect, i) == IsHidden(lead, dialect, i)
  {
    ClosedHasTwo(lead, i + 2, dialect.Postgres?, 0);
    AtInLead(lead, rest, i, "/*!");
    AtInLead(lead, rest, i, "/*M!");
  }

  // The step of Start at a comment that goes to the end of its line, in the lead and in the whole text.
  lemma LineStep(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i < |lead| && !(lead[i] <= ' ' || lead[i] == ';')
    requires (At(lead, i, "--") || (dialect.MySql? && lead[i] == '#')) && LineEnd(lead, i + 1) < |lead|
    ensures Start(lead + rest, dialect, i) == Start(lead + rest, dialect, LineEnd(lead, i + 1))
  {
    var whole := lead + rest;
    assert whole[i] == lead[i];
    if At(lead, i, "--") { AtInLead(lead, rest, i, "--"); }
    LineEndInLead(lead, rest, i + 1);
  }

  lemma CommentStep(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i < |lead| && !(lead[i] <= ' ' || lead[i] == ';') && !(At(lead, i, "--") || (dialect.MySql? && lead[i] == '#'))
    requires At(lead, i, "/*") && !IsHidden(lead, dialect, i) && Closed(lead, i + 2, dialect.Postgres?, 0)
    ensures Start(lead + rest, dialect, i) == Start(lead + rest, dialect, CommentEnd(lead, i + 2, dialect.Postgres?, 0))
  {
    var whole := lead + rest;
    assert whole[i] == lead[i];
    AtInLead(lead, rest, i, "--");
    AtInLead(lead, rest, i, "/*");
    HiddenInLead(lead, rest, dialect, i);
    CommentEndInLead(lead, rest, i + 2, dialect.Postgres?, 0);
  }

  lemma StartBehindLead(lead: string, rest: string, dialect: Dialect, i: nat)
    requires i <= |lead| && Passes(lead, dialect, i)
    ensures Start(lead + rest, dialect, i) == Start(lead + rest, dialect, |lead|)
    decreases |lead| - i
  {
    if i < |lead| {
      assert (lead + rest)[i] == lead[i];
      if lead[i] <= ' ' || lead[i] == ';' {
        StartBehindLead(lead, rest, dialect, i + 1);
      } else if At(lead, i, "--") || (dialect.MySql? && lead[i] == '#') {
        LineStep(lead, rest, dialect, i);
        StartBehindLead(lead, rest, dialect, LineEnd(lead, i + 1));
      } else {
        CommentStep(lead, rest, dialect, i);
        StartBehindLead(lead, rest, dialect, CommentEnd(lead, i + 2, dialect.Postgres?, 0));
      }
    }
  }

  // Spaces, semicolons and whole comments in front of a statement change nothing about what it is taken for:
  // "/* x */ COMMIT" and "-- x\nCOMMIT" are COMMIT.
  lemma {:fuel Start, 0} {:fuel Words, 0} LeadChangesNothing(lead: string, text: string, dialect: Dialect)
    requires IsLead(lead, dialect)
    ensures EffectOf(lead + text, dialect) == EffectOf(text, dialect)
  {
    StartBehindLead(lead, text, dialect, 0);
    StartShifted(lead, text, dialect, 0);
    var a := Start(text, dialect, 0);
    HiddenShifted(lead, text, dialect, a);
    WordsShifted(lead, text, dialect, a);
    HasWordShifted(lead, text, a, "AUTOCOMMIT");
  }
}
