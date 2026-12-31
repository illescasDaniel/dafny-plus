// Plus.Tables: tables as typed values, and the statements for them. Pure and verified; running a
// statement is for Plus.Db.
//
//   function Id(): Column<int> { Col("notes", "id", Ints()).Generated() }
//   function Title(): Column<string> { Col("notes", "title", Texts()) }
//   function Notes(): Table<Note> {
//     Table2("notes", Id().From((n: Note) => n.id), Title().From((n: Note) => n.title),
//            make := (id, title) => Note(id, title))
//   }
//
//   From(Notes()).Where(Title().Contains("milk")).OrderBy(Id().Descending()).Limit(10)
module Plus.Tables {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import Json
  import S = Schema
  import Format
  import Hex
  import Utf8
  import Parse
  import Std.Arithmetic.DivMod
  import Std.Arithmetic.Mul

  // ---------------------------------------------------------------- column types

  datatype Kind = BoolKind | IntKind | TextKind | BlobKind

  // indexed: MySQL has no keys on texts without a limit.
  function KindCode(kind: Kind, indexed: bool): Statement {
    match kind
    case BoolKind => [CodeFor("INTEGER", "BOOLEAN", "BOOLEAN")]
    case IntKind => [CodeFor("INTEGER", "BIGINT", "BIGINT")]
    case TextKind => [CodeFor("TEXT", "TEXT", if indexed then "VARCHAR(256)" else "LONGTEXT")]   // see ShortText
    case BlobKind => [CodeFor("BLOB", "BYTEA", if indexed then "VARBINARY(255)" else "LONGBLOB")]
  }

  // How a T is kept in a column. `holds` says for which values Correct promises the way back.
  datatype Type<!T> = Type(
    kind: Kind,
    nullable: bool,
    ghost holds: T -> bool,
    write: T -> Value,
    read: Value -> Option<T>)

  ghost predicate CorrectType<T(!new)>(kind: Type<T>) {
    && (forall x: T :: kind.holds(x) ==> kind.read(kind.write(x)) == Some(x))
    && (forall value: Value :: kind.read(value).Some? ==> kind.holds(kind.read(value).value))
  }

  // 64 bits, in every database. A larger number is refused when it is written (ValueOutOfRange).
  function Ints(): Type<int> {
    Type(IntKind, false, _ => true, (n: int) => Int(n), (v: Value) => if v.Int? then Some(v.n) else None)
  }

  function Nats(): Type<nat> {
    var write: nat -> Value := n => Int(n);
    var read: Value -> Option<nat> := (v: Value) => if v.Int? && v.n >= 0 then Some(v.n) else None;
    Type(IntKind, false, _ => true, write, read)
  }

  // For fields of type Positive. A 0 in the database is an error when it is read, not a value.
  function Positives(): Type<S.Positive> {
    var write: S.Positive -> Value := n => Int(n);
    var read: Value -> Option<S.Positive> := (v: Value) => if v.Int? && v.n > 0 then Some(v.n) else None;
    Type(IntKind, false, _ => true, write, read)
  }

  // SQLite and MySQL have no BOOLEAN and keep 0 and 1.
  function Bools(): Type<bool> {
    Type(BoolKind, false, _ => true, (b: bool) => Bool(b), (v: Value) =>
      if v.Bool? then Some(v.b) else if v == Int(0) then Some(false) else if v == Int(1) then Some(true) else None)
  }

  function Texts(): Type<string> {
    Type(TextKind, false, _ => true, (s: string) => Text(s), (v: Value) => if v.Text? then Some(v.s) else None)
  }

  function Blobs(): Type<seq<uint8>> {
    Type(BlobKind, false, _ => true, (b: seq<uint8>) => Blob(b), (v: Value) => if v.Blob? then Some(v.bytes) else None)
  }

  function ReadNullable<T>(value: Value, read: Value -> Option<T>): Option<Option<T>> {
    if value.Null? then Some(None)
    else
      match read(value)
      case Some(x) => Some(Some(x))
      case None => None
  }

  // NULL is None. For any type but another Nullable.
  function Nullable<T>(kind: Type<T>): Type<Option<T>> {
    Type(kind.kind, true, (x: Option<T>) => x.Some? ==> kind.holds(x.value) && !kind.write(x.value).Null?,
         (x: Option<T>) => if x.Some? then kind.write(x.value) else Null, (v: Value) => ReadNullable(v, kind.read))
  }

  // Values that have names, kept as those names: Choice([("low", Low), ("high", High)]).
  function Choice<T(==)>(options: seq<(string, T)>): Type<T> {
    Type(TextKind, false, (x: T) => exists option <- options :: option.1 == x,
         (x: T) => Text(S.NameOf(options, x)), (v: Value) => if v.Text? then S.Named(options, v.s) else None)
  }

  // The same column for another type: As(Ints(), n => Clock.Instant(n), (t: Clock.Instant) => t.unixMilliseconds).
  function As<A, T>(kind: Type<A>, make: A -> T, split: T -> A): Type<T> {
    Type(kind.kind, kind.nullable, (x: T) => kind.holds(split(x)), (x: T) => kind.write(split(x)), (v: Value) =>
      match kind.read(v)
      case Some(a) => Some(make(a))
      case None => None)
  }

  // Any value with a Plus.Schema, kept as JSON text.
  function JsonOf<T>(schema: S.Schema<T>): Type<T> {
    Type(TextKind, false, (x: T) => schema.holds(x) && Json.Fits(schema.write(x)), (x: T) => Text(S.ToText(schema, x)),
         (v: Value) => if v.Text? then S.OfText(schema, v.s).ToOption() else None)
  }

  // ---------------------------------------------------------------- columns

  // A column of a table, or of a table under another name (Table.As).
  datatype Ref = Ref(table: string, column: string)
  {
    // "notes"."id"
    function Full(): Statement { [Name(table), Code("."), Name(column)] }
  }

  datatype Deletion = Refuse | Cascade | SetNull

  datatype Rules = Rules(
    key: bool,                 // part of the primary key
    generated: bool,           // the database numbers new rows
    unique: bool,
    references: Option<Ref>,
    onDelete: Deletion,        // what happens to this row when the referenced one is deleted
    initial: Option<Value>)    // for rows that exist when the column is added

  {
    // MySQL keeps texts in such a column in at most 255 characters, and blobs in 255 bytes.
    predicate Indexed() { key || unique || references.Some? }
  }

  const NoRules := Rules(false, false, false, None, Refuse, None)

  // What a column is, without the type of its values.
  datatype Info = Info(ref: Ref, kind: Kind, nullable: bool, rules: Rules)

  datatype Column<!T> = Column(ref: Ref, kind: Type<T>, rules: Rules)
  {
    function About(): Info { Info(ref, kind.kind, kind.nullable, rules) }

    // ---- rules
    function Key(): Column<T> { this.(rules := rules.(key := true)) }
    // The primary key, all of it, numbered by the database: Insert ignores the value in the row and returns
    // the row with the new one.
    function Generated(): Column<T>
      requires kind.kind.IntKind?
    {
      this.(rules := rules.(key := true, generated := true))
    }
    function Unique(): Column<T> { this.(rules := rules.(unique := true)) }
    function References<U>(other: Column<U>, onDelete: Deletion := Refuse): Column<T> {
      this.(rules := rules.(references := Some(other.ref), onDelete := onDelete))
    }
    function Initially(value: T): Column<T> { this.(rules := rules.(initial := Some(kind.write(value)))) }

    // ---- conditions. For a column that is Nullable, None is equal to None and neither less nor greater than
    // anything: AtMost(None) and AtLeast(None) are Is(None), Below(None) and Above(None) are never true.
    function Is(value: T): Condition { Compare(ref, Equal, kind.write(value)) }
    function IsNot(value: T): Condition { Not(Is(value)) }
    function Below(value: T): Condition { Compare(ref, Less, kind.write(value)) }
    function AtMost(value: T): Condition { Compare(ref, LessOrEqual, kind.write(value)) }
    function Above(value: T): Condition { Compare(ref, Greater, kind.write(value)) }
    function AtLeast(value: T): Condition { Compare(ref, GreaterOrEqual, kind.write(value)) }
    // For some thousands of values: every one is an argument, and databases take 30000 or so.
    function OneOf(values: seq<T>): Condition {
      Condition.OneOf(ref, seq(|values|, i requires 0 <= i < |values| => kind.write(values[i])))
    }
    function IsNull(): Condition { Compare(ref, Equal, Null) }
    // The same value as in another column, for joins. As everywhere in SQL, NULL matches nothing, not even NULL.
    function Matches<U>(other: Column<U>): Condition { SameAs(ref, other.ref) }
    // For columns with text. Whether case matters: not for A to Z; beyond that, databases differ.
    function Contains(text: string): Condition {
      if ForLike(text) then Like(ref, "%" + LikeText(text) + "%") else Within(ref, text, false)
    }
    function StartsWith(text: string): Condition { if ForLike(text) then Like(ref, LikeText(text) + "%") else Within(ref, text, true) }

    // ---- order and changes
    function Ascending(): Order { Order(ref, false, if kind.nullable then NullsFirst else NoNulls, kind.kind) }
    function Descending(): Order { Order(ref, true, if kind.nullable then NullsLast else NoNulls, kind.kind) }
    function To(value: T): Assignment { Assign(ref, Arg(kind.write(value))) }
    // The value it has, plus `n`. No other change can get in between. Not for JsonOf(Decimals(2)), which is a text for the database:
    // keep such a number as Ints().
    function Increase(n: int): Assignment
      requires kind.kind.IntKind?
    { Assign(ref, ref.Full() + [Code(" + "), Argument(Int(n))]) }

    // For Table1 to Table10: in a row, this column has the value that `from` gives.
    function From<Row>(from: Row -> T): Filled<Row, T> { Filled(this, from) }

    // The column of the same table under another name.
    function In(name: string): Column<T> { this.(ref := ref.(table := name)) }
  }

