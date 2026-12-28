// Plus.Rows: values of a datatype as the rows of a CSV file. The schema of the datatype is the whole description: a column for each
// field, under its name in JSON. Pure and verified.
//
//   Rows.Write(TaskSchema(), tasks)   the names, and a row for each task
//   Rows.Read(NewTaskSchema(), text)  the same back, with the rules of the schema checked
//
// Columns are found by their names in the first row, in any order. Other columns are left alone. An empty field is null, or what the
// schema says for a field that is left out.
module Plus.Rows {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened Values = Json
  import S = Schema
  import Csv
  import Format
  import Plain
  import Text

  datatype Error =
    | NotCsv(error: Csv.Error)
    // There is not even a row with names.
    | Empty
    | NoColumn(name: string)
    // Two columns with the name of one field.
    | SameColumn(name: string)
    | MoreCells(row: nat)
    // `row` as a spreadsheet counts: the names are in row 1.
    | WrongRow(row: nat, problems: seq<S.Problem>)

  function Describe(error: Error): string {
    match error
    case NotCsv(error) => Csv.Describe(error)
    case Empty => "there is no first row with names"
    case NoColumn(name) => "there is no column " + name
    case SameColumn(name) => "there are several columns " + name
    case MoreCells(row) => "row " + Format.Nat(row) + " has more cells than there are columns"
    case WrongRow(row, problems) => "row " + Format.Nat(row) + ": " + S.DescribeReadError(S.Invalid(problems))
  }

  // ---------------------------------------------------------------- writing

  function Names(properties: seq<S.Property>): seq<string> {
    seq(|properties|, i requires 0 <= i < |properties| => properties[i].name)
  }

  function CellOf(fields: seq<(string, Json)>, name: string): string {
    match Get(fields, name) case Some(json) => Plain.TextOf(json) case None => ""
  }

  function Cells(properties: seq<S.Property>, json: Json): seq<string> {
    var fields := if json.Object? then json.fields else [];
    seq(|properties|, i requires 0 <= i < |properties| => CellOf(fields, properties[i].name))
  }

  // Header and Row are for files that are written piece by piece.
  function Header<T>(schema: S.Schema<T>, separator: Csv.Separator := ','): string
    requires schema.shape.ObjectShape?
  {
    Csv.WriteRow(Names(schema.shape.properties), separator)
  }

  function CellsOf<T>(schema: S.Schema<T>, xs: seq<T>): seq<seq<string>>
    requires schema.shape.ObjectShape?
  {
    seq(|xs|, i requires 0 <= i < |xs| => Cells(schema.shape.properties, schema.write(xs[i])))
  }

  // Without the names.
  function WriteRows<T>(schema: S.Schema<T>, xs: seq<T>, separator: Csv.Separator := ','): string
    requires schema.shape.ObjectShape?
  {
    Csv.Write(CellsOf(schema, xs), separator)
  }

  function Write<T>(schema: S.Schema<T>, xs: seq<T>, separator: Csv.Separator := ','): string
    requires schema.shape.ObjectShape?
  {
    Header(schema, separator) + WriteRows(schema, xs, separator)
  }

  // ---------------------------------------------------------------- reading

  function PlaceOf(names: seq<string>, name: string): Option<nat> {
    if |names| == 0 then None
    else if names[0] == name then Some(0)
    else
      var i :- PlaceOf(names[1..], name);
      Some(i + 1)
  } by method {
    assert names[0..] == names;
    var place := PlaceFrom(names, name, 0);
    return if place < |names| as uint32 then Some(place as nat) else None;
  }

