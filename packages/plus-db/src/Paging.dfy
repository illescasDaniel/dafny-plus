// Plus.Paging: a long list part by part, each from where the last one ended. The database finds that place in an index, so the
// thousandth part takes no longer than the first; with Offset it reads everything that comes before. Pure and verified:
// Plus.Plans.Continued is what programs use.
//
// A place in a list is what a row has in the columns that the list is ordered by, with the key at the end, so that no two rows
// have the same one. The conditions here find the rows after a place, and PagesAreTheList says what that comes to: all parts one
// after the other are the list, every row once.
module Plus.Paging {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Sql
  import opened Tables
  import Hex
  import Json
  import Utf8

  // ---------------------------------------------------------------- places

  // What a row has in each of the columns of the orders.
  type Place = seq<Value>

  // The orders of the query, and then the columns of its key in the direction of the last one, which an index can do
  // together. So one of any two rows comes first. None: the rows have no key, or are groups.
  function Decisive<T>(query: Query<T>): (r: Option<seq<Order>>)
    ensures r.Some? ==> Columns(r.value) && r.value != []
  {
    if query.key.None? || query.groups != [] || !Columns(query.order) then None
    else
      var descending := query.order != [] && query.order[|query.order| - 1].descending;
      var orders := query.order + KeyOrders(query.key.value, query.order, descending);
      if orders == [] then None else Some(orders)
  }

  function KeyOrders(key: seq<Info>, orders: seq<Order>, descending: bool): (r: seq<Order>)
    ensures Columns(r)
  {
    if |key| == 0 then []
    else
      var nulls := if !key[0].nullable then NoNulls else if descending then NullsLast else NullsFirst;
      (if exists o <- orders :: o.Order? && o.ref == key[0].ref then [] else [Order(key[0].ref, descending, nulls, key[0].kind)])
      + KeyOrders(key[1..], orders, descending)
  }

  // The query in this order, each row with its place.
  function Placing<T>(query: Query<T>, orders: seq<Order>): Query<(T, Place)>
    requires Columns(orders)
  {
    Query(query.source, query.optional, query.columns + seq(|orders|, i requires 0 <= i < |orders| => orders[i].ref.Full()),
          (row: seq<Value>) => ReadBoth(row, |query.columns|, query.read, (part: seq<Value>) => ReadPlace(part, orders, query.optional)),
          query.condition, query.groups, query.having, orders, query.limit, query.offset, query.key)
  }

  // The value as it can be compared with this column, if it can: PostgreSQL has no number that is a BOOLEAN, and the others
  // return a BOOLEAN as a number.
  function Fitting(order: Order, optional: seq<string>, value: Value): Option<Value>
    requires order.Order?
  {
    if value.Null? then (if Placed(order, optional).NoNulls? then None else Some(value))
    else
      match order.kind
      case BoolKind => if value.Bool? then Some(value) else if value == Int(0) then Some(Bool(false)) else if value == Int(1) then Some(Bool(true)) else None
      case IntKind => if value.Int? && -0x8000_0000_0000_0000 <= value.n < 0x8000_0000_0000_0000 then Some(value) else None
      case TextKind => if value.Text? then Some(value) else None
      case BlobKind => if value.Blob? then Some(value) else None
  }

  // Values that are a place in a list with these orders.
  predicate IsPlace(place: Place, orders: seq<Order>, optional: seq<string>) {
    Columns(orders) && |place| == |orders| && forall i | 0 <= i < |orders| :: Fitting(orders[i], optional, place[i]) == Some(place[i])
  }

  function ReadPlace(row: seq<Value>, orders: seq<Order>, optional: seq<string>): (r: Result<Place, ReadError>)
    requires Columns(orders)
    ensures r.Success? ==> IsPlace(r.value, orders, optional)
    ensures IsPlace(row, orders, optional) ==> r == Success(row)
  {
    if |row| != |orders| then Failure(WrongLength(|orders|, |row|))
    else if |row| == 0 then Success([])
    else
      match Fitting(orders[0], optional, row[0])
      case None => Failure(WrongValue(orders[0].ref.column, row[0]))
      case Some(first) =>
        assert IsPlace(row, orders, optional) ==> IsPlace(row[1..], orders[1..], optional);
        var rest :- ReadPlace(row[1..], orders[1..], optional);
        assert IsPlace(row, orders, optional) ==> [first] + rest == row;
        Success([first] + rest)
  }