  // A column of a table, and where its value in a row comes from.
  datatype Filled<!Row, !T> = Filled(column: Column<T>, from: Row -> T)

  // A column without rules: Col("notes", "title", Texts()).
  function Col<T>(table: string, name: string, kind: Type<T>): Column<T> {
    Column(Ref(table, name), kind, NoRules)
  }

  // ---------------------------------------------------------------- conditions

  datatype Operator = Equal | Less | LessOrEqual | Greater | GreaterOrEqual

  // True or false for every row, as in Dafny: a comparison with a NULL column is false (except Is(None)),
  // and Not of it is true. SQL's third truth value never shows.
  datatype Condition =
    | Always
    | Compare(ref: Ref, operator: Operator, value: Value)
    | SameAs(ref: Ref, other: Ref)
    | OneOf(ref: Ref, values: seq<Value>)
    | Like(ref: Ref, pattern: string)
    // The text is somewhere in it, or at its start. For the texts that are not ForLike.
    | Within(ref: Ref, text: string, atStart: bool)
    // For Query.Having.
    | CompareTotal(total: Total, operator: Operator, value: Value)
    | And(left: Condition, right: Condition)
    | Or(left: Condition, right: Condition)
    | Not(condition: Condition)
    // Your own SQL. Pieces keep values safe here too.
    | Where(sql: Statement)
  {
    function AndAlso(other: Condition): Condition {
      if this.Always? then other else if other.Always? then this else And(this, other)
    }
    function OrElse(other: Condition): Condition { Or(this, other) }

    function ToSql(): Statement
      decreases this
    {
      match this
      case Always => [Code("1 = 1")]
      case Compare(ref, operator, value) =>
        if value.Null? then
          (if operator.Equal? || operator.LessOrEqual? || operator.GreaterOrEqual?
           then ref.Full() + [Code(" IS NULL")] else [Code("1 = 0")])
        else ref.Full() + [Code(OperatorCode(operator)), Argument(value)]
      case SameAs(ref, other) => ref.Full() + [Code(" = ")] + other.Full()
      case OneOf(ref, values) =>
        var some := NotNull(values);
        var inList := if some == [] then [Code("1 = 0")]
                      else ref.Full() + [Code(" IN (")] + Joined(ArgumentsOf(some), ", ") + [Code(")")];
        if Null in values then [Code("(")] + inList + [Code(" OR ")] + ref.Full() + [Code(" IS NULL)")] else inList
      case Like(ref, pattern) =>
        [CodeFor("", "", "LOWER(")] + ref.Full()
        + [CodeFor(" LIKE ", " ILIKE ", ") LIKE LOWER("), Argument(Text(pattern)), CodeFor("", "", ")"), Code(" ESCAPE '!'")]
        // SQLite would see only what comes before it: "%" finds every row.
        + (if '\0' in pattern then [CodeFor(" AND 1 = 0", "", "")] else [])
      case Within(ref, text, atStart) =>
        [CodeFor("INSTR(LOWER(", "STRPOS(LOWER(", "INSTR(LOWER(")] + ref.Full() + [Code("), LOWER("), Argument(Text(text))]
        + [Code(if atStart then ")) = 1" else ")) > 0")]
      case CompareTotal(total, operator, value) => total.ToSql() + [Code(OperatorCode(operator)), Argument(value)]
      case And(left, right) => [Code("(")] + left.ToSql() + [Code(" AND ")] + right.ToSql() + [Code(")")]
      case Or(left, right) => [Code("(")] + left.ToSql() + [Code(" OR ")] + right.ToSql() + [Code(")")]
      case Not(condition) => [Code("((")] + condition.ToSql() + [Code(") IS NOT TRUE)")]
      case Where(sql) => [Code("(")] + sql + [Code(")")]
    }
  }

  // LIKE of SQLite takes a pattern to end at U+0000, so it would find every row, and takes the last three characters here for the same.
  predicate ForLike(text: string) {
    '\0' !in text && '\U{FFFD}' !in text && '\U{FFFE}' !in text && '\U{FFFF}' !in text
  }

  function OperatorCode(operator: Operator): string {
    match operator
    case Equal => " = "
    case Less => " < "
    case LessOrEqual => " <= "
    case Greater => " > "
    case GreaterOrEqual => " >= "
  }

  function NotNull(values: seq<Value>): seq<Value> {
    if |values| == 0 then [] else (if values[0].Null? then [] else [values[0]]) + NotNull(values[1..])
  } by method {
    var all: seq<Value> := [];
    assert values[0..] == values;
    for i := 0 to |values|
      invariant NotNull(values) == all + NotNull(values[i..])
    {
      assert values[i..][1..] == values[i + 1..];
      if !values[i].Null? {
        all := all + [values[i]];
      }
    }
    return all;
  }

  function ArgumentsOf(values: seq<Value>): seq<Statement> {
    seq(|values|, i requires 0 <= i < |values| => Arg(values[i]))
  }

  datatype Nulls = NoNulls | NullsFirst | NullsLast

  datatype Order =
    | Order(ref: Ref, descending: bool, nulls: Nulls, kind: Kind)
    | OrderOfTotal(total: Total, descending: bool, nulls: Nulls)
  {
    // Where rows without a value go. If not said, before all others when ascending and after them when
    // descending, in every database: SelectStatement sees to that for Nullable columns and for tables of a LeftJoin.
    function EmptyFirst(): Order { this.(nulls := NullsFirst) }
    function EmptyLast(): Order { this.(nulls := NullsLast) }

    function ToSql(): Statement {
      var what := if this.Order? then ref.Full() else total.ToSql();
      // MySQL cannot say where NULL goes: it is less than anything. Another order before this one does it.
      var before := if nulls.NullsFirst? && descending then ToText(what, MySql) + " IS NULL DESC, "
                    else if nulls.NullsLast? && !descending then ToText(what, MySql) + " IS NULL ASC, " else "";
      var place := match nulls case NoNulls => "" case NullsFirst => " NULLS FIRST" case NullsLast => " NULLS LAST";
      [CodeFor("", "", before)] + what + [Code(if descending then " DESC" else " ASC"), CodeFor(place, place, "")]
    }
  }

  // A column and its new value, for UpdateStatement.
  datatype Assignment = Assign(ref: Ref, value: Statement)

  // ---------------------------------------------------------------- rows

  datatype ReadError =
    // The value of this column is not one that its type can have.
    | WrongValue(column: string, value: Value)
    // The statement returned rows of another length.
    | WrongLength(expected: nat, got: nat)

  // Several columns together, read into one value.
  datatype Fields<!T> = Fields(
    columns: seq<Info>,
    ghost holds: T -> bool,
    write: T -> seq<Value>,
    read: seq<Value> -> Result<T, ReadError>)

  ghost predicate CorrectFields<T(!new)>(f: Fields<T>) {
    && (forall x: T :: |f.write(x)| == |f.columns|)
    && (forall x: T :: f.holds(x) ==> f.read(f.write(x)) == Success(x))
    && (forall row: seq<Value> :: f.read(row).Success? ==> f.holds(f.read(row).value))
  }

