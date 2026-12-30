// Plus.Sql: values, and SQL statements as data. Pure and verified.
//
// A Statement keeps the SQL that a program wrote apart from the values it works with: the text that the
// database reads as SQL is the same whatever the values are (lemma TextIgnoresValues).
module Plus.Sql {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Text

  // What a column of a row can hold, in any of the databases.
  datatype Value =
    | Null
    | Bool(b: bool)
    | Int(n: int)                              // databases take 64 bits
    | Number(mantissa: int, exponent: int)     // mantissa * 10^exponent, as in Plus.Json
    | Text(s: string)
    | Blob(bytes: seq<uint8>)

  datatype Dialect = Sqlite | Postgres | MySql

  datatype Piece =
    // SQL, as it is. Only for text that the program itself contains.
    | Code(code: string)
    // SQL that is written differently: (SQLite, PostgreSQL, MySQL).
    | CodeFor(sqlite: string, postgres: string, mysql: string)
    // The name of a table or column. Any text is safe here.
    | Name(name: string)
    // A value. Any value is safe here.
    | Argument(value: Value)

  // One SQL statement, not several with ; between them. Its pieces in order:
  // [Code("DELETE FROM "), Name("notes"), Code(" WHERE id = "), Argument(Int(7))].
  type Statement = seq<Piece>

  // "DELETE FROM notes WHERE id = " + a value: Raw("DELETE FROM notes WHERE id = ") + Arg(Int(7)).
  function Raw(code: string): Statement { [Code(code)] }
  function Arg(value: Value): Statement { [Argument(value)] }

  // Statements with `separator` between them.
  function Joined(statements: seq<Statement>, separator: string): Statement {
    if |statements| == 0 then []
    else if |statements| == 1 then statements[0]
    else statements[0] + [Code(separator)] + Joined(statements[1..], separator)
  } by method {
    if |statements| == 0 {
      return [];
    }
    var i := |statements| - 1;
    assert statements[i..] == [statements[i]];
    var all := statements[i];
    while i > 0
      invariant 0 <= i < |statements|
      invariant all == Joined(statements[i..], separator)
    {
      i := i - 1;
      assert statements[i..][1..] == statements[i + 1..];
      all := statements[i] + [Code(separator)] + all;
    }
    assert statements[0..] == statements;
    return all;
  }

  // ---------------------------------------------------------------- text

  // `quote` twice where it is once.
  function Doubled(text: string, quote: char): (r: string) {
    if |text| == 0 then "" else (if text[0] == quote then [quote, quote] else [text[0]]) + Doubled(text[1..], quote)
  } by method {
    if quote !in text {
      NothingToDouble(text, quote);
      return text;
    }
    var all := new Buffer<char>();
    var n := Size(text);
    assert text[0..] == text;
    for i: uint32 := 0 to n
      invariant all.Valid() && fresh(all.Own())
      invariant Doubled(text, quote) == all.all + Doubled(text[i..], quote)
    {
      assert text[i..][1..] == text[i + 1..];
      if text[i] == quote { all.Put(quote); }
      all.Put(text[i]);
    }
    r := all.Contents();
  }

  lemma NothingToDouble(text: string, quote: char)
    requires quote !in text
    ensures Doubled(text, quote) == text
  {
    if |text| > 0 {
      NothingToDouble(text[1..], quote);
    }
  }

  function InQuotes(text: string, quote: char): string {
    [quote] + Doubled(text, quote) + [quote]
  }

  // A name in double quotes, as the SQL standard writes it. MySQL too, in the mode that Plus.Mysql sets.
  function Quoted(name: string): string { InQuotes(name, '"') }

  // A text as a literal, where a placeholder is not allowed: in the definition of a table.
  function TextLiteral(text: string): string { InQuotes(text, '\'') }

  function Placeholder(number: nat, dialect: Dialect): string {
    match dialect
    case Sqlite => "?" + Format.Nat(number)
    case Postgres => "$" + Format.Nat(number)
    case MySql => "?"
  }

  function PieceText(piece: Piece, number: nat, dialect: Dialect): string {
    match piece
    case Code(code) => code
    case CodeFor(sqlite, postgres, mysql) =>
      (match dialect case Sqlite => sqlite case Postgres => postgres case MySql => mysql)
    case Name(name) => Quoted(name)
    case Argument(_) => Placeholder(number, dialect)
  }

  // The texts of the pieces; `number` is the number of the next placeholder.
  function PieceTexts(statement: Statement, dialect: Dialect, number: nat): seq<string> {
    if |statement| == 0 then []
    else
      [PieceText(statement[0], number, dialect)]
      + PieceTexts(statement[1..], dialect, if statement[0].Argument? then number + 1 else number)
  } by method {
    var texts: seq<string> := [];
    var next := number;
    assert statement[0..] == statement;
    for i := 0 to |statement|
      invariant PieceTexts(statement, dialect, number) == texts + PieceTexts(statement[i..], dialect, next)
    {
      assert statement[i..][1..] == statement[i + 1..];
      texts := texts + [PieceText(statement[i], next, dialect)];
      if statement[i].Argument? {
        next := next + 1;
      }
    }
    return texts;
  }

