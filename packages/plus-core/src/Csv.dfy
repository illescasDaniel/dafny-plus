// Plus.Csv: reads and writes comma-separated values (RFC 4180). Pure and verified.
module Plus.Csv {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Text

  datatype Error =
    // The quote that opens at `position` is never closed.
    | UnterminatedQuote(position: nat)
    // After a closing quote only a separator or the end of the line can follow.
    | CharacterAfterQuote(position: nat)

  // What can separate fields: ',', ';', a tab, ...
  type Separator = c: char | c != '"' && c != '\n' && c != '\r' witness ','

  // ---------------------------------------------------------------- reading

  function InsideField(separator: Separator): char -> bool {
    c => c != separator && c != '\n'
  }

  function InsideQuotes(): char -> bool {
    c => c != '"'
  }

  // The rest of a quoted field, from `i` on; `done` is what was read of it. Returns the field and the
  // position after the closing quote.
  function {:tailrecursion} QuotedFrom(s: string, open: nat, i: nat, done: string): (r: Result<(string, nat), Error>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i
  {
    var quote := Text.SkipWhile(s, i, InsideQuotes());
    if quote == |s| then Failure(UnterminatedQuote(open))
    else if quote + 1 < |s| && s[quote + 1] == '"' then QuotedFrom(s, open, quote + 2, done + s[i..quote] + "\"")
    else Success((done + s[i..quote], quote + 1))
  }

  // The field that starts at `i`, and the position of the separator or '\n' that ends it (|s| at the end).
  function FieldAt(s: string, i: nat, separator: Separator): (r: Result<(string, nat), Error>)
    requires i <= |s|
    ensures r.Success? ==> i <= r.value.1 <= |s|
    ensures r.Success? && r.value.1 < |s| ==> s[r.value.1] == separator || s[r.value.1] == '\n'
  {
    if i < |s| && s[i] == '"' then
      match QuotedFrom(s, i, i + 1, "")
      case Failure(error) => Failure(error)
      case Success((field, end)) =>
        if end == |s| || s[end] == separator || s[end] == '\n' then Success((field, end))
        else if s[end] == '\r' && end + 1 < |s| && s[end + 1] == '\n' then Success((field, end + 1))
        else Failure(CharacterAfterQuote(end))
    else
      var end := Text.SkipWhile(s, i, InsideField(separator));
      var field := s[i..end];
      if end < |s| && s[end] == '\n' then Success((Text.StripCarriageReturn(field), end))
      else Success((field, end))
  }

  // The fields from `i` to the end of the row, after those in `done`, and the position of the '\n' (|s| at the end).
  function RowFrom(s: string, i: nat, separator: Separator, done: seq<string>)
    : (r: Result<(seq<string>, nat), Error>)
    requires i <= |s|
    ensures r.Success? ==> i <= r.value.1 <= |s|
    decreases |s| - i
  {
    match FieldAt(s, i, separator)
    case Failure(error) => Failure(error)
    case Success((field, end)) =>
      if end < |s| && s[end] == separator then RowFrom(s, end + 1, separator, done + [field])
      else Success((done + [field], end))
  } by method {
    var n := Size(s);
    var fields := new Buffer<string>();
    var at := i as uint32;
    fields.PutAll(done);
    assert fields.all == done;
    while true
      invariant at <= n && i <= at as nat && fields.Valid() && fresh(fields.Own())
      invariant RowFrom(s, i, separator, done) == RowFrom(s, at as nat, separator, fields.all)
      decreases n - at
    {
      var field, end := "", at;
      if at < n && s[at] == '"' {
        var ok;
        ok, field, end := QuotedFieldAt(s, at, n, separator);
        if !ok {
          match FieldAt(s, at as nat, separator)
          case Failure(error) => return Failure(error);
          case Success((quoted, after)) => field, end := quoted, after as uint32;
        }
      } else {
        field, end := PlainFieldAt(s, at, n, separator);
      }
      fields.Put(field);
      if end == n || s[end] != separator {
        var row := fields.Contents();
        return Success((row, end as nat));
      }
      at := end + 1;
    }
  }

  // FieldAt, for most of the fields in quotes: those without a quote inside, and with a separator or '\n' right after them.
  method QuotedFieldAt(s: string, i: uint32, n: uint32, separator: Separator) returns (ok: bool, field: string, end: uint32)
    requires i < n && n as nat == |s| <= Most && s[i] == '"'
    ensures ok ==> i <= end <= n && FieldAt(s, i as nat, separator) == Success((field, end as nat))
  {
    var quote := i + 1;
    while quote < n && s[quote] != '"'
      invariant i < quote <= n && forall k | i < k < quote :: InsideQuotes()(s[k])
    {
      quote := quote + 1;
    }
    end := quote;
    if end == n || end + 1 == n || (s[end + 1] != separator && s[end + 1] != '\n') { return false, "", i; }
    Text.SkipWhileIs(s, i as nat + 1, end as nat, InsideQuotes());
    field := s[i + 1..end];
    assert QuotedFrom(s, i as nat, i as nat + 1, "") == Success((field, end as nat + 1)) by { assert "" + field == field; }
    return true, field, end + 1;
  }

  // FieldAt, for a field without quotes.
  method PlainFieldAt(s: string, i: uint32, n: uint32, separator: Separator) returns (field: string, end: uint32)
    requires i <= n && n as nat == |s| <= Most && (i < n ==> s[i] != '"')
    ensures i <= end <= n && FieldAt(s, i as nat, separator) == Success((field, end as nat))
  {
    var last := i;
    while last < n && s[last] != separator && s[last] != '\n'
      invariant i <= last <= n && forall k | i <= k < last :: InsideField(separator)(s[k])
    {
      last := last + 1;
    }
    end := last;
    Text.SkipWhileIs(s, i as nat, end as nat, InsideField(separator));
    field := s[i..end];
    if end < n && s[end] == '\n' { field := Text.StripCarriageReturn(field); }
  }

  function RowsFrom(s: string, i: nat, separator: Separator, done: seq<seq<string>>)
    : Result<seq<seq<string>>, Error>
    requires i <= |s|
    decreases |s| - i
  {
    if i == |s| then Success(done)
    else
      match RowFrom(s, i, separator, [])
      case Failure(error) => Failure(error)
      case Success((row, end)) =>
        if end == |s| then Success(done + [row]) else RowsFrom(s, end + 1, separator, done + [row])
  } by method {
    var rows := new Buffer<seq<string>>();
    var at := i;
    rows.PutAll(done);
    assert rows.all == done;
    while at < |s|
      invariant at <= |s| && rows.Valid() && fresh(rows.Own())
      invariant RowsFrom(s, i, separator, done) == RowsFrom(s, at, separator, rows.all)
    {
      match RowFrom(s, at, separator, [])
      case Failure(error) => return Failure(error);
      case Success((row, end)) =>
        rows.Put(row);
        at := if end == |s| then end else end + 1;
    }
    var all := rows.Contents();
    return Success(all);
  }

  // The rows of a text, each with its fields. Rows end at "\n" or "\r\n", optional after the last one. A
  // field in quotes can contain separators, line breaks and doubled quotes. An empty line is a row
  // with one empty field. Rows can have different lengths; the first one is not treated as a header.
  function Parse(s: string, separator: Separator := ','): Result<seq<seq<string>>, Error> {
    RowsFrom(s, 0, separator, [])
  }

  // The row that starts at `start`, and where the next one does: |s| after the last one. For long texts, to have one row in memory
  // and not all. NextIsParse says that these are the rows of Parse.
  function RowAt(s: string, start: nat, separator: Separator := ','): (r: Result<(seq<string>, nat), Error>)
    requires start < |s|
    ensures r.Success? ==> start < r.value.1 <= |s|
  {
    var (row, end) :- RowFrom(s, start, separator, []);
    Success((row, if end == |s| then end else end + 1))
  }

  // Parse goes on at `start` like this, with the rows in `done`.
  lemma NextIsParse(s: string, start: nat, separator: Separator, done: seq<seq<string>>)
    requires start < |s|
    ensures RowsFrom(s, start, separator, done)
         == var (row, next) :- RowAt(s, start, separator);
            RowsFrom(s, next, separator, done + [row])
  {}

  // ---------------------------------------------------------------- writing

  function NeedsNoQuotes(separator: Separator): char -> bool {
    c => c != separator && c != '\n' && c != '\r' && c != '"'
  }

  // A field, in quotes only when it has to be.
  function WriteField(field: string, separator: Separator): string {
    if Text.SkipWhile(field, 0, NeedsNoQuotes(separator)) == |field| then field
    else "\"" + Text.Replace(field, "\"", "\"\"") + "\""
  }

  function WriteFields(fields: seq<string>, separator: Separator): seq<string> {
    seq(|fields|, i requires 0 <= i < |fields| => WriteField(fields[i], separator))
  }

  // Fields with separators in between and "\n" at the end.
  function WriteRow(fields: seq<string>, separator: Separator := ','): string {
    Text.Join(WriteFields(fields, separator), [separator]) + "\n"
  }

  function Write(rows: seq<seq<string>>, separator: Separator := ','): (s: string) {
    if |rows| == 0 then "" else WriteRow(rows[0], separator) + Write(rows[1..], separator)
  } by method {
    var n := Size(rows);
    var out := new Buffer<char>();
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own())
      invariant Write(rows, separator) == out.all + Write(rows[i..], separator)
    {
      assert rows[i..][1..] == rows[i + 1..];
      ghost var before, rest := out.all, Write(rows[i + 1..], separator);
      PutRow(out, rows[i], separator);
      assert before + (WriteRow(rows[i], separator) + rest) == (before + WriteRow(rows[i], separator)) + rest;
    }
    s := out.Contents();
  }