  // ---------------------------------------------------------------- places as text

  // For a parameter of a request. Longer texts are no places.
  const MaxLength: nat := 4096

  // Letters and digits only: nobody has to escape it, and nobody is tempted to read or make one. It is not secret, though:
  // whoever has it can find out what the last row has in the columns that the list is ordered by.
  function PlaceText(place: Place): string {
    Hex.OfBytes(Utf8.Encode(Json.Write(PlaceJson(place))))
  }

  function PlaceJson(place: Place): Json.Json {
    Json.Array(seq(|place|, i requires 0 <= i < |place| => ValueJson(place[i])))
  }

  function ValueJson(value: Value): Json.Json {
    match value
    case Null => Json.Null
    case Bool(b) => Json.Bool(b)
    case Int(n) => Json.OfInt(n)
    case Number(mantissa, exponent) => Json.Number(mantissa, exponent)
    case Text(s) => Json.String(s)
    case Blob(bytes) => Json.Array([Json.String(Hex.OfBytes(bytes))])
  }

  function JsonValue(json: Json.Json): Option<Value> {
    match json
    case Null => Some(Null)
    case Bool(b) => Some(Bool(b))
    case Number(_, _) =>
      var n :- Json.AsInt(json).ToOption();
      Some(Int(n))
    case String(s) => Some(Text(s))
    case Array(items) =>
      if |items| != 1 || !items[0].String? then None
      else
        var bytes :- Hex.ToBytes(items[0].text).ToOption();
        Some(Blob(bytes))
    case Object(_) => None
  }

  function JsonValues(items: seq<Json.Json>): Option<seq<Value>> {
    if |items| == 0 then Some([])
    else
      var first :- JsonValue(items[0]);
      var rest :- JsonValues(items[1..]);
      Some([first] + rest)
  }

  // What anybody may have sent. None when it is no place in a list with these orders; if it is one, the worst that it can do is to
  // show the list from another row on.
  function ReadPlaceText(text: string, orders: seq<Order>, optional: seq<string>): (r: Option<Place>)
    requires Columns(orders)
    ensures r.Some? ==> IsPlace(r.value, orders, optional)
  {
    if |text| > MaxLength then None
    else
      var bytes :- Hex.ToBytes(text).ToOption();
      var written :- Utf8.Decode(bytes).ToOption();
      var json :- Json.Parse(written).ToOption();
      if !json.Array? then None
      else
        var values :- JsonValues(json.items);
        ReadPlace(values, orders, optional).ToOption()
  }

  // ---------------------------------------------------------------- the conditions

  const Never := Not(Always)

  // Where rows without a value go in this order, in a query with these optional tables: what OrderSql writes.
  function Placed(order: Order, optional: seq<string>): Nulls {
    if order.nulls.NoNulls? && order.Order? && order.ref.table in optional
    then (if order.descending then NullsLast else NullsFirst) else order.nulls
  }

  function IsEmpty(ref: Ref): Condition { Compare(ref, Equal, Null) }

  // Rows that have a value in this column, and a later one than `value`, which is one.
  function Further(order: Order, value: Value): Condition
    requires order.Order?
  {
    Compare(order.ref, if order.descending then Less else Greater, value)
  }

  // Rows that come later than `value` by this column alone.
  function Later(order: Order, nulls: Nulls, value: Value): Condition
    requires order.Order?
  {
    if value.Null? then (if nulls.NullsLast? then Never else Not(IsEmpty(order.ref)))
    else if nulls.NullsLast? then Or(Further(order, value), IsEmpty(order.ref))
    else Further(order, value)
  }

  predicate Columns(orders: seq<Order>) { forall o <- orders :: o.Order? }

  // Rows that come after the place with these values in the columns of the orders.
  function After(orders: seq<Order>, optional: seq<string>, place: Place): Condition
    requires Columns(orders) && |orders| == |place|
    decreases |orders|
  {
    if |orders| == 0 then Never
    else
      var later := Later(orders[0], Placed(orders[0], optional), place[0]);
      if |orders| == 1 then later
      else Or(later, And(Compare(orders[0].ref, Equal, place[0]), After(orders[1..], optional, place[1..])))
  }