  // The text for the database, with a placeholder (?1, $1 or ?) for every value.
  function {:isolate_assertions} ToText(statement: Statement, dialect: Dialect): (r: string) {
    Text.Join(PieceTexts(statement, dialect, 1), "")
  } by method {
    var all := new Buffer<char>();
    var n := Size(statement);
    var next: nat := 1;
    assert statement[0..] == statement;
    // What is still to come, by a name: Dafny loses its way in a Join of the pieces of a part of the statement.
    ghost var rest := ToText(statement, dialect);
    for i: uint32 := 0 to n
      invariant all.Valid() && fresh(all.Own())
      invariant rest == Text.Join(PieceTexts(statement[i..], dialect, next), "")
      invariant ToText(statement, dialect) == all.all + rest
    {
      assert statement[i..][1..] == statement[i + 1..];
      var piece := statement[i];
      JoinPieces(statement[i..], dialect, next);
      ghost var before := all.all;
      rest := Text.Join(PieceTexts(statement[i + 1..], dialect, if piece.Argument? then next + 1 else next), "");
      if piece.Name? && '"' !in piece.name {
        NothingToDouble(piece.name, '"');
        all.Put('"');
        all.PutAll(piece.name);
        all.Put('"');
      } else {
        all.PutAll(PieceText(piece, next, dialect));
      }
      assert all.all == before + PieceText(piece, next, dialect);
      if piece.Argument? { next := next + 1; }
    }
    r := all.Contents();
  }

  lemma JoinPieces(statement: Statement, dialect: Dialect, number: nat)
    requires |statement| > 0
    ensures Text.Join(PieceTexts(statement, dialect, number), "")
         == PieceText(statement[0], number, dialect)
            + Text.Join(PieceTexts(statement[1..], dialect, if statement[0].Argument? then number + 1 else number), "")
  {
    var texts := PieceTexts(statement, dialect, number);
    assert texts[1..] == PieceTexts(statement[1..], dialect, if statement[0].Argument? then number + 1 else number);
  }

  // The values, in the order of their placeholders.
  function Arguments(statement: Statement): seq<Value> {
    if |statement| == 0 then []
    else (if statement[0].Argument? then [statement[0].value] else []) + Arguments(statement[1..])
  } by method {
    var values: seq<Value> := [];
    assert statement[0..] == statement;
    for i := 0 to |statement|
      invariant Arguments(statement) == values + Arguments(statement[i..])
    {
      assert statement[i..][1..] == statement[i + 1..];
      if statement[i].Argument? {
        values := values + [statement[i].value];
      }
    }
    return values;
  }

  // ---------------------------------------------------------------- LIKE

  // `text` for the right side of LIKE ... ESCAPE '!': its own % and _ stand for themselves.
  function LikeText(text: string): string {
    if |text| == 0 then "" else LikeCharacter(text[0]) + LikeText(text[1..])
  } by method {
    var all := "";
    var n := Size(text);
    assert text[0..] == text;
    for i: uint32 := 0 to n
      invariant LikeText(text) == all + LikeText(text[i..])
    {
      assert text[i..][1..] == text[i + 1..];
      all := all + LikeCharacter(text[i]);
    }
    return all;
  }

  function LikeCharacter(c: char): string {
    if c in "%_!" then ['!', c] else [c]
  }

  // ---------------------------------------------------------------- lemmas

  // The same statement, but for the values.
  ghost predicate SameButValues(a: Statement, b: Statement) {
    |a| == |b| && forall i | 0 <= i < |a| :: a[i] == b[i] || (a[i].Argument? && b[i].Argument?)
  }

  // The text that the database reads as SQL does not depend on any value, so no value can become SQL.
  lemma TextIgnoresValues(a: Statement, b: Statement, dialect: Dialect)
    requires SameButValues(a, b)
    ensures ToText(a, dialect) == ToText(b, dialect)
  {
    TextsIgnoreValues(a, b, dialect, 1);
  }

  lemma TextsIgnoreValues(a: Statement, b: Statement, dialect: Dialect, number: nat)
    requires SameButValues(a, b)
    ensures PieceTexts(a, dialect, number) == PieceTexts(b, dialect, number)
  {
    if |a| > 0 {
      assert SameButValues(a[1..], b[1..]);
      TextsIgnoreValues(a[1..], b[1..], dialect, if a[0].Argument? then number + 1 else number);
    }
  }