  // The first place of the name from `start` on, or how many names there are.
  method PlaceFrom(names: seq<string>, name: string, start: uint32) returns (place: uint32)
    requires start as nat <= |names|
    ensures start <= place && place as nat <= |names| <= Most && (place as nat == |names| <==> name !in names[start..])
    ensures PlaceOf(names[start..], name) == if place as nat == |names| then None else Some((place - start) as nat)
  {
    var n := Size(names);
    place := start;
    while place < n && names[place] != name
      invariant start <= place <= n && name !in names[start..place]
      invariant PlaceOf(names[start..], name) ==
                match PlaceOf(names[place..], name) case Some(i) => Some((place - start) as nat + i) case None => None
    {
      assert names[place..][1..] == names[place + 1..];
      assert names[start..place + 1] == names[start..place] + [names[place]];
      place := place + 1;
    }
    assert names[start..] == names[start..place] + names[place..];
    if place < n { assert names[place..][0] == name; }
  }

  // Where each property is in the rows, or the name of a missing one that has to be there.
  function Places(properties: seq<S.Property>, names: seq<string>): Result<seq<Option<nat>>, Error> {
    if |properties| == 0 then Success([])
    else
      var place := PlaceOf(names, properties[0].name);
      if place.None? && properties[0].required then Failure(NoColumn(properties[0].name))
      else if place.Some? && place.value < |names| && properties[0].name in names[place.value + 1..] then Failure(SameColumn(properties[0].name))
      else
        var rest :- Places(properties[1..], names);
        Success([place] + rest)
  } by method {
    var all: seq<Option<nat>> := [];
    var n := Size(names);
    AfterAll([], [], Places(properties, names));
    assert properties[0..] == properties && names[0..] == names;
    for i := 0 to |properties|
      invariant Places(properties, names) == After(all, Places(properties[i..], names))
    {
      ghost var before := all;
      assert properties[i..][0] == properties[i] && properties[i..][1..] == properties[i + 1..];
      var name := properties[i].name;
      var place := PlaceFrom(names, name, 0);
      if place == n {
        if properties[i].required { return Failure(NoColumn(name)); }
        all := all + [None];
      } else {
        var another := PlaceFrom(names, name, place + 1);
        if another < n { return Failure(SameColumn(name)); }
        all := all + [Some(place as nat)];
      }
      AfterAll(before, all[|before|..], Places(properties[i + 1..], names));
    }
    assert all + [] == all;
    return Success(all);
  }

  ghost function After<T>(first: seq<T>, r: Result<seq<T>, Error>): Result<seq<T>, Error> {
    match r case Success(rest) => Success(first + rest) case Failure(error) => Failure(error)
  }

  lemma AfterAll<T>(a: seq<T>, b: seq<T>, r: Result<seq<T>, Error>)
    ensures After(a, After(b, r)) == After(a + b, r) && After([], r) == r
  {
    if r.Success? { assert a + (b + r.value) == (a + b) + r.value && [] + r.value == r.value; }
  }

  // None is a field that is left out.
  function JsonOfCell(property: S.Property, text: string): Option<Json> {
    if text == "" && property.shape.OptionShape? then Some(Null)
    else if text == "" && !property.required then None
    else Some(Plain.JsonOf(property.shape, text))
  }

  function FieldsOf(properties: seq<S.Property>, places: seq<Option<nat>>, row: seq<string>): seq<(string, Json)>
    requires |places| == |properties|
  {
    if |properties| == 0 then []
    else
      (if places[0].Some? && places[0].value < |row| then
         match JsonOfCell(properties[0], row[places[0].value])
         case Some(json) => [(properties[0].name, json)]
         case None => []
       else [])
      + FieldsOf(properties[1..], places[1..], row)
  } by method {
    var all: seq<(string, Json)> := [];
    assert properties[0..] == properties && places[0..] == places;
    for i := 0 to |properties|
      invariant FieldsOf(properties, places, row) == all + FieldsOf(properties[i..], places[i..], row)
    {
      assert properties[i..][0] == properties[i] && properties[i..][1..] == properties[i + 1..];
      assert places[i..][0] == places[i] && places[i..][1..] == places[i + 1..];
      if places[i].Some? && places[i].value < |row| {
        var json := JsonOfCell(properties[i], row[places[i].value]);
        if json.Some? { all := all + [(properties[i].name, json.value)]; }
      }
    }
    return all;
  }