  function ReadColumn<T>(row: seq<Value>, name: string, read: Value -> Option<T>): Result<T, ReadError> {
    if |row| != 1 then Failure(WrongLength(1, |row|))
    else
      match read(row[0])
      case Some(x) => Success(x)
      case None => Failure(WrongValue(name, row[0]))
  }

  function One<T>(column: Column<T>): Fields<T> {
    Fields([column.About()], column.kind.holds, (x: T) => [column.kind.write(x)],
           (row: seq<Value>) => ReadColumn(row, column.ref.column, column.kind.read))
  }

  function ReadBoth<A, B>(
    row: seq<Value>, middle: nat, a: seq<Value> -> Result<A, ReadError>, b: seq<Value> -> Result<B, ReadError>)
    : Result<(A, B), ReadError>
  {
    if |row| < middle then Failure(WrongLength(middle, |row|))
    else
      var x :- a(row[..middle]);
      var y :- b(row[middle..]);
      Success((x, y))
  }

  function Both<A, B>(a: Fields<A>, b: Fields<B>): Fields<(A, B)> {
    Fields(a.columns + b.columns, (x: (A, B)) => a.holds(x.0) && b.holds(x.1),
           (x: (A, B)) => a.write(x.0) + b.write(x.1),
           (row: seq<Value>) => ReadBoth(row, |a.columns|, a.read, b.read))
  }

  function Shaped<A, T>(f: Fields<A>, make: A -> T, split: T -> A): Fields<T> {
    Fields(f.columns, (x: T) => f.holds(split(x)), (x: T) => f.write(split(x)), (row: seq<Value>) =>
      match f.read(row)
      case Success(a) => Success(make(a))
      case Failure(error) => Failure(error))
  }

  // ---------------------------------------------------------------- tables

  // A table whose rows are values of type Row. `alias` is the name that its columns go by in a query.
  datatype Table<!Row> = Table(name: string, alias: string, fields: Fields<Row>)
  {
    // The same table under another name, to join it with itself. Use Column.In(alias) for its columns.
    function As(alias: string): Table<Row> {
      Table(name, alias, fields.(columns := seq(|fields.columns|, i requires 0 <= i < |fields.columns| =>
        fields.columns[i].(ref := fields.columns[i].ref.(table := alias)))))
    }

    // Queries can start from the table: Notes.Where(Id.Is(7)) is From(Notes).Where(Id.Is(7)).
    function Where(condition: Condition): Query<Row> { From(this).Where(condition) }
    function WhereSome<V>(value: Option<V>, make: V -> Condition): Query<Row> { From(this).WhereSome(value, make) }
    function OrderBy(order: Order): Query<Row> { From(this).OrderBy(order) }

    function Source(): Statement {
      [Name(name)] + if alias == name then [] else [Code(" AS "), Name(alias)]
    }
  }

  function MakeTable<A, Row>(name: string, f: Fields<A>, make: A -> Row, split: Row -> A): Table<Row> {
    Table(name, name, Shaped(f, make, split))
  }

  // Table1 to Table10: the columns in order, where the value of each comes from, and how to make a row from them.
  // They ask for a proof that `make` gives back the row that the values were taken from, which Dafny finds by itself:
  // two columns of the same type cannot be mixed up unnoticed.