  // How a database reads a text in quotes: from after the first quote to the next one that is not doubled.
  // The text, and the position after the closing quote.
  function QuotedAt(s: string, i: nat, quote: char): (r: Option<(string, nat)>)
    decreases |s| - i
  {
    if i >= |s| then None
    else if s[i] != quote then
      var (rest, end) :- QuotedAt(s, i + 1, quote);
      Some(([s[i]] + rest, end))
    else if i + 1 < |s| && s[i + 1] == quote then
      var (rest, end) :- QuotedAt(s, i + 2, quote);
      Some(([quote] + rest, end))
    else Some(("", i + 1))
  }

  // A name or text in quotes is read as exactly that, whatever characters it has, and ends where it should.
  // `s` is any SQL with Quoted(text) or TextLiteral(text) at `i`, followed by something else than a quote.
  lemma InQuotesIsOneText(s: string, i: nat, text: string, quote: char)
    requires var end := i + |InQuotes(text, quote)|;
             end <= |s| && s[i..end] == InQuotes(text, quote) && (end < |s| ==> s[end] != quote)
    ensures QuotedAt(s, i + 1, quote) == Some((text, i + |InQuotes(text, quote)|))
  {
    var quoted, doubled := InQuotes(text, quote), Doubled(text, quote);
    assert quoted == ([quote] + doubled) + [quote];
    SliceOfSlice(s, i, [quote] + doubled, [quote]);
    PrefixOfSlice(s, i, [quote] + doubled, [quote]);
    SliceOfSlice(s, i, [quote], doubled);
    var end := i + 1 + |doubled|;
    assert s[end] == s[end..end + 1][0];
    DoubledAt(s, i + 1, text, quote);
  }

  lemma DoubledAt(s: string, i: nat, text: string, quote: char)
    requires var end := i + |Doubled(text, quote)|;
             end < |s| && s[i..end] == Doubled(text, quote) && s[end] == quote && (end + 1 < |s| ==> s[end + 1] != quote)
    ensures QuotedAt(s, i, quote) == Some((text, i + |Doubled(text, quote)| + 1))
    decreases |text|
  {
    if |text| > 0 {
      var all, rest := Doubled(text, quote), Doubled(text[1..], quote);
      var first := if text[0] == quote then [quote, quote] else [text[0]];
      var next := i + |first|;
      assert all == first + rest;
      SliceOfSlice(s, i, first, rest);
      DoubledAt(s, next, text[1..], quote);
      assert s[i] == all[0] == first[0];
      assert |first| == 2 ==> s[i + 1] == all[1] == first[1];
      assert text == [text[0]] + text[1..];
    }
  }

  // What LIKE does with ESCAPE '!', but for upper and lower case.
  ghost predicate LikeMatches(pattern: string, text: string)
    decreases |pattern|
  {
    if pattern == "" then text == ""
    else if pattern[0] == '!' then
      |pattern| > 1 && text != "" && text[0] == pattern[1] && LikeMatches(pattern[2..], text[1..])
    else if pattern[0] == '%' then exists i | 0 <= i <= |text| :: LikeMatches(pattern[1..], text[i..])
    else text != "" && (pattern[0] == '_' || pattern[0] == text[0]) && LikeMatches(pattern[1..], text[1..])
  }

  // LikeText(wanted) finds that text and nothing else, whatever characters it has.
  lemma LikeTextIsLiteral(wanted: string, text: string)
    ensures LikeMatches(LikeText(wanted), text) <==> text == wanted
  {
    if wanted != "" {
      var pattern, rest := LikeText(wanted), LikeText(wanted[1..]);
      if text != "" {
        LikeTextIsLiteral(wanted[1..], text[1..]);
        assert text == wanted <==> text[0] == wanted[0] && text[1..] == wanted[1..];
      }
      if wanted[0] in "%_!" {
        assert pattern == ['!', wanted[0]] + rest;
        assert pattern[2..] == rest;
      } else {
        assert pattern[1..] == rest;
      }
    }
  }

  lemma SliceOfSlice(s: string, i: nat, a: string, b: string)
    requires i + |a + b| <= |s| && s[i..i + |a + b|] == a + b
    ensures s[i + |a|..i + |a| + |b|] == b
  {
    var both := s[i..i + |a + b|];
    assert both[|a|..] == b;
    assert s[i + |a|..i + |a| + |b|] == both[|a|..];
  }

  lemma PrefixOfSlice(s: string, i: nat, a: string, b: string)
    requires i + |a + b| <= |s| && s[i..i + |a + b|] == a + b
    ensures s[i..i + |a|] == a
  {
    var both := s[i..i + |a + b|];
    assert both[..|a|] == a;
    assert s[i..i + |a|] == both[..|a|];
  }

  lemma ArgumentsOfConcat(a: Statement, b: Statement)
    ensures Arguments(a + b) == Arguments(a) + Arguments(b)
  {
    if |a| == 0 {
      assert a + b == b;
    } else {
      assert (a + b)[1..] == a[1..] + b;
      ArgumentsOfConcat(a[1..], b);
    }
  }
}