  // Something after the last column that has a name. Spreadsheets leave empty cells there.
  predicate HasMore(row: seq<string>, count: nat) {
    exists k | count <= k < |row| :: row[k] != ""
  } by method {
    if |row| <= count { return false; }
    for k := count to |row|
      invariant forall j | count <= j < k :: row[j] == ""
    {
      if row[k] != "" { return true; }
    }
    return false;
  }

  // From the i-th row on; row 0 has the names. An empty line says nothing, unless there is one column only and that can
  // be empty.
  function {:tailrecursion} ReadFrom<T>(schema: S.Schema<T>, places: seq<Option<nat>>, rows: seq<seq<string>>, i: nat, done: seq<T>)
    : Result<seq<T>, Error>
    requires schema.shape.ObjectShape? && |places| == |schema.shape.properties| && 1 <= i <= |rows|
    decreases |rows| - i
  {
    if i == |rows| then Success(done)
    else if rows[i] == [""] && |rows[0]| > 1 then ReadFrom(schema, places, rows, i + 1, done)
    else if HasMore(rows[i], |rows[0]|) then Failure(MoreCells(i + 1))
    else
      match schema.read(Json.Object(FieldsOf(schema.shape.properties, places, rows[i])))
      case Failure(problems) =>
        if rows[i] == [""] then ReadFrom(schema, places, rows, i + 1, done) else Failure(WrongRow(i + 1, problems))
      case Success(x) => ReadFrom(schema, places, rows, i + 1, done + [x])
  }

  function ReadRows<T>(schema: S.Schema<T>, rows: seq<seq<string>>): Result<seq<T>, Error>
    requires schema.shape.ObjectShape?
  {
    if |rows| == 0 then Failure(Empty)
    else
      match Places(schema.shape.properties, rows[0])
      case Failure(error) => Failure(error)
      case Success(places) =>
        PlacesCount(schema.shape.properties, rows[0]);
        ReadFrom(schema, places, rows, 1, [])
  }

  // Spreadsheets put this at the start.
  const Mark := "\U{FEFF}"

  function Read<T>(schema: S.Schema<T>, text: string, separator: Csv.Separator := ','): Result<seq<T>, Error>
    requires schema.shape.ObjectShape?
  {
    match Csv.Parse(if Mark <= text then text[1..] else text, separator)
    case Failure(error) => Failure(NotCsv(error))
    case Success(rows) => ReadRows(schema, rows)
  }

  // ---------------------------------------------------------------- lemmas

  lemma PlacesCount(properties: seq<S.Property>, names: seq<string>)
    ensures Places(properties, names).Success? ==> |Places(properties, names).value| == |properties|
  {}

  // Whether the row says all that the JSON says. It does for texts, numbers, choices and times. An empty text in a field that can be
  // left out does not: that is null.
  predicate IsKept(properties: seq<S.Property>, json: Json) {
    json.Object? && |json.fields| == |properties|
    && forall i | 0 <= i < |properties| ::
         json.fields[i].0 == properties[i].name && JsonOfCell(properties[i], Plain.TextOf(json.fields[i].1)) == Some(json.fields[i].1)
  }

  lemma PlaceOfName(names: seq<string>, i: nat)
    requires i < |names| && forall a, b | 0 <= a < b < |names| :: names[a] != names[b]
    ensures PlaceOf(names, names[i]) == Some(i)
  {
    if i > 0 { assert names[1..][i - 1] == names[i]; PlaceOfName(names[1..], i - 1); }
  }

  // Every property in its own place.
  function InOrder(k: nat, count: nat): (places: seq<Option<nat>>)
    decreases count
    ensures |places| == count
  {
    if count == 0 then [] else [Some(k)] + InOrder(k + 1, count - 1)
  }

  lemma PlacesOfNames(properties: seq<S.Property>, k: nat)
    requires S.DistinctNames(properties) && k <= |properties|
    ensures Places(properties[k..], Names(properties)) == Success(InOrder(k, |properties| - k))
    decreases |properties| - k
  {
    if k < |properties| {
      PlaceOfName(Names(properties), k);
      PlacesOfNames(properties, k + 1);
      assert properties[k..][0] == properties[k] && properties[k..][1..] == properties[k + 1..];
      assert Names(properties)[k] == properties[k].name;
    }
  }