  // Writes WriteRow(fields, separator).
  method PutRow(out: Buffer<char>, fields: seq<string>, separator: Separator)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own()))
    ensures out.all == old(out.all) + WriteRow(fields, separator)
  {
    ghost var written, whole := WriteFields(fields, separator), Text.Join(WriteFields(fields, separator), [separator]);
    if |fields| > 0 {
      var n := Size(fields);
      out.PutAll(WriteField(fields[0], separator));
      for i: uint32 := 1 to n
        invariant out.Valid() && fresh(out.Own() - old(out.Own()))
        invariant old(out.all) + whole == out.all + Text.JoinRest(written, i as nat, [separator])
      {
        ghost var before := out.all;
        out.Put(separator);
        out.PutAll(WriteField(fields[i], separator));
        assert written[i..][1..] == written[i + 1..];
        assert before + Text.JoinRest(written, i as nat, [separator])
            == before + [separator] + written[i] + Text.JoinRest(written, i as nat + 1, [separator]);
      }
    }
    assert out.all == old(out.all) + whole;
    out.Put('\n');
  }

  // ---------------------------------------------------------------- errors as text

  function Describe(error: Error): string {
    match error
    case UnterminatedQuote(position) => "the quote at position " + Format.Nat(position) + " is not closed"
    case CharacterAfterQuote(position) => "unexpected text after the quote at position " + Format.Nat(position)
  }

  // ---------------------------------------------------------------- lemmas

  // Between `k` and the next quote (or the end) there is no quote.
  lemma NoQuotesBefore(field: string, k: nat, end: nat)
    requires k <= end <= |field|
    requires forall j | k <= j < end :: !Text.At(field, j, "\"")
    ensures forall c <- field[k..end] :: c != '"'
  {
    forall c <- field[k..end] ensures c != '"' {
      var j :| k <= j < end && field[j] == c;
      if c == '"' { assert Text.At(field, j, "\""); }
    }
  }

  // Doubles the quotes of field[k..].
  function Doubled(field: string, k: nat): string
    requires k <= |field|
  {
    Text.ReplaceFrom(field, "\"", "\"\"", k)
  }

  // Reading a field up to its closing quote undoes the doubling of its quotes.
  lemma {:isolate_assertions} QuotedFromReplace(s: string, open: nat, i: nat, done: string, field: string, k: nat)
    requires k <= |field| && i <= |s|
    requires Text.At(s, i, Doubled(field, k) + "\"")
    requires var end := i + |Doubled(field, k)| + 1; end < |s| ==> s[end] != '"'
    ensures QuotedFrom(s, open, i, done) == Success((done + field[k..], i + |Doubled(field, k)| + 1))
    decreases |field| - k
  {
    var rest := Doubled(field, k);
    Text.AtConcat(s, i, rest, "\"");
    var next := Text.Find(field, "\"", k);
    if next.None? {
      assert rest == field[k..];
      NoQuotesBefore(field, k, |field|);
      assert field[k..|field|] == field[k..];
      assert s[i + |rest|] == s[i + |rest|..i + |rest| + 1][0];
      Text.SkipWhileAt(s, i, rest, InsideQuotes());
      assert s[i..i + |rest|] == field[k..];
    } else {
      var m := next.value;
      var plain := field[k..m];
      var tail := Doubled(field, m + 1);
      assert rest == plain + "\"\"" + tail;
      assert rest + "\"" == plain + ("\"\"" + (tail + "\""));
      Text.AtConcat(s, i, plain, "\"\"" + (tail + "\""));
      var quote := i + |plain|;
      Text.AtConcat(s, quote, "\"\"", tail + "\"");
      NoQuotesBefore(field, k, m);
      assert field[m] == field[m..m + 1][0] == '"';
      assert s[quote] == s[quote..quote + 2][0] == '"';
      assert s[quote + 1] == s[quote..quote + 2][1] == '"';
      Text.SkipWhileAt(s, i, plain, InsideQuotes());
      assert s[i..quote] == plain;
      QuotedFromReplace(s, open, quote + 2, done + plain + "\"", field, m + 1);
      assert field[k..] == plain + "\"" + field[m + 1..];
      assert done + plain + "\"" + field[m + 1..] == done + field[k..];
    }
  }

  // A written field is read back, wherever it is, when a separator or line end follows.
  lemma FieldAtWriteField(s: string, i: nat, field: string, separator: Separator)
    requires Text.At(s, i, WriteField(field, separator))
    requires var end := i + |WriteField(field, separator)|; end < |s| && (s[end] == separator || s[end] == '\n')
    ensures FieldAt(s, i, separator) == Success((field, i + |WriteField(field, separator)|))
  {
    var text := WriteField(field, separator);
    var end := i + |text|;
    if Text.SkipWhile(field, 0, NeedsNoQuotes(separator)) == |field| {
      assert forall c <- field :: NeedsNoQuotes(separator)(c);
      if |field| > 0 {
        assert s[i] == s[i..end][0] == field[0];
        assert field[0] in field;
      }
      Text.SkipWhileAt(s, i, field, InsideField(separator));
      if |field| > 0 { assert field[|field| - 1] in field; }
    } else {
      var body := Text.Replace(field, "\"", "\"\"") + "\"";
      assert text == "\"" + body;
      Text.AtConcat(s, i, "\"", body);
      assert s[i] == s[i..i + 1][0] == '"';
      QuotedFromReplace(s, i, i + 1, "", field, 0);
      assert "" + field[0..] == field;
    }
  }

  lemma RowFromWriteFields(s: string, i: nat, separator: Separator, done: seq<string>, fields: seq<string>)
    requires |fields| > 0
    requires var text := Text.Join(WriteFields(fields, separator), [separator]);
             Text.At(s, i, text) && i + |text| < |s| && s[i + |text|] == '\n'
    ensures RowFrom(s, i, separator, done)
         == Success((done + fields, i + |Text.Join(WriteFields(fields, separator), [separator])|))
    decreases |fields|
  {
    var written := WriteFields(fields, separator);
    var text := Text.Join(written, [separator]);
    var first := WriteField(fields[0], separator);
    if |fields| == 1 {
      assert text == first;
      FieldAtWriteField(s, i, fields[0], separator);
      assert fields == [fields[0]];
    } else {
      var rest := Text.Join(written[1..], [separator]);
      assert written[1..] == WriteFields(fields[1..], separator);
      assert text == first + ([separator] + rest);
      Text.AtConcat(s, i, first, [separator] + rest);
      Text.AtConcat(s, i + |first|, [separator], rest);
      assert s[i + |first|] == s[i + |first|..i + |first| + 1][0] == separator;
      FieldAtWriteField(s, i, fields[0], separator);
      RowFromWriteFields(s, i + |first| + 1, separator, done + [fields[0]], fields[1..]);
      assert done + [fields[0]] + fields[1..] == done + fields;
    }
  }

  lemma RowsFromWrite(s: string, i: nat, separator: Separator, done: seq<seq<string>>, rows: seq<seq<string>>)
    requires forall row <- rows :: |row| > 0
    requires i <= |s| && s[i..] == Write(rows, separator)
    ensures RowsFrom(s, i, separator, done) == Success(done + rows)
    decreases |rows|
  {
    if |rows| == 0 {
      assert done + rows == done;
    } else {
      assert rows[0] in rows && forall row <- rows[1..] :: row in rows;
      var fields := Text.Join(WriteFields(rows[0], separator), [separator]);
      var rest := Write(rows[1..], separator);
      assert s[i..] == fields + "\n" + rest;
      var end := i + |fields|;
      assert s[i..end] == s[i..][..|fields|] == fields;
      assert s[end] == s[i..][|fields|] == '\n';
      assert s[end + 1..] == s[i..][|fields| + 1..] == rest;
      RowFromWriteFields(s, i, separator, [], rows[0]);
      assert [] + rows[0] == rows[0];
      RowsFromWrite(s, end + 1, separator, done + [rows[0]], rows[1..]);
      assert done + [rows[0]] + rows[1..] == done + rows;
    }
  }

  // Parse undoes Write, for any text in the fields. A row needs at least one field: a row without
  // fields cannot be told from one with an empty field.
  lemma ParseWrite(rows: seq<seq<string>>, separator: Separator)
    requires forall row <- rows :: |row| > 0
    ensures Parse(Write(rows, separator), separator) == Success(rows)
  {
    var s := Write(rows, separator);
    assert s[0..] == s;
    RowsFromWrite(s, 0, separator, [], rows);
    assert [] + rows == rows;
  }
}