  // The same rows in two parts, each of which a database finds in an index without reading what comes before:
  // those that are, like the place, with or without a value in the first column; and those of the other kind, when they come later.
  function Here(orders: seq<Order>, optional: seq<string>, place: Place): Condition
    requires Columns(orders) && |orders| == |place|
  {
    if |orders| == 0 then Never
    else
      var first, value := orders[0], place[0];
      var rest := if |orders| == 1 then Never else After(orders[1..], optional, place[1..]);
      if value.Null? then And(IsEmpty(first.ref), rest)
      else if |orders| == 1 then Further(first, value)
      else
        // The first line is what an index is searched with; the second one says the same again, and more.
        And(Compare(first.ref, if first.descending then LessOrEqual else GreaterOrEqual, value),
            Or(Further(first, value), And(Compare(first.ref, Equal, value), rest)))
  }

  function Beyond(orders: seq<Order>, optional: seq<string>, place: Place): Option<Condition>
    requires Columns(orders) && |orders| == |place|
  {
    if |orders| == 0 then None
    else
      var nulls := Placed(orders[0], optional);
      if place[0].Null? && !nulls.NullsLast? then Some(Not(IsEmpty(orders[0].ref)))
      else if !place[0].Null? && nulls.NullsLast? then Some(IsEmpty(orders[0].ref))
      else None
  }

  // ---------------------------------------------------------------- what they mean

  // A row: the value of each column. `less` is how the database compares two values that are not NULL.
  type Row = map<Ref, Value>
  type Less = (Value, Value) -> bool

  // Conditions made of comparisons with values: all that paging makes.
  predicate Plain(c: Condition) {
    match c
    case Always => true
    case Compare(_, _, _) => true
    case And(l, r) => Plain(l) && Plain(r)
    case Or(l, r) => Plain(l) && Plain(r)
    case Not(c) => Plain(c)
    case _ => false
  }

  predicate Mentions(c: Condition, row: Row)
    requires Plain(c)
  {
    match c
    case Always => true
    case Compare(ref, _, _) => ref in row
    case And(l, r) => Mentions(l, row) && Mentions(r, row)
    case Or(l, r) => Mentions(l, row) && Mentions(r, row)
    case Not(c) => Mentions(c, row)
  }

  // Is the condition true for the row? As Tables.md says it, and as Condition.ToSql writes it: no third truth value.
  predicate Holds(c: Condition, row: Row, less: Less)
    requires Plain(c) && Mentions(c, row)
  {
    match c
    case Always => true
    case Compare(ref, operator, value) =>
      var x := row[ref];
      if value.Null? then x.Null? && (operator.Equal? || operator.LessOrEqual? || operator.GreaterOrEqual?)
      else !x.Null? && (match operator
                        case Equal => x == value
                        case Less => less(x, value)
                        case LessOrEqual => less(x, value) || x == value
                        case Greater => less(value, x)
                        case GreaterOrEqual => less(value, x) || x == value)
    case And(l, r) => Holds(l, row, less) && Holds(r, row, less)
    case Or(l, r) => Holds(l, row, less) || Holds(r, row, less)
    case Not(c) => !Holds(c, row, less)
  }

  // Does a row with value `a` in this column come before one with `b`, by this column alone? What ORDER BY does.
  predicate ValueBefore(order: Order, nulls: Nulls, a: Value, b: Value, less: Less) {
    if a.Null? then !b.Null? && !nulls.NullsLast?
    else if b.Null? then nulls.NullsLast?
    else if order.descending then less(b, a) else less(a, b)
  }

  // Does the place `a` come before `b`? Later orders decide between rows that are equal in the earlier ones.
  predicate Before(orders: seq<Order>, optional: seq<string>, a: seq<Value>, b: seq<Value>, less: Less)
    requires |orders| == |a| == |b|
    decreases |orders|
  {
    |orders| > 0
    && (ValueBefore(orders[0], Placed(orders[0], optional), a[0], b[0], less)
        || (a[0] == b[0] && Before(orders[1..], optional, a[1..], b[1..], less)))
  }

  // The values of a row in the columns of the orders: its place.
  function PlaceOf(orders: seq<Order>, row: Row): seq<Value>
    requires Columns(orders) && forall o <- orders :: o.ref in row
  {
    seq(|orders|, i requires 0 <= i < |orders| => row[orders[i].ref])
  }

  lemma AfterIsPlain(orders: seq<Order>, optional: seq<string>, place: Place, row: Row)
    requires Columns(orders) && |orders| == |place| && forall o <- orders :: o.ref in row
    ensures Plain(After(orders, optional, place)) && Mentions(After(orders, optional, place), row)
    decreases |orders|
  {
    if |orders| > 1 { AfterIsPlain(orders[1..], optional, place[1..], row); }
  }