  lemma GetOfField(fields: seq<(string, Json)>, i: nat)
    requires i < |fields| && forall a, b | 0 <= a < b < |fields| :: fields[a].0 != fields[b].0
    ensures Get(fields, fields[i].0) == Some(fields[i].1)
  {
    if i > 0 { assert fields[1..][i - 1] == fields[i]; GetOfField(fields[1..], i - 1); }
  }

  lemma FieldsOfCells(properties: seq<S.Property>, json: Json, k: nat)
    requires S.DistinctNames(properties) && IsKept(properties, json) && k <= |properties|
    ensures FieldsOf(properties[k..], InOrder(k, |properties| - k), Cells(properties, json))
            == json.fields[k..]
    decreases |properties| - k
  {
    if k < |properties| {
      forall a, b | 0 <= a < b < |json.fields| ensures json.fields[a].0 != json.fields[b].0 {}
      GetOfField(json.fields, k);
      FieldsOfCells(properties, json, k + 1);
      assert properties[k..][0] == properties[k] && properties[k..][1..] == properties[k + 1..];
      assert InOrder(k, |properties| - k)[1..] == InOrder(k + 1, |properties| - (k + 1));
      assert json.fields[k..] == [json.fields[k]] + json.fields[k + 1..];
    }
  }

  lemma ReadFromCells<T(!new)>(schema: S.Schema<T>, places: seq<Option<nat>>, rows: seq<seq<string>>, xs: seq<T>, i: nat)
    requires schema.shape.ObjectShape? && S.Correct(schema) && S.DistinctNames(schema.shape.properties) && |schema.shape.properties| > 0
    requires forall x <- xs :: schema.holds(x) && IsKept(schema.shape.properties, schema.write(x))
    requires places == InOrder(0, |schema.shape.properties|)
    requires rows == [Names(schema.shape.properties)] + CellsOf(schema, xs) && 1 <= i <= |rows|
    ensures ReadFrom(schema, places, rows, i, xs[..i - 1]) == Success(xs)
    decreases |rows| - i
  {
    if i < |rows| {
      var properties, x := schema.shape.properties, xs[i - 1];
      assert x in xs && rows[i] == Cells(properties, schema.write(x));
      FieldsOfCells(properties, schema.write(x), 0);
      assert properties[0..] == properties && schema.write(x).fields[0..] == schema.write(x).fields;
      assert schema.read(Json.Object(FieldsOf(properties, places, rows[i]))) == Success(x);
      assert xs[..i - 1] + [x] == xs[..i];
      ReadFromCells(schema, places, rows, xs, i + 1);
    } else {
      assert xs[..i - 1] == xs;
    }
  }

  // What is written is read back, when a row can say it.
  lemma ReadWrite<T(!new)>(schema: S.Schema<T>, xs: seq<T>, separator: Csv.Separator)
    requires schema.shape.ObjectShape? && S.Correct(schema) && S.DistinctNames(schema.shape.properties) && |schema.shape.properties| > 0
    requires forall x <- xs :: schema.holds(x) && IsKept(schema.shape.properties, schema.write(x))
    requires !(Mark <= Write(schema, xs, separator))
    ensures Read(schema, Write(schema, xs, separator), separator) == Success(xs)
  {
    var properties := schema.shape.properties;
    var rows := [Names(properties)] + CellsOf(schema, xs);
    assert rows[1..] == CellsOf(schema, xs);
    assert Csv.Write(rows, separator) == Write(schema, xs, separator);
    Csv.ParseWrite(rows, separator);
    PlacesOfNames(properties, 0);
    assert properties[0..] == properties;
    ReadFromCells(schema, InOrder(0, |properties|), rows, xs, 1);
    assert xs[..0] == [];
  }
}