  function Table1<A, Row(!new)>(
    name: string, a: Filled<Row, A>,
    make: (A) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row)) == row
  {
    MakeTable(name, One(a.column), make, a.from)
  }

  function Table2<A, B, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>,
    make: (A, B) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), One(b.column)), S.Make2(make), S.Split2(a.from, b.from))
  }

  function Table3<A, B, C, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>,
    make: (A, B, C) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), One(c.column))), S.Make3(make), S.Split3(a.from, b.from, c.from))
  }

  function Table4<A, B, C, D, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>,
    make: (A, B, C, D) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), One(d.column)))), S.Make4(make), S.Split4(a.from, b.from, c.from, d.from))
  }

  function Table5<A, B, C, D, E, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>,
    make: (A, B, C, D, E) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), One(e.column))))), S.Make5(make), S.Split5(a.from, b.from, c.from, d.from, e.from))
  }

  function Table6<A, B, C, D, E, F, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>,
    make: (A, B, C, D, E, F) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), One(f.column)))))), S.Make6(make), S.Split6(a.from, b.from, c.from, d.from, e.from, f.from))
  }

  function Table7<A, B, C, D, E, F, G, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>,
    make: (A, B, C, D, E, F, G) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column))))))), S.Make7(make), S.Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from))
  }

  function Table8<A, B, C, D, E, F, G, H, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>,
    make: (A, B, C, D, E, F, G, H) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column)))))))), S.Make8(make), S.Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from))
  }

  function Table9<A, B, C, D, E, F, G, H, I, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>, i: Filled<Row, I>,
    make: (A, B, C, D, E, F, G, H, I) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column))))))))), S.Make9(make), S.Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from))
  }

  function Table10<A, B, C, D, E, F, G, H, I, J, Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>, i: Filled<Row, I>, j: Filled<Row, J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> Row): Table<Row>
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row), j.from(row)) == row
  {
    MakeTable(name, Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column)))))))))), S.Make10(make), S.Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from))
  }

  // ---------------------------------------------------------------- measures

  // A value that the database computes from many rows. Rows without a value in the column do not count,
  // except in CountAll.
  datatype Total =
    | CountAll
    | CountFilled(ref: Ref)
    | CountDifferent(ref: Ref)
    | Sum(ref: Ref)          // 0 when there is nothing
    | Smallest(ref: Ref)     // NULL when there is nothing
    | Largest(ref: Ref)      // NULL when there is nothing
  {
    predicate IsNumber() { !Smallest? && !Largest? }

    function ToSql(): Statement {
      match this
      case CountAll => [Code("COUNT(*)")]
      case CountFilled(ref) => [Code("COUNT(")] + ref.Full() + [Code(")")]
      case CountDifferent(ref) => [Code("COUNT(DISTINCT ")] + ref.Full() + [Code(")")]
      case Sum(ref) => [Code("COALESCE(SUM(")] + ref.Full() + [Code("), 0)")]
      case Smallest(ref) => [Code("MIN(")] + ref.Full() + [Code(")")]
      case Largest(ref) => [Code("MAX(")] + ref.Full() + [Code(")")]
    }
  }

  // What to compute from many rows: with Plus.Db.Measured from all of a query, with GroupBy from each group.
  datatype Measure<!T> = Measure(totals: seq<Total>, read: seq<Value> -> Result<T, ReadError>)
  {
    // Counts and sums: one number.
    predicate IsNumber() { |totals| == 1 && totals[0].IsNumber() }

    // Conditions for Query.Having.
    function Equals(n: int): Condition requires IsNumber() { CompareTotal(totals[0], Equal, Int(n)) }
    function Below(n: int): Condition requires IsNumber() { CompareTotal(totals[0], Less, Int(n)) }
    function AtMost(n: int): Condition requires IsNumber() { CompareTotal(totals[0], LessOrEqual, Int(n)) }
    function Above(n: int): Condition requires IsNumber() { CompareTotal(totals[0], Greater, Int(n)) }
    function AtLeast(n: int): Condition requires IsNumber() { CompareTotal(totals[0], GreaterOrEqual, Int(n)) }

    // For Query.OrderBy: "the ten with the most" is OrderBy(measure.Descending()).Limit(10).
    // A mean is two numbers and has no order here.
    function Ascending(): Order
      requires |totals| == 1
    {
      OrderOfTotal(totals[0], false, if totals[0].IsNumber() then NoNulls else NullsFirst)
    }
    function Descending(): Order
      requires |totals| == 1
    {
      OrderOfTotal(totals[0], true, if totals[0].IsNumber() then NoNulls else NullsLast)
    }
  }

  // Databases also give whole numbers as decimal ones, when they may be larger than 64 bits.
  function ReadWhole(value: Value): Option<int> {
    match value
    case Int(n) => Some(n)
    case Number(mantissa, exponent) => Json.AsInt(Json.Number(mantissa, exponent)).ToOption()
    case _ => None
  }

  function ReadCount(value: Value): Option<nat> {
    match ReadWhole(value)
    case Some(n) => if n >= 0 then Some(n) else None
    case None => None
  }

  function CountMeasure(total: Total): Measure<nat> {
    Measure([total], (row: seq<Value>) => ReadColumn(row, "count", ReadCount))
  }

  function CountRows(): Measure<nat> { CountMeasure(CountAll) }

  // In how many rows the column has a value. Only different from CountRows for Nullable columns and a LeftJoin.
  function CountOf<T>(column: Column<T>): Measure<nat> { CountMeasure(CountFilled(column.ref)) }

  // How many different values there are, without NULL.
  function CountDistinct<T>(column: Column<T>): Measure<nat> { CountMeasure(CountDifferent(column.ref)) }

  // Exact; 0 when there is nothing. SQLite fails with OutOfRange when it is larger than 64 bits.
  function SumOf<T>(column: Column<T>): Measure<int>
    requires column.kind.kind.IntKind?
  {
    Measure([Sum(column.ref)], (row: seq<Value>) => ReadColumn(row, "sum", ReadWhole))
  }

  // None when there is no value. Texts are compared as the database does: see Tables.md.
  function SmallestOf<T>(column: Column<T>): Measure<Option<T>>
    requires column.kind.kind.IntKind? || column.kind.kind.TextKind?
  {
    Extreme(Smallest(column.ref), column)
  }

  function LargestOf<T>(column: Column<T>): Measure<Option<T>>
    requires column.kind.kind.IntKind? || column.kind.kind.TextKind?
  {
    Extreme(Largest(column.ref), column)
  }

  function Extreme<T>(total: Total, column: Column<T>): Measure<Option<T>> {
    Measure([total], (row: seq<Value>) => ReadColumn(row, column.ref.column, (v: Value) => ReadNullable(v, column.kind.read)))
  }

  // The mean, sum / count, as two whole numbers: nothing is lost, and every database gives the same.
  datatype Mean_ = Mean(sum: int, count: nat)
  {
    ghost predicate Valid() { count > 0 }

    // The mean times 10^digits as the nearest whole number; halves go away from zero. For text:
    // Format.Decimal(mean.Rounded(2), 2).
    function Rounded(digits: nat): (r: int)
      requires Valid()
      // At most half a unit away.
      ensures IsNearest(r, sum * Parse.Power(10, digits), count)
    {
      Nearest(sum * Parse.Power(10, digits), count)
    }
  }
  type Mean = m: Mean_ | m.Valid() witness Mean(0, 1)

  // r is n / d, but for half a unit.
  predicate IsNearest(r: int, n: int, d: nat) { -(d as int) <= 2 * (r * d - n) <= d }

  function Nearest(n: int, d: nat): (r: int)
    requires d > 0
    ensures IsNearest(r, n, d)
  {
    if n < 0 then
      var r := NearestNat(-n, d);
      Mul.LemmaMulUnaryNegation(r, d);
      0 - r
    else NearestNat(n, d)
  }

  function NearestNat(n: nat, d: nat): (r: nat)
    requires d > 0
    ensures IsNearest(r, n, d)
  {
    var q, rest := n / d, n % d;
    DivMod.LemmaFundamentalDivMod(n, d);
    Mul.LemmaMulIsCommutative(q, d);
    Mul.LemmaMulIsDistributiveAddOtherWay(d, q, 1);
    if 2 * rest >= d then q + 1 else q
  }

  function MakeMean(pair: (int, nat)): Option<Mean> {
    if pair.1 == 0 then None else Some(Mean(pair.0, pair.1))
  }

  // None when there is no value.
  function MeanOf<T>(column: Column<T>): Measure<Option<Mean>>
    requires column.kind.kind.IntKind?
  {
    MapMeasure(Together(SumOf(column), CountOf(column)), MakeMean)
  }

  // Two measures in one query: Together(CountRows(), Together(SumOf(Price), LargestOf(Price))).
  function Together<A, B>(a: Measure<A>, b: Measure<B>): Measure<(A, B)> {
    Measure(a.totals + b.totals, (row: seq<Value>) => ReadBoth(row, |a.totals|, a.read, b.read))
  }

  // Another value from the measure, computed after reading.
  function MapMeasure<A, T>(measure: Measure<A>, make: A -> T): Measure<T> {
    Measure(measure.totals, (row: seq<Value>) =>
      match measure.read(row)
      case Success(a) => Success(make(a))
      case Failure(error) => Failure(error))
  }

  function TotalStatements(totals: seq<Total>): seq<Statement> {
    seq(|totals|, i requires 0 <= i < |totals| => totals[i].ToSql())
  }

  // ---------------------------------------------------------------- queries

  // Rows to read, as values of type T. Built from From, Join and LeftJoin; every function returns a new
  // query, so a query can be kept and refined in different ways.
  datatype Query<!T> = Query(
    source: Statement,
    optional: seq<string>,    // tables that some rows have nothing of: those of LeftJoin
    columns: seq<Statement>,
    read: seq<Value> -> Result<T, ReadError>,
    condition: Condition,
    groups: seq<Ref>,
    having: Condition,        // for the groups
    order: seq<Order>,
    limit: Option<nat>,
    offset: nat,
    key: Option<seq<Info>>)   // columns that tell any two rows apart, when the tables have them
  {
    // Several conditions must all be true.
    function Where(more: Condition): Query<T> { this.(condition := condition.AndAlso(more)) }

    // `Where` when there is a value: q.WhereSome(search, text => Title().Contains(text)).
    function WhereSome<V>(value: Option<V>, make: V -> Condition): Query<T> {
      if value.Some? then Where(make(value.value)) else this
    }

    // Only the groups for which this is true: GroupBy(...).Having(CountRows().AtLeast(2)). Where is for the rows
    // that go into the groups.
    function Having(more: Condition): Query<T>
      requires groups != []
    {
      this.(having := having.AndAlso(more))
    }

    // Later orders decide between rows that are equal in the earlier ones.
    function OrderBy(next: Order): Query<T> { this.(order := order + [next]) }

    // At most `count` rows. Without an order, the database chooses which.
    function Limit(count: nat): Query<T> { this.(limit := Some(count)) }

    // Skips rows. The database reads them all the same, so this is slow for large numbers: to go through a long list part by
    // part, use Plus.Plans.Continued.
    function Offset(count: nat): Query<T> { this.(offset := count) }
  }

  function RefStatements(columns: seq<Info>): seq<Statement> {
    seq(|columns|, i requires 0 <= i < |columns| => columns[i].ref.Full())
  }

  // All rows of a table.
  function From<Row>(table: Table<Row>): Query<Row> {
    Query(table.Source(), [], RefStatements(table.fields.columns), table.fields.read, Always, [], Always, [], None, 0, KeyOfTable(table))
  }

  // The columns that tell the rows of the table apart; None when it has no key.
  function KeyOfTable<Row>(table: Table<Row>): Option<seq<Info>> {
    var key := KeyColumns(table.fields.columns);
    if key == [] then None else Some(key)
  }

  function KeyColumns(columns: seq<Info>): seq<Info> {
    if |columns| == 0 then [] else (if columns[0].rules.key then [columns[0]] else []) + KeyColumns(columns[1..])
  }

  function BothKeys(a: Option<seq<Info>>, b: Option<seq<Info>>): Option<seq<Info>> {
    if a.Some? && b.Some? then Some(a.value + b.value) else None
  }

  // Every row of the query with every row of the table for which `on` is true.
  function Join<A, B>(query: Query<A>, table: Table<B>, on: Condition): Query<(A, B)> {
    Query(query.source + [Code(" JOIN ")] + table.Source() + [Code(" ON ")] + on.ToSql(), query.optional,
          query.columns + RefStatements(table.fields.columns),
          (row: seq<Value>) => ReadBoth(row, |query.columns|, query.read, table.fields.read),
          query.condition, query.groups, query.having, query.order, query.limit, query.offset, BothKeys(query.key, KeyOfTable(table)))
  }

  function ReadIfAny<T>(row: seq<Value>, read: seq<Value> -> Result<T, ReadError>): Result<Option<T>, ReadError> {
    if forall i | 0 <= i < |row| :: row[i].Null? then Success(None)
    else
      match read(row)
      case Success(x) => Success(Some(x))
      case Failure(error) => Failure(error)
  }

  // Like Join, but a row of the query for which there is none in the table stays, with None.
  function LeftJoin<A, B>(query: Query<A>, table: Table<B>, on: Condition): Query<(A, Option<B>)> {
    Query(query.source + [Code(" LEFT JOIN ")] + table.Source() + [Code(" ON ")] + on.ToSql(),
          query.optional + [table.alias], query.columns + RefStatements(table.fields.columns),
          (row: seq<Value>) => ReadBoth(row, |query.columns|, query.read,
                                        (part: seq<Value>) => ReadIfAny(part, table.fields.read)),
          query.condition, query.groups, query.having, query.order, query.limit, query.offset, BothKeys(query.key, KeyOfTable(table)))
  }

  // Another value from each row, computed after reading.
  function Map<A, T>(query: Query<A>, make: A -> T): Query<T> {
    Query(query.source, query.optional, query.columns, (row: seq<Value>) =>
            match query.read(row)
            case Success(a) => Success(make(a))
            case Failure(error) => Failure(error),
          query.condition, query.groups, query.having, query.order, query.limit, query.offset, query.key)
  }

  // Only this column of each row.
  function Only<A, T>(query: Query<A>, column: Column<T>): Query<T> {
    Query(query.source, query.optional, [column.ref.Full()], (row: seq<Value>) => ReadColumn(row, column.ref.column, column.kind.read),
          query.condition, query.groups, query.having, query.order, query.limit, query.offset, query.key)
  }

  function OrdersOfGroups(orders: seq<Order>, groups: seq<Ref>): seq<Order> {
    if |orders| == 0 then []
    else (if orders[0].Order? && orders[0].ref in groups then [orders[0]] else []) + OrdersOfGroups(orders[1..], groups)
  }

  // For each value of the column, in how many rows it is.
  function CountBy<A, T>(query: Query<A>, column: Column<T>): Query<(T, nat)> {
    GroupBy(query, column, CountRows())
  }

  // For each value of the column, the measure of the rows that have it.
  //   GroupBy(From(Sales()), Product, SumOf(Price)).OrderBy(SumOf(Price).Descending()).Limit(10)
  // Of the orders that `query` had, those by a column of the groups stay; the others were about rows.
  function GroupBy<A, K, M>(query: Query<A>, column: Column<K>, measure: Measure<M>): Query<(K, M)> {
    Query(query.source, query.optional, [column.ref.Full()] + TotalStatements(measure.totals),
          (row: seq<Value>) => ReadBoth(row, 1, One(column).read, measure.read),
          query.condition, [column.ref], Always, OrdersOfGroups(query.order, [column.ref]), query.limit, query.offset, None)
  }

  // For each pair of values that two columns have in some row.
  function GroupByBoth<A, K, L, M>(query: Query<A>, first: Column<K>, second: Column<L>, measure: Measure<M>)
    : Query<((K, L), M)>
  {
    Query(query.source, query.optional, [first.ref.Full(), second.ref.Full()] + TotalStatements(measure.totals),
          (row: seq<Value>) => ReadBoth(row, 2, Both(One(first), One(second)).read, measure.read),
          query.condition, [first.ref, second.ref], Always, OrdersOfGroups(query.order, [first.ref, second.ref]), query.limit, query.offset, None)
  }

  function JoinedSql<T>(items: seq<T>, toSql: T -> Statement, separator: string): Statement {
    Joined(seq(|items|, i requires 0 <= i < |items| => toSql(items[i])), separator)
  }

  function Conditions(condition: Condition): Statement {
    if condition.Always? then [] else [Code(" WHERE ")] + condition.ToSql()
  }

  // The order, with a place for NULL when the column is of a table that may have no row.
  function OrderSql(order: Order, optional: seq<string>): Statement {
    if order.nulls.NoNulls? && order.Order? && order.ref.table in optional
    then (if order.descending then order.EmptyLast() else order.EmptyFirst()).ToSql() else order.ToSql()
  }

  function SelectStatement<T>(query: Query<T>): Statement {
    [Code("SELECT ")] + Joined(query.columns, ", ") + [Code(" FROM ")] + query.source + Conditions(query.condition)
    + (if query.groups == [] then []
       else [Code(" GROUP BY ")] + JoinedSql(query.groups, (ref: Ref) => ref.Full(), ", ")
            + if query.having.Always? then [] else [Code(" HAVING ")] + query.having.ToSql())
    + (if query.order == [] then [] else [Code(" ORDER BY ")] + JoinedSql(query.order, (o: Order) => OrderSql(o, query.optional), ", "))
    + (match query.limit
       case Some(limit) => [Code(" LIMIT "), Argument(Int(limit))]
       case None => if query.offset > 0 then [CodeFor(" LIMIT -1", "", " LIMIT 18446744073709551615")] else [])
    + (if query.offset > 0 then [Code(" OFFSET "), Argument(Int(query.offset))] else [])
  }

  // How many rows there are, whatever the limit and the offset: for "page 2 of 7".
  function CountStatement<T>(query: Query<T>): Statement {
    var everything := query.(order := [], limit := None, offset := 0, columns := [Raw("1")]);
    [Code("SELECT COUNT(*) FROM (")] + SelectStatement(everything) + [Code(") AS counted")]
  }

  // The measure of all rows of the query, whatever its limit and offset.
  function MeasureStatement<A, M>(query: Query<A>, measure: Measure<M>): Statement
    requires query.groups == []
  {
    SelectStatement(query.(columns := TotalStatements(measure.totals), order := [], limit := None, offset := 0))
  }

  // ---------------------------------------------------------------- changing rows

  function NameList(columns: seq<Info>): Statement {
    JoinedSql(columns, (c: Info) => [Name(c.ref.column)], ", ")
  }

  // The columns and values that `wanted` chooses.
  function Chosen(columns: seq<Info>, values: seq<Value>, wanted: Info -> bool): (r: (seq<Info>, seq<Value>))
    ensures |r.0| == |r.1|
  {
    if |columns| == 0 || |values| == 0 then ([], [])
    else
      var (restColumns, restValues) := Chosen(columns[1..], values[1..], wanted);
      if wanted(columns[0]) then ([columns[0]] + restColumns, [values[0]] + restValues) else (restColumns, restValues)
  }

  // Adds a row. Generated columns get their value from the database.
  function InsertOnly<Row>(table: Table<Row>, row: Row): Statement {
    var (columns, values) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => !c.rules.generated);
    [Code("INSERT INTO "), Name(table.name)]
    + if columns == [] then [CodeFor(" DEFAULT VALUES", " DEFAULT VALUES", " () VALUES ()")]
      else [Code(" (")] + NameList(columns) + [Code(") VALUES (")] + Joined(ArgumentsOf(values), ", ") + [Code(")")]
  }

  function Returning<Row>(table: Table<Row>): Statement {
    [Code(" RETURNING ")] + NameList(table.fields.columns)
  }

  // Adds several rows of one table.
  function InsertAllStatement<Row>(table: Table<Row>, rows: seq<Row>): Statement
    requires rows != []
  {
    var (columns, _) := Chosen(table.fields.columns, table.fields.write(rows[0]), (c: Info) => !c.rules.generated);
    if columns == [] then InsertOnly(table, rows[0])
    else
      [Code("INSERT INTO "), Name(table.name), Code(" (")] + NameList(columns) + [Code(") VALUES ")]
      + JoinedSql(rows, (row: Row) => RowOfValues(table, row), ", ")
  }

  function RowOfValues<Row>(table: Table<Row>, row: Row): Statement {
    var (_, values) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => !c.rules.generated);
    [Code("(")] + Joined(ArgumentsOf(values), ", ") + [Code(")")]
  }

  // Adds a row and returns it as it is in the table. Not for MySQL, which needs two statements: InsertOnly, and
  // InsertedRow on the same connection.
  function InsertStatement<Row>(table: Table<Row>, row: Row): Statement {
    InsertOnly(table, row) + Returning(table)
  }

  // The row that InsertOnly has just added on this connection. For MySQL, and tables with a key.
  function InsertedRow<Row>(table: Table<Row>, row: Row): Query<Row> {
    var (generated, _) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => c.rules.generated);
    From(table).Where(if generated == [] then KeyCondition(table, row)
                      else Condition.Where(generated[0].ref.Full() + [Code(" = LAST_INSERT_ID()")]))
  }

  predicate HasKey<Row>(table: Table<Row>) {
    exists c <- table.fields.columns :: c.rules.key
  }

  // Adds a row with the values it has, also in Generated columns. PostgreSQL then may give the same number to
  // another row later.
  function InsertExactly<Row>(table: Table<Row>, row: Row): Statement {
    var (columns, values) := Chosen(table.fields.columns, table.fields.write(row), _ => true);
    [Code("INSERT INTO "), Name(table.name), Code(" (")] + NameList(columns)
    + [CodeFor(") VALUES (", ") OVERRIDING SYSTEM VALUE VALUES (", ") VALUES (")]
    + Joined(ArgumentsOf(values), ", ") + [Code(")")]
  }

  function Assignments(columns: seq<Info>, values: seq<Value>): Statement
    requires |columns| == |values|
  {
    Joined(seq(|columns|, i requires 0 <= i < |columns| =>
             [Name(columns[i].ref.column), Code(" = "), Argument(values[i])]), ", ")
  }

  // The row with the key of `row`.
  function KeyCondition<Row>(table: Table<Row>, row: Row): Condition {
    var (columns, values) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => c.rules.key);
    if columns == [] then Not(Always) else AllEqual(columns, values)
  }

  function AllEqual(columns: seq<Info>, values: seq<Value>): Condition
    requires |columns| == |values|
  {
    if |columns| == 0 then Always
    else Compare(columns[0].ref, Equal, values[0]).AndAlso(AllEqual(columns[1..], values[1..]))
  }

  // Replaces the row that has the same key. A table without a key has no such row.
  function UpdateStatement<Row>(table: Table<Row>, row: Row): Statement {
    var (columns, values) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => !c.rules.key);
    var (keys, keyValues) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => c.rules.key);
    // A table with nothing but a key: something to set is needed all the same.
    var (toSet, newValues) := if columns == [] then (keys, keyValues) else (columns, values);
    [Code("UPDATE "), Name(table.name), Code(" SET ")] + Assignments(toSet, newValues)
    + Conditions(KeyCondition(table, row))
  }

  // Changes columns in every row for which `condition` is true. The columns are of the table itself, not of
  // the same table under another name; so in DeleteStatement.
  function ChangeStatement<Row>(table: Table<Row>, changes: seq<Assignment>, condition: Condition): Statement {
    [Code("UPDATE "), Name(table.name), Code(" SET ")]
    + JoinedSql(changes, (c: Assignment) => [Name(c.ref.column), Code(" = ")] + c.value, ", ") + Conditions(condition)
  }

  // Adds a row, or replaces the one with the same key. Not for MySQL: what it has for this also replaces rows
  // that are equal in another Unique column. See Plus.Db.Save.
  function SaveStatement<Row>(table: Table<Row>, row: Row): Statement {
    var (others, _) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => !c.rules.key);
    var (keys, _) := Chosen(table.fields.columns, table.fields.write(row), (c: Info) => c.rules.key);
    InsertExactly(table, row) + [Code(" ON CONFLICT (")] + NameList(keys)
    + if others == [] then [Code(") DO NOTHING")]
      else [Code(") DO UPDATE SET ")] + JoinedSql(others, (c: Info) =>
             [Name(c.ref.column), Code(" = excluded."), Name(c.ref.column)], ", ")
  }

  function DeleteStatement<Row>(table: Table<Row>, condition: Condition): Statement {
    [Code("DELETE FROM "), Name(table.name)] + Conditions(condition)
  }

  // ---------------------------------------------------------------- making tables

  // A value inside the SQL of a table definition, where placeholders are not allowed.
  function LiteralCode(value: Value): Statement {
    match value
    case Null => [Code("NULL")]
    case Int(n) => [Code(Format.Int(n))]
    case Number(mantissa, exponent) => [Code(Format.Int(mantissa) + "e" + Format.Int(exponent))]
    case Bool(b) => [if b then CodeFor("1", "TRUE", "TRUE") else CodeFor("0", "FALSE", "FALSE")]
    case Text(s) => [CodeFor(TextLiteral(s), TextLiteral(s), MySqlDefault(s))]
    case Blob(bytes) =>
      var hex := Hex.OfBytes(bytes);
      [CodeFor("X'" + hex + "'", "'\\x" + hex + "'", "X'" + hex + "'")]
  }

  // MySQL writes the default of a column down in its own way, with a \ before some characters, and then reads that
  // in the way of the connection, where \ is a character like any other. So those characters are not shown to it.
  function MySqlDefault(text: string): string {
    if forall c <- text :: ' ' <= c <= '~' && c != '\'' && c != '\\' then TextLiteral(text)
    else "CONVERT(X'" + Hex.OfBytes(Utf8.Encode(text)) + "' USING utf8mb4)"
  }

  function DeletionCode(deletion: Deletion): string {
    match deletion
    case Refuse => ""
    case Cascade => " ON DELETE CASCADE"
    case SetNull => " ON DELETE SET NULL"
  }

  // "notes" ("id") ON DELETE CASCADE
  function TargetCode(ref: Ref, deletion: Deletion): string {
    Quoted(ref.table) + " (" + Quoted(ref.column) + ")" + DeletionCode(deletion)
  }

  // MySQL cuts spaces off the end of a text that is too long, and says nothing. With room for one character more than are allowed, a text that
  // was cut is still too long. A column with a reference needs none of this: a value that is too long refers to nothing.
  predicate ShortText(c: Info) { c.kind.TextKind? && c.rules.Indexed() && c.rules.references.None? }

  function ColumnCode(c: Info, onlyKey: bool): Statement {
    var generated := c.rules.generated && onlyKey && c.kind.IntKind?;
    [Name(c.ref.column), Code(" ")] + KindCode(c.kind, c.rules.Indexed())
    + (if generated then [CodeFor(" PRIMARY KEY AUTOINCREMENT", " GENERATED ALWAYS AS IDENTITY PRIMARY KEY",
                                  " NOT NULL AUTO_INCREMENT PRIMARY KEY")]
       else (if c.nullable then [] else [Code(" NOT NULL")]) + if c.rules.key && onlyKey then [Code(" PRIMARY KEY")] else [])
    + (if c.rules.unique then [Code(" UNIQUE")] else [])
    // MySQL: long texts can only have a default that is an expression.
    + (match c.rules.initial
       case None => []
       case Some(value) => [CodeFor(" DEFAULT ", " DEFAULT ", " DEFAULT (")] + LiteralCode(value) + [CodeFor("", "", ")")])
    + (if c.kind.BoolKind? then
         var check := " CHECK (" + Quoted(c.ref.column) + " IN (0, 1))";
         [CodeFor(check, "", check)]
       else [])
    + (if ShortText(c) then [CodeFor("", "", " CHECK (CHAR_LENGTH(" + Quoted(c.ref.column) + ") <= 255)")] else [])
    // MySQL ignores a reference here, without a word: ForeignKeyCode is for that.
    + (match c.rules.references
       case None => []
       case Some(ref) =>
         var target := " REFERENCES " + TargetCode(ref, c.rules.onDelete);
         [CodeFor(target, target, "")])
  }

  // For MySQL, after the columns: , FOREIGN KEY ("author") REFERENCES "authors" ("id"). `start` comes before each.
  function ForeignKeyCode(columns: seq<Info>, start: string): string {
    if |columns| == 0 then ""
    else
      (match columns[0].rules.references
       case None => ""
       case Some(ref) =>
         start + "FOREIGN KEY (" + Quoted(columns[0].ref.column) + ") REFERENCES " + TargetCode(ref, columns[0].rules.onDelete))
      + ForeignKeyCode(columns[1..], start)
  }

  // CREATE TABLE. For a migration: write down what it was then (see Plus.Db.Migrate).
  function CreateStatement<Row>(table: Table<Row>): Statement {
    var columns := table.fields.columns;
    var (keys, _) := Chosen(columns, seq(|columns|, _ => Null), (c: Info) => c.rules.key);
    var one := |keys| == 1;
    [Code("CREATE TABLE "), Name(table.name), Code(" (")]
    + JoinedSql(columns, (c: Info) => ColumnCode(c, one), ", ")
    + (if |keys| > 1 then [Code(", PRIMARY KEY (")] + NameList(keys) + [Code(")")] else [])
    + [CodeFor("", "", ForeignKeyCode(columns, ", "))]
    // STRICT: SQLite checks the types of values, as other databases do. For MySQL: texts are equal when they have
    // the same characters, as in other databases.
    + [CodeFor(") STRICT", ")", ") ENGINE = InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin")]
  }

  // CREATE INDEX, on columns of one table: IndexStatement("by_author", "notes", [Author.About(), Title.About()]).
  // In MySQL, an index on a column with long texts has their first 255 characters, or when it is unique their
  // SHA-256: that one is not used for searching.
  function IndexStatement(name: string, table: string, columns: seq<Info>, unique: bool := false): Statement {
    [Code(if unique then "CREATE UNIQUE INDEX " else "CREATE INDEX "), Name(name), Code(" ON "), Name(table), Code(" (")]
    + JoinedSql(columns, (c: Info) => IndexPart(c, unique), ", ") + [Code(")")]
  }

  function IndexPart(c: Info, unique: bool): Statement {
    var name := Quoted(c.ref.column);
    [CodeFor(name, name,
             if !(c.kind.TextKind? || c.kind.BlobKind?) || c.rules.Indexed() then name
             else if unique then "(SHA2(" + name + ", 256))" else name + "(255)")]
  }

  // DROP INDEX. MySQL has names of indexes for each table.
  function DropIndexStatement(name: string, table: string): Statement {
    [Code("DROP INDEX "), Name(name), CodeFor("", "", " ON " + Quoted(table))]
  }

  // ALTER TABLE ... ADD COLUMN. The rows that are there need a value: Nullable or Initially.
  // For a unique column, leave out Unique here and add IndexStatement(..., unique := true) after it.
  function AddColumnStatement<T>(column: Column<T>): Statement
    // What databases do not do, or not for a table that has rows.
    requires !column.rules.key && !column.rules.generated && !column.rules.unique
    requires column.kind.nullable || (column.rules.initial.Some? && !column.rules.initial.value.Null?)
    requires column.rules.references.Some? ==> column.rules.initial.None?
  {
    [Code("ALTER TABLE "), Name(column.ref.table), Code(" ADD COLUMN ")] + ColumnCode(column.About(), false)
    + [CodeFor("", "", ForeignKeyCode([column.About()], ", ADD "))]
  }

  // ---------------------------------------------------------------- lemmas

  lemma SimpleTypesAreCorrect()
    ensures CorrectType(Ints()) && CorrectType(Nats()) && CorrectType(Positives()) && CorrectType(Bools()) && CorrectType(Texts()) && CorrectType(Blobs())
  {}

  // Needs a type that never writes NULL itself.
  lemma NullableIsCorrect<T(!new)>(kind: Type<T>)
    requires CorrectType(kind) && forall x: T :: !kind.write(x).Null?
    ensures CorrectType(Nullable(kind))
  {}

  lemma ChoiceIsCorrect<T(!new)>(options: seq<(string, T)>)
    requires S.DistinctOptions(options)
    ensures CorrectType(Choice(options))
  {
    forall x: T | exists option <- options :: option.1 == x
      ensures S.Named(options, S.NameOf(options, x)) == Some(x)
    {
      S.NamedOfNameOf(options, x);
    }
  }

  // A measure reads `row`, a row with as many values as it has totals, as `x`.
  ghost predicate Reads<T(!new)>(measure: Measure<T>, row: seq<Value>, x: T) {
    |row| == |measure.totals| && measure.read(row) == Success(x)
  }

  // Together gives each measure its own values, whatever they are.
  lemma TogetherReadsBoth<A(!new), B(!new)>(a: Measure<A>, b: Measure<B>, row: seq<Value>, other: seq<Value>, x: A, y: B)
    requires Reads(a, row, x) && Reads(b, other, y)
    ensures Reads(Together(a, b), row + other, (x, y))
  {
    assert (row + other)[..|row|] == row && (row + other)[|row|..] == other;
  }

  // Numbers that databases give for counts and sums: exact, also as a decimal number.
  lemma WholeNumbersAreExact(n: int, zeros: nat)
    requires zeros <= 1000
    ensures ReadWhole(Int(n)) == Some(n)
    ensures ReadWhole(Number(n * Parse.Power(10, zeros), 0 - zeros)) == Some(n)
  {
    var p := Parse.Power(10, zeros);
    if zeros > 0 && n != 0 {
      DivMod.LemmaDivMultiplesVanish(n, p);
      DivMod.LemmaModMultiplesBasic(n, p);
      assert n * p == p * n;
    } else if zeros == 0 {
      assert p == 1;
    }
  }

  // The mean of rows with this sum and count, whichever way the database writes the numbers.
  lemma MeanIsExact<T(!new)>(column: Column<T>, sum: int, count: nat)
    requires column.kind.kind.IntKind?
    ensures Reads(MeanOf(column), [Int(sum), Int(count)], if count == 0 then None else Some(Mean(sum, count)))
    ensures Reads(MeanOf(column), [Number(sum, 0), Int(count)], if count == 0 then None else Some(Mean(sum, count)))
  {
    assert Reads(CountOf(column), [Int(count)], count);
    assert Reads(SumOf(column), [Int(sum)], sum) && Reads(SumOf(column), [Number(sum, 0)], sum);
    TogetherReadsBoth(SumOf(column), CountOf(column), [Int(sum)], [Int(count)], sum, count);
    TogetherReadsBoth(SumOf(column), CountOf(column), [Number(sum, 0)], [Int(count)], sum, count);
    assert [Int(sum)] + [Int(count)] == [Int(sum), Int(count)];
    assert [Number(sum, 0)] + [Int(count)] == [Number(sum, 0), Int(count)];
  }

  lemma AsIsCorrect<A(!new), T(!new)>(kind: Type<A>, make: A -> T, split: T -> A)
    requires CorrectType(kind)
    requires forall x: T :: make(split(x)) == x
    requires forall a: A :: split(make(a)) == a
    ensures CorrectType(As(kind, make, split))
  {}

  // Every value is within the limits of Plus.Json: 512 levels, numbers of 1000 digits. A larger one is written, and not read back.
  ghost predicate AlwaysFits<T(!new)>(schema: S.Schema<T>) {
    forall x: T | schema.holds(x) :: Json.Fits(schema.write(x))
  }

  lemma JsonOfIsCorrect<T(!new)>(schema: S.Schema<T>)
    requires S.Correct(schema) && AlwaysFits(schema)
    ensures CorrectType(JsonOf(schema))
  {
    var kind := JsonOf(schema);
    forall x: T | kind.holds(x) ensures kind.read(kind.write(x)) == Some(x) { S.OfTextToText(schema, x); }
    forall value: Value | kind.read(value).Some? ensures kind.holds(kind.read(value).value) {
      assert S.OfText(schema, value.s).Success?;
    }
  }

  lemma OneIsCorrect<T(!new)>(column: Column<T>)
    requires CorrectType(column.kind)
    ensures CorrectFields(One(column))
  {}

  lemma BothIsCorrect<A(!new), B(!new)>(a: Fields<A>, b: Fields<B>)
    requires CorrectFields(a) && CorrectFields(b)
    ensures CorrectFields(Both(a, b))
  {
    var f, middle := Both(a, b), |a.columns|;
    forall x: (A, B) ensures |f.write(x)| == |f.columns| && (f.holds(x) ==> f.read(f.write(x)) == Success(x)) {
      var row := f.write(x);
      assert |a.write(x.0)| == middle;
      assert row[..middle] == a.write(x.0) && row[middle..] == b.write(x.1);
    }
    forall row: seq<Value> | f.read(row).Success? ensures f.holds(f.read(row).value) {
      assert a.read(row[..middle]).Success? && b.read(row[middle..]).Success?;
    }
  }

  lemma ShapedIsCorrect<A(!new), T(!new)>(f: Fields<A>, make: A -> T, split: T -> A)
    requires CorrectFields(f)
    requires forall x: T :: make(split(x)) == x
    requires forall a: A :: split(make(a)) == a
    ensures CorrectFields(Shaped(f, make, split))
  {
    var shaped := Shaped(f, make, split);
    forall row: seq<Value> | shaped.read(row).Success? ensures shaped.holds(shaped.read(row).value) {
      assert f.read(row).Success?;
      assert split(make(f.read(row).value)) == f.read(row).value;
    }
  }

  // What Table1 to Table10 promise when the types of their columns are correct: a row that is written
  // is read back as the same value.
  lemma Table1IsCorrect<A(!new), Row(!new)>(
    name: string, a: Filled<Row, A>,
    make: (A) -> Row)
    requires CorrectType(a.column.kind)
    requires forall row: Row :: make(a.from(row)) == row
    requires forall a_: A :: var made := make(a_); a.from(made) == a_
    ensures CorrectFields(Table1(name, a, make).fields)
  {
    OneIsCorrect(a.column);
    ShapedIsCorrect(One(a.column), make, a.from);
  }

  lemma Table2IsCorrect<A(!new), B(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>,
    make: (A, B) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row)) == row
    requires forall a_: A, b_: B :: var made := make(a_, b_); a.from(made) == a_ && b.from(made) == b_
    ensures CorrectFields(Table2(name, a, b, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    BothIsCorrect(One(a.column), One(b.column));
    forall row: Row ensures S.Make2(make)(S.Split2(a.from, b.from)(row)) == row {
      assert make(a.from(row), b.from(row)) == row;
    }
    forall x: (A, B) ensures S.Split2(a.from, b.from)(S.Make2(make)(x)) == x {
      var made := make(x.0, x.1);
      assert a.from(made) == x.0 && b.from(made) == x.1;
    }
    ShapedIsCorrect(Both(One(a.column), One(b.column)), S.Make2(make), S.Split2(a.from, b.from));
  }

  lemma Table3IsCorrect<A(!new), B(!new), C(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>,
    make: (A, B, C) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row)) == row
    requires forall a_: A, b_: B, c_: C :: var made := make(a_, b_, c_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_
    ensures CorrectFields(Table3(name, a, b, c, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    BothIsCorrect(One(b.column), One(c.column));
    BothIsCorrect(One(a.column), Both(One(b.column), One(c.column)));
    forall row: Row ensures S.Make3(make)(S.Split3(a.from, b.from, c.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row)) == row;
    }
    forall x: (A, (B, C)) ensures S.Split3(a.from, b.from, c.from)(S.Make3(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), One(c.column))), S.Make3(make), S.Split3(a.from, b.from, c.from));
  }

  lemma Table4IsCorrect<A(!new), B(!new), C(!new), D(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>,
    make: (A, B, C, D) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D :: var made := make(a_, b_, c_, d_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_
    ensures CorrectFields(Table4(name, a, b, c, d, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    BothIsCorrect(One(c.column), One(d.column));
    BothIsCorrect(One(b.column), Both(One(c.column), One(d.column)));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), One(d.column))));
    forall row: Row ensures S.Make4(make)(S.Split4(a.from, b.from, c.from, d.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row)) == row;
    }
    forall x: (A, (B, (C, D))) ensures S.Split4(a.from, b.from, c.from, d.from)(S.Make4(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), One(d.column)))), S.Make4(make), S.Split4(a.from, b.from, c.from, d.from));
  }

  lemma Table5IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>,
    make: (A, B, C, D, E) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E :: var made := make(a_, b_, c_, d_, e_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_
    ensures CorrectFields(Table5(name, a, b, c, d, e, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    BothIsCorrect(One(d.column), One(e.column));
    BothIsCorrect(One(c.column), Both(One(d.column), One(e.column)));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), One(e.column))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), One(e.column)))));
    forall row: Row ensures S.Make5(make)(S.Split5(a.from, b.from, c.from, d.from, e.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, E)))) ensures S.Split5(a.from, b.from, c.from, d.from, e.from)(S.Make5(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), One(e.column))))), S.Make5(make), S.Split5(a.from, b.from, c.from, d.from, e.from));
  }

  lemma Table6IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>,
    make: (A, B, C, D, E, F) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind) && CorrectType(f.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F :: var made := make(a_, b_, c_, d_, e_, f_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_
    ensures CorrectFields(Table6(name, a, b, c, d, e, f, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    OneIsCorrect(f.column);
    BothIsCorrect(One(e.column), One(f.column));
    BothIsCorrect(One(d.column), Both(One(e.column), One(f.column)));
    BothIsCorrect(One(c.column), Both(One(d.column), Both(One(e.column), One(f.column))));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), One(f.column)))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), One(f.column))))));
    forall row: Row ensures S.Make6(make)(S.Split6(a.from, b.from, c.from, d.from, e.from, f.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, (E, F))))) ensures S.Split6(a.from, b.from, c.from, d.from, e.from, f.from)(S.Make6(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), One(f.column)))))), S.Make6(make), S.Split6(a.from, b.from, c.from, d.from, e.from, f.from));
  }

  lemma Table7IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>,
    make: (A, B, C, D, E, F, G) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind) && CorrectType(f.column.kind) && CorrectType(g.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G :: var made := make(a_, b_, c_, d_, e_, f_, g_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_
    ensures CorrectFields(Table7(name, a, b, c, d, e, f, g, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    OneIsCorrect(f.column);
    OneIsCorrect(g.column);
    BothIsCorrect(One(f.column), One(g.column));
    BothIsCorrect(One(e.column), Both(One(f.column), One(g.column)));
    BothIsCorrect(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column))));
    BothIsCorrect(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column)))));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column))))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column)))))));
    forall row: Row ensures S.Make7(make)(S.Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, (E, (F, G)))))) ensures S.Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from)(S.Make7(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), One(g.column))))))), S.Make7(make), S.Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from));
  }

  lemma Table8IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>,
    make: (A, B, C, D, E, F, G, H) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind) && CorrectType(f.column.kind) && CorrectType(g.column.kind) && CorrectType(h.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_
    ensures CorrectFields(Table8(name, a, b, c, d, e, f, g, h, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    OneIsCorrect(f.column);
    OneIsCorrect(g.column);
    OneIsCorrect(h.column);
    BothIsCorrect(One(g.column), One(h.column));
    BothIsCorrect(One(f.column), Both(One(g.column), One(h.column)));
    BothIsCorrect(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column))));
    BothIsCorrect(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column)))));
    BothIsCorrect(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column))))));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column)))))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column))))))));
    forall row: Row ensures S.Make8(make)(S.Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, H))))))) ensures S.Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from)(S.Make8(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), One(h.column)))))))), S.Make8(make), S.Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from));
  }

  lemma Table9IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>, i: Filled<Row, I>,
    make: (A, B, C, D, E, F, G, H, I) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind) && CorrectType(f.column.kind) && CorrectType(g.column.kind) && CorrectType(h.column.kind) && CorrectType(i.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_, i_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_ && i.from(made) == i_
    ensures CorrectFields(Table9(name, a, b, c, d, e, f, g, h, i, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    OneIsCorrect(f.column);
    OneIsCorrect(g.column);
    OneIsCorrect(h.column);
    OneIsCorrect(i.column);
    BothIsCorrect(One(h.column), One(i.column));
    BothIsCorrect(One(g.column), Both(One(h.column), One(i.column)));
    BothIsCorrect(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column))));
    BothIsCorrect(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column)))));
    BothIsCorrect(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column))))));
    BothIsCorrect(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column)))))));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column))))))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column)))))))));
    forall row: Row ensures S.Make9(make)(S.Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, I)))))))) ensures S.Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from)(S.Make9(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1.0 && i.from(made) == x.1.1.1.1.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), One(i.column))))))))), S.Make9(make), S.Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from));
  }

  lemma Table10IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), J(!new), Row(!new)>(
    name: string, a: Filled<Row, A>, b: Filled<Row, B>, c: Filled<Row, C>, d: Filled<Row, D>, e: Filled<Row, E>, f: Filled<Row, F>, g: Filled<Row, G>, h: Filled<Row, H>, i: Filled<Row, I>, j: Filled<Row, J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> Row)
    requires CorrectType(a.column.kind) && CorrectType(b.column.kind) && CorrectType(c.column.kind) && CorrectType(d.column.kind) && CorrectType(e.column.kind) && CorrectType(f.column.kind) && CorrectType(g.column.kind) && CorrectType(h.column.kind) && CorrectType(i.column.kind) && CorrectType(j.column.kind)
    requires forall row: Row :: make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row), j.from(row)) == row
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I, j_: J :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_, i_, j_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_ && i.from(made) == i_ && j.from(made) == j_
    ensures CorrectFields(Table10(name, a, b, c, d, e, f, g, h, i, j, make).fields)
  {
    OneIsCorrect(a.column);
    OneIsCorrect(b.column);
    OneIsCorrect(c.column);
    OneIsCorrect(d.column);
    OneIsCorrect(e.column);
    OneIsCorrect(f.column);
    OneIsCorrect(g.column);
    OneIsCorrect(h.column);
    OneIsCorrect(i.column);
    OneIsCorrect(j.column);
    BothIsCorrect(One(i.column), One(j.column));
    BothIsCorrect(One(h.column), Both(One(i.column), One(j.column)));
    BothIsCorrect(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column))));
    BothIsCorrect(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column)))));
    BothIsCorrect(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column))))));
    BothIsCorrect(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column)))))));
    BothIsCorrect(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column))))))));
    BothIsCorrect(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column)))))))));
    BothIsCorrect(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column))))))))));
    forall row: Row ensures S.Make10(make)(S.Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from)(row)) == row {
      assert make(a.from(row), b.from(row), c.from(row), d.from(row), e.from(row), f.from(row), g.from(row), h.from(row), i.from(row), j.from(row)) == row;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, (I, J))))))))) ensures S.Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from)(S.Make10(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1.0 && i.from(made) == x.1.1.1.1.1.1.1.1.0 && j.from(made) == x.1.1.1.1.1.1.1.1.1;
    }
    ShapedIsCorrect(Both(One(a.column), Both(One(b.column), Both(One(c.column), Both(One(d.column), Both(One(e.column), Both(One(f.column), Both(One(g.column), Both(One(h.column), Both(One(i.column), One(j.column)))))))))), S.Make10(make), S.Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from));
  }
}