  // By one column: the condition is true for exactly the values that the order puts after `value`.
  lemma {:fuel Plain, 4} {:fuel Mentions, 4} {:fuel Holds, 4} LaterIsBefore(order: Order, nulls: Nulls, value: Value, row: Row, less: Less)
    requires order.Order? && order.ref in row
    ensures Plain(Later(order, nulls, value)) && Mentions(Later(order, nulls, value), row)
    ensures Holds(Later(order, nulls, value), row, less) <==> ValueBefore(order, nulls, value, row[order.ref], less)
  {}

  // The condition is true for exactly the rows that the order puts after the place.
  lemma AfterIsLater(orders: seq<Order>, optional: seq<string>, place: Place, row: Row, less: Less)
    requires Columns(orders) && |orders| == |place| && forall o <- orders :: o.ref in row
    ensures Plain(After(orders, optional, place)) && Mentions(After(orders, optional, place), row)
    ensures Holds(After(orders, optional, place), row, less) <==> Before(orders, optional, place, PlaceOf(orders, row), less)
    decreases |orders|
  {
    AfterIsPlain(orders, optional, place, row);
    if |orders| > 0 {
      var nulls, own := Placed(orders[0], optional), PlaceOf(orders, row);
      LaterIsBefore(orders[0], nulls, place[0], row, less);
      assert own[0] == row[orders[0].ref];
      var same := Compare(orders[0].ref, Equal, place[0]);
      assert Holds(same, row, less) <==> place[0] == own[0];
      if |orders| > 1 {
        AfterIsLater(orders[1..], optional, place[1..], row, less);
        assert own[1..] == PlaceOf(orders[1..], row);
        assert After(orders, optional, place)
            == Or(Later(orders[0], nulls, place[0]), And(same, After(orders[1..], optional, place[1..])));
      } else {
        assert !Before(orders[1..], optional, place[1..], own[1..], less);
      }
    }
  }

  lemma {:fuel Plain, 6} {:fuel Mentions, 6} HereIsPlain(orders: seq<Order>, optional: seq<string>, place: Place, row: Row)
    requires Columns(orders) && |orders| == |place| && forall o <- orders :: o.ref in row
    ensures Plain(Here(orders, optional, place)) && Mentions(Here(orders, optional, place), row)
    ensures Beyond(orders, optional, place).Some? ==>
      Plain(Beyond(orders, optional, place).value) && Mentions(Beyond(orders, optional, place).value, row)
  {
    if |orders| > 1 { AfterIsPlain(orders[1..], optional, place[1..], row); }
  }

  // The two parts are all of it, and nothing else, and no row is in both.
  lemma {:fuel Plain, 6} {:fuel Mentions, 6} {:fuel Holds, 6} PartsAreAll(orders: seq<Order>, optional: seq<string>, place: Place, row: Row, less: Less)
    requires Columns(orders) && |orders| == |place| && forall o <- orders :: o.ref in row
    requires forall a: Value :: !less(a, a)
    ensures Plain(Here(orders, optional, place)) && Mentions(Here(orders, optional, place), row)
    ensures Plain(After(orders, optional, place)) && Mentions(After(orders, optional, place), row)
    ensures var beyond := Beyond(orders, optional, place);
      && (beyond.Some? ==> Plain(beyond.value) && Mentions(beyond.value, row))
      && (Holds(After(orders, optional, place), row, less)
          <==> Holds(Here(orders, optional, place), row, less) || (beyond.Some? && Holds(beyond.value, row, less)))
      && !(Holds(Here(orders, optional, place), row, less) && beyond.Some? && Holds(beyond.value, row, less))
  {
    AfterIsPlain(orders, optional, place, row);
    HereIsPlain(orders, optional, place, row);
    if |orders| > 1 { AfterIsPlain(orders[1..], optional, place[1..], row); }
  }

  // Every row of the first part comes before every row of the second.
  lemma HereIsFirst(orders: seq<Order>, optional: seq<string>, place: Place, a: Row, b: Row, less: Less)
    requires Columns(orders) && |orders| == |place| && (forall o <- orders :: o.ref in a) && forall o <- orders :: o.ref in b
    requires Beyond(orders, optional, place).Some?
    requires Plain(Here(orders, optional, place)) && Mentions(Here(orders, optional, place), a)
    requires Plain(Beyond(orders, optional, place).value) && Mentions(Beyond(orders, optional, place).value, b)
    requires Holds(Here(orders, optional, place), a, less) && Holds(Beyond(orders, optional, place).value, b, less)
    ensures Before(orders, optional, PlaceOf(orders, a), PlaceOf(orders, b), less)
  {}

  // ---------------------------------------------------------------- pages one after the other

  // How the database compares values: nothing is less than itself, and of two values at most one is less than the other.
  ghost predicate Strict(less: Less) { (forall a: Value :: !less(a, a)) && forall a: Value, b: Value :: less(a, b) ==> !less(b, a) }

  lemma BeforeIsOneWay(orders: seq<Order>, optional: seq<string>, a: seq<Value>, b: seq<Value>, less: Less)
    requires |orders| == |a| == |b| && Strict(less)
    requires Before(orders, optional, a, b, less)
    ensures !Before(orders, optional, b, a, less) && a != b
    decreases |orders|
  {
    if !ValueBefore(orders[0], Placed(orders[0], optional), a[0], b[0], less) {
      BeforeIsOneWay(orders[1..], optional, a[1..], b[1..], less);
    }
  }

  // The places of a list of rows, as ORDER BY returns them when the orders tell every two rows apart, which a key among them sees to.
  ghost predicate InOrder(places: seq<seq<Value>>, orders: seq<Order>, optional: seq<string>, less: Less) {
    (forall p <- places :: |p| == |orders|)
    && forall i, j | 0 <= i < j < |places| :: Before(orders, optional, places[i], places[j], less)
  }

  // What WHERE leaves of a list: the rows that come after the place, in the order that they had.
  ghost function Rest<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, after: seq<Value>, less: Less): seq<(T, seq<Value>)>
    requires |after| == |orders| && forall r <- rows :: |r.1| == |orders|
  {
    if |rows| == 0 then []
    else (if Before(orders, optional, after, rows[0].1, less) then [rows[0]] else []) + Rest(rows[1..], orders, optional, after, less)
  }

  function Places<T>(rows: seq<(T, seq<Value>)>): seq<seq<Value>> { seq(|rows|, i requires 0 <= i < |rows| => rows[i].1) }

  // After the row at `i`, the rest of the list is what comes behind it: no row twice, and none left out.
  lemma RestIsTheRest<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, i: nat, less: Less)
    requires i < |rows| && Strict(less) && InOrder(Places(rows), orders, optional, less)
    ensures (forall r <- rows :: |r.1| == |orders|) && Rest(rows, orders, optional, rows[i].1, less) == rows[i + 1..]
  {
    forall r <- rows ensures |r.1| == |orders| { var k :| 0 <= k < |rows| && rows[k] == r; assert Places(rows)[k] == r.1; }
    assert Places(rows)[i] == rows[i].1;
    RestFrom(rows, orders, optional, i, 0, less);
  }

  lemma RestFrom<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, i: nat, k: nat, less: Less)
    requires i < |rows| && k <= |rows| && Strict(less) && InOrder(Places(rows), orders, optional, less)
    requires forall r <- rows :: |r.1| == |orders|
    ensures Rest(rows[k..], orders, optional, rows[i].1, less) == if k <= i then rows[i + 1..] else rows[k..]
    decreases |rows| - k
  {
    if k < |rows| {
      RestFrom(rows, orders, optional, i, k + 1, less);
      assert rows[k..][1..] == rows[k + 1..];
      assert Places(rows)[i] == rows[i].1 && Places(rows)[k] == rows[k].1;
      if k < i {
        BeforeIsOneWay(orders, optional, rows[k].1, rows[i].1, less);
      } else if k == i {
        if Before(orders, optional, rows[i].1, rows[i].1, less) { BeforeIsOneWay(orders, optional, rows[i].1, rows[i].1, less); }
      } else {
        assert rows[k..] == [rows[k]] + rows[k + 1..];
      }
    }
  }

  // The pages that a client gets who asks for the first one and then always for the one after the last row it has: `size` rows each, as
  // long as there are any. `rows` is what the query finds in all.
  ghost function Pages<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, size: nat, less: Less): seq<seq<(T, seq<Value>)>>
    requires size > 0 && forall r <- rows :: |r.1| == |orders|
    decreases |rows|
  {
    if |rows| <= size then [rows]
    else
      var rest := Rest(rows, orders, optional, rows[size - 1].1, less);
      RestIsShorter(rows, orders, optional, rows[size - 1].1, less);
      // In order, the rest is shorter: PagesAreTheList. Otherwise this is where a client would go round in circles.
      [rows[..size]] + if |rest| < |rows| then Pages(rest, orders, optional, size, less) else []
  }

  lemma RestIsShorter<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, after: seq<Value>, less: Less)
    requires |after| == |orders| && forall r <- rows :: |r.1| == |orders|
    ensures |Rest(rows, orders, optional, after, less)| <= |rows|
    ensures forall r <- Rest(rows, orders, optional, after, less) :: r in rows
  {
    if |rows| > 0 { RestIsShorter(rows[1..], orders, optional, after, less); }
  }

  function Flat<T>(pages: seq<seq<T>>): seq<T> { if |pages| == 0 then [] else pages[0] + Flat(pages[1..]) }

  // All pages, one after the other, are the list: every row once, in its order.
  lemma PagesAreTheList<T>(rows: seq<(T, seq<Value>)>, orders: seq<Order>, optional: seq<string>, size: nat, less: Less)
    requires size > 0 && Strict(less) && InOrder(Places(rows), orders, optional, less)
    ensures (forall r <- rows :: |r.1| == |orders|) && Flat(Pages(rows, orders, optional, size, less)) == rows
    decreases |rows|
  {
    forall r <- rows ensures |r.1| == |orders| { var k :| 0 <= k < |rows| && rows[k] == r; assert Places(rows)[k] == r.1; }
    if |rows| > size {
      RestIsTheRest(rows, orders, optional, size - 1, less);
      var rest := rows[size..];
      forall i, j | 0 <= i < j < |Places(rest)| ensures Before(orders, optional, Places(rest)[i], Places(rest)[j], less) {
        assert Places(rest)[i] == Places(rows)[size + i] && Places(rest)[j] == Places(rows)[size + j];
      }
      forall p <- Places(rest) ensures |p| == |orders| { var k :| 0 <= k < |rest| && Places(rest)[k] == p; assert rest[k] in rows; }
      PagesAreTheList(rest, orders, optional, size, less);
      assert rows == rows[..size] + rest;
    } else {
      assert Flat([rows]) == rows + Flat<(T, seq<Value>)>([]);
    }
  }

  // ---------------------------------------------------------------- what others may send

  // The text of a place is read back as that place.
  lemma ReadPlaceTextOfPlaceText(place: Place, orders: seq<Order>, optional: seq<string>)
    requires IsPlace(place, orders, optional) && |PlaceText(place)| <= MaxLength
    requires forall i | 0 <= i < |place| :: Json.Fits(ValueJson(place[i]), Json.MaxDepth - 1)   // 64 bits always do
    ensures ReadPlaceText(PlaceText(place), orders, optional) == Some(place)
  {
    var json := PlaceJson(place);
    var written := Json.Write(json);
    Hex.ToBytesOfBytes(Utf8.Encode(written));
    Utf8.DecodeEncode(written);
    assert Json.Fits(json) by {
      forall i | 0 <= i < |json.items| ensures Json.Fits(json.items[i], Json.MaxDepth - 1) {}
    }
    Json.ParseWrite(json);
    forall i | 0 <= i < |place| ensures !place[i].Number? { assert Fitting(orders[i], optional, place[i]) == Some(place[i]); }
    ValuesAreBack(place);
  }

  lemma ValuesAreBack(place: Place)
    requires forall value <- place :: !value.Number?
    ensures JsonValues(PlaceJson(place).items) == Some(place)
  {
    if |place| > 0 {
      ValuesAreBack(place[1..]);
      assert PlaceJson(place).items[1..] == PlaceJson(place[1..]).items;
      if place[0].Blob? { Hex.ToBytesOfBytes(place[0].bytes); }
      assert JsonValue(ValueJson(place[0])) == Some(place[0]);
      assert [place[0]] + place[1..] == place;
    }
  }

  // Whatever place a client sends, the rows it gets are rows of the query: a place only takes some away.
  lemma StaysWithin(condition: Condition, more: Condition, row: Row, less: Less)
    requires Plain(condition) && Mentions(condition, row) && Plain(more) && Mentions(more, row)
    ensures Plain(condition.AndAlso(more)) && Mentions(condition.AndAlso(more), row)
    ensures Holds(condition.AndAlso(more), row, less) ==> Holds(condition, row, less)
  {}
}
