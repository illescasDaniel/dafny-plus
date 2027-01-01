// Plus.Documents: what to find in a collection of documents, in which order, and what to change. Pure. Plus.Mongo does it.
//
//   const Title := At("title", S.Strings())
//   const Year := At("year", S.Ints())
//   const Books := Collection("books", BookSchema())
//
//   Books.Where(Year.Below(1900).AndAlso(Contains(Title, "emma"))).OrderBy(Year.Descending()).Limit(10)
//
// Proved: a condition means itself, whatever is in its values (SameTextSameCondition): a text of a user is a text, and never an operator such as "$gt". Of the values of S.Anything(), an object
// with the one name "$oid", "$date", "$binary", "$numberDouble" or "$numberDecimal" is what it says, and one that would be a pattern or larger than all others is refused.
module Plus.Documents {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Values = Json
  import opened S = Schema
  import Base64
  import Text

  // ---------------------------------------------------------------- values that JSON does not have
  //
  // MongoDB knows more kinds of values than JSON. They are objects with one name here, as in its own "extended JSON":
  //   {"$oid": "65a1..."}   {"$date": 1767258300000}   {"$binary": {"base64": "...", "subType": "00"}}
  // Numbers: whole ones are integers of 64 bits, those with decimals are exact (Decimal128, up to 34 digits).

  // The ids that MongoDB makes: 24 hexadecimal digits in the program.
  function Ids(): Schema<string> {
    var r: SchemaData<string> := Schema(StringShape(24, Some(24), ""), (id: string) => IsId(id), (id: string) => IdJson(id), ReadId);
    r
  }

  predicate IsId(id: string) { |id| == 24 && forall c <- id :: '0' <= c <= '9' || 'a' <= c <= 'f' }

  function IdJson(id: string): Json { Object([("$oid", String(id))]) }

  function ReadId(json: Json): Result<string, seq<Problem>> {
    if json.Object? && |json.fields| == 1 && json.fields[0].0 == "$oid" && json.fields[0].1.String? && IsId(json.fields[0].1.text) then Success(json.fields[0].1.text)
    else Fails(Rejected("must be an id of MongoDB"))
  }

  // Milliseconds since 1970 in the program, a date in the database: it can be shown, and documents can end by it (see CreateIndex).
  function Dates(): Schema<int> {
    var r: SchemaData<int> := Schema(StringShape(0, None, "date-time"), (t: int) => IsDate(t), (t: int) => DateJson(t), ReadDate);
    r
  }

  predicate IsDate(t: int) { -0x8000_0000_0000_0000 <= t < 0x8000_0000_0000_0000 }

  function DateJson(milliseconds: int): Json { Object([("$date", Number(milliseconds, 0))]) }

  function ReadDate(json: Json): Result<int, seq<Problem>> {
    if json.Object? && |json.fields| == 1 && json.fields[0].0 == "$date" && json.fields[0].1.Number? && json.fields[0].1.exponent == 0 && IsDate(json.fields[0].1.mantissa)
    then Success(json.fields[0].1.mantissa)
    else Fails(Rejected("must be a date"))
  }

  // Bytes.
  function Blobs(): Schema<seq<uint8>> {
    var r: SchemaData<seq<uint8>> := Schema(StringShape(0, None, "byte"), (bytes: seq<uint8>) => true, (bytes: seq<uint8>) => BlobJson(bytes), ReadBlob);
    r
  }

  function BlobJson(bytes: seq<uint8>): Json { Object([("$binary", Object([("base64", String(Base64.OfBytes(bytes))), ("subType", String("00"))]))]) }

  function ReadBlob(json: Json): Result<seq<uint8>, seq<Problem>> {
    if json.Object? && |json.fields| == 1 && json.fields[0].0 == "$binary" && json.fields[0].1.Object? then
      match Get(json.fields[0].1.fields, "base64")
      case Some(String(text)) => (match Base64.ToBytes(text) case Success(bytes) => Success(bytes) case Failure(_) => Fails(Rejected("must be bytes")))
      case _ => Fails(Rejected("must be bytes"))
    else Fails(Rejected("must be bytes"))
  }

  // ---------------------------------------------------------------- places in a document

  // `name` is that in the document, "address.city" for one inside of another. The schema is that of the values: Optional fields have OptionOf(...).
  datatype Place<!T> = At(name: string, schema: Schema<T>)
  {
    // One that is inside of this one.
    function Inside<U>(field: Place<U>): Place<U> { field.(name := name + "." + field.name) }

    // ---- conditions
    function Is(value: T): Condition { Test(name, Equal, schema.write(value)) }
    // Also documents without the field.
    function IsNot(value: T): Condition { Test(name, NotEqual, schema.write(value)) }
    // Those without the field, or with a value of another kind there, are not below and not above anything.
    function Below(value: T): Condition { Test(name, Less, schema.write(value)) }
    function AtMost(value: T): Condition { Test(name, LessOrEqual, schema.write(value)) }
    function Above(value: T): Condition { Test(name, Greater, schema.write(value)) }
    function AtLeast(value: T): Condition { Test(name, GreaterOrEqual, schema.write(value)) }
    function OneOf(values: seq<T>): Condition { Test(name, In, Array(seq(|values|, i requires 0 <= i < |values| => schema.write(values[i])))) }
    // It is null, or not there.
    function IsNull(): Condition { Test(name, Equal, Null) }
    function IsThere(): Condition { Test(name, Exists, Bool(true)) }

    // ---- order and changes
    function Ascending(): Order { Order(name, false) }
    function Descending(): Order { Order(name, true) }
    function To(value: T): Change { Change("$set", name, schema.write(value)) }
    // Only when a document is new: see Mongo.ChangeOrInsert.
    function Initially(value: T): Change { Change("$setOnInsert", name, schema.write(value)) }
    // For numbers; a field that is not there counts as 0. Changes at the same time all count. As in To, 5 is 0.05 with S.Decimals(2).
    function Increase(n: int): Change { Change("$inc", name, Number(n, 0 - PlacesOf(schema.shape) as int)) }
    // Takes the field away.
    function Remove(): Change { Change("$unset", name, String("")) }
  }

  function PlacesOf(shape: Shape): nat { match shape case DecimalShape(places) => places case OptionShape(inner) => PlacesOf(inner) case _ => 0 }

  // ---- fields that are texts

  // Somewhere in it, whether large or small letters.
  function Contains(field: Place<string>, text: string): Condition { Test(field.name, Matches, String("(?i)" + Escaped(text))) }
  // The same letters. An index on this field makes it fast.
  function StartsWith(field: Place<string>, text: string): Condition { Test(field.name, Matches, String("^" + Escaped(text))) }

  // ---- fields that are lists

  function Has<T>(field: Place<seq<T>>, item: Schema<T>, value: T): Condition { Test(field.name, ElementIs, Object([("$eq", item.write(value))])) }
  function Add<T>(field: Place<seq<T>>, item: Schema<T>, value: T): Change { Change("$push", field.name, Each(item.write(value))) }
  // Not when it is in the list already.
  function AddNew<T>(field: Place<seq<T>>, item: Schema<T>, value: T): Change { Change("$addToSet", field.name, Each(item.write(value))) }
  // One item, whatever it is: without this, an object from a user that has the name $each would be read as many items, or as a way to cut the list.
  function Each(item: Json): Json { Object([("$each", Array([item]))]) }
  // All that are equal to it.
  function TakeOut<T>(field: Place<seq<T>>, item: Schema<T>, value: T): Change { Change("$pull", field.name, Object([("$eq", item.write(value))])) }

  // ---------------------------------------------------------------- conditions

  datatype Operator = Equal | NotEqual | Less | LessOrEqual | Greater | GreaterOrEqual | In | Exists | Matches | ElementIs
  {
    function Name(): string {
      match this
      case Equal => "$eq" case NotEqual => "$ne" case Less => "$lt" case LessOrEqual => "$lte" case Greater => "$gt" case GreaterOrEqual => "$gte"
      case In => "$in" case Exists => "$exists" case Matches => "$regex" case ElementIs => "$elemMatch"
    }
  }

  datatype Condition =
    | Always
    | Test(name: string, operator: Operator, value: Json)
    | And(all: seq<Condition>)     // of none: true
    | Or(some: seq<Condition>)     // of none: false
    | Nor(none: seq<Condition>)    // of none: true
    // In the words of MongoDB. Whatever is in it is an operator when it looks like one: put no texts of users here but with `$eq`.
    | Raw(json: Json)
  {
    function AndAlso(other: Condition): Condition { if this.Always? then other else if other.Always? then this else And([this, other]) }
    function OrElse(other: Condition): Condition { Or([this, other]) }

    function ToJson(): Json
      decreases this
    {
      match this
      case Always => Object([])
      case Test(name, operator, value) => Object([(name, Object([(operator.Name(), value)]))])
      case And(all) => Several("$and", ToJsons(all), Bool(true))
      case Or(some) => Several("$or", ToJsons(some), Bool(false))
      case Nor(none) => Several("$nor", ToJsons(none), Number(1, 0))
      case Raw(json) => json
    }

    ghost predicate HasRaw()
      decreases this
    {
      match this
      case Raw(_) => true
      case And(cs) => exists c <- cs :: c.HasRaw()
      case Or(cs) => exists c <- cs :: c.HasRaw()
      case Nor(cs) => exists c <- cs :: c.HasRaw()
      case _ => false
    }
  }

  // MongoDB does not take an empty list. What it has for "true" is a value that counts as true, so each of the three has its own.
  function Several(operator: string, conditions: seq<Json>, none: Json): Json { Object([if conditions == [] then ("$expr", none) else (operator, Array(conditions))]) }

  function ToJsons(conditions: seq<Condition>): (r: seq<Json>)
    ensures |r| == |conditions|
    ensures forall i | 0 <= i < |conditions| :: r[i] == conditions[i].ToJson()
    decreases conditions
  { if conditions == [] then [] else [conditions[0].ToJson()] + ToJsons(conditions[1..]) }

  // Exactly the documents for which `condition` is not true.
  function Not(condition: Condition): Condition { Nor([condition]) }

  // What is sent says which condition it is. So no value, wherever it comes from, can make another condition out of this one.
  lemma {:induction false} SameTextSameCondition(a: Condition, b: Condition)
    requires !a.HasRaw() && !b.HasRaw() && a.ToJson() == b.ToJson()
    ensures a == b
    decreases a
  {
    match a {
      case Always => assert a.ToJson().fields == []; if !b.Always? { assert |b.ToJson().fields| == 1; }
      case Test(name, operator, value) =>
        assert a.ToJson().fields[0].1.Object?;
        assert b.Test?;
        assert b.ToJson().fields[0] == a.ToJson().fields[0];
        assert b.ToJson().fields[0].1.fields[0] == a.ToJson().fields[0].1.fields[0];
        NamesAreDifferent(operator, b.operator);
      case And(all) => First(a, b); SameLists(a, b, all, b.all);
      case Or(some) => First(a, b); SameLists(a, b, some, b.some);
      case Nor(none) => First(a, b); SameLists(a, b, none, b.none);
      case Raw(_) =>
    }
  }

  lemma First(a: Condition, b: Condition)
    requires a.And? || a.Or? || a.Nor?
    requires !b.Raw? && a.ToJson() == b.ToJson()
    ensures (a.And? && b.And?) || (a.Or? && b.Or?) || (a.Nor? && b.Nor?)
    ensures ToJsons(ListOf(a)) == ToJsons(ListOf(b))
  {
    var x, y := a.ToJson().fields, b.ToJson().fields;
    assert !x[0].1.Object?;
    if b.Always? { assert y == []; }
    if b.Test? { assert y[0].1.Object?; }
    assert x[0] == y[0];
    if ToJsons(ListOf(a)) != [] { assert x[0].1 == Array(ToJsons(ListOf(a))); }
    if ToJsons(ListOf(b)) != [] { assert y[0].1 == Array(ToJsons(ListOf(b))); }
  }

  ghost function ListOf(a: Condition): seq<Condition> { match a case And(all) => all case Or(some) => some case Nor(none) => none case _ => [] }

  lemma {:induction false} SameLists(a: Condition, b: Condition, xs: seq<Condition>, ys: seq<Condition>)
    requires ToJsons(xs) == ToJsons(ys)
    requires forall x <- xs :: x < a && !x.HasRaw()
    requires forall y <- ys :: !y.HasRaw()
    ensures xs == ys
    decreases a, 0
  {
    assert |xs| == |ys|;
    forall i | 0 <= i < |xs| ensures xs[i] == ys[i] {
      assert xs[i] in xs && ys[i] in ys;
      assert xs[i].ToJson() == ToJsons(xs)[i] == ToJsons(ys)[i] == ys[i].ToJson();
      SameTextSameCondition(xs[i], ys[i]);
    }
  }

  lemma NamesAreDifferent(a: Operator, b: Operator)
    requires a.Name() == b.Name()
    ensures a == b
  {}

  // ---- patterns

  // A pattern that finds this text and nothing else: before everything but letters and digits of ASCII, and characters beyond it, there is a \, over which MongoDB reads when it looks for the
  // beginning in an index. Control characters become \xHH, over which it does not.
  function Escaped(text: string): (r: string) {
    if text == "" then "" else EscapedChar(text[0]) + Escaped(text[1..])
  } by method {
    r := "";
    assert text[0..] == text;
    for i := 0 to |text|
      invariant r + Escaped(text[i..]) == Escaped(text)
    {
      assert text[i..][0] == text[i] && text[i..][1..] == text[i + 1..];
      r := r + EscapedChar(text[i]);
    }
  }

  function EscapedChar(c: char): string {
    if 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c as int >= 128 then [c] else if ' ' <= c <= '~' then ['\\', c] else "\\x" + ["0123456789ABCDEF"[c as int / 16], "0123456789ABCDEF"[c as int % 16]]
  }

  // ---------------------------------------------------------------- order and changes

  datatype Order = Order(name: string, descending: bool)

  function OrderJson(orders: seq<Order>): Json {
    Object(seq(|orders|, i requires 0 <= i < |orders| => (orders[i].name, Number(if orders[i].descending then -1 else 1, 0))))
  }

  datatype Change = Change(operator: string, name: string, value: Json)

  // {"$set": {"a": 1, "b": 2}, "$inc": {"c": 1}}: MongoDB wants each operator once, and each field once: the same one twice is an error.
  function ChangesJson(changes: seq<Change>): Json { Object(Grouped(changes, [])) }

  function {:tailrecursion} Grouped(changes: seq<Change>, done: seq<(string, Json)>): seq<(string, Json)>
    decreases |changes|
  { if changes == [] then done else Grouped(changes[1..], With(done, changes[0])) }

  function With(groups: seq<(string, Json)>, change: Change): seq<(string, Json)> {
    if groups == [] then [(change.operator, Object([(change.name, change.value)]))]
    else if groups[0].0 == change.operator && groups[0].1.Object? then [(groups[0].0, Object(groups[0].1.fields + [(change.name, change.value)]))] + groups[1..]
    else [groups[0]] + With(groups[1..], change)
  }

  // Every change is in it, under its operator.
  lemma EveryChangeIsMade(changes: seq<Change>)
    ensures forall change <- changes :: Makes(ChangesJson(changes).fields, change)
  { GroupedKeeps(changes, []); }

  ghost predicate Makes(groups: seq<(string, Json)>, change: Change) {
    exists group <- groups :: group.0 == change.operator && group.1.Object? && (change.name, change.value) in group.1.fields
  }

  lemma {:induction false} GroupedKeeps(changes: seq<Change>, done: seq<(string, Json)>)
    ensures forall change :: Makes(done, change) || change in changes ==> Makes(Grouped(changes, done), change)
    decreases |changes|
  {
    if changes != [] {
      WithKeeps(done, changes[0]);
      GroupedKeeps(changes[1..], With(done, changes[0]));
    }
  }

  lemma {:induction false} WithKeeps(groups: seq<(string, Json)>, added: Change)
    ensures Makes(With(groups, added), added)
    ensures forall change :: Makes(groups, change) ==> Makes(With(groups, added), change)
  {
    var after := With(groups, added);
    if groups == [] { assert after[0] in after; }
    else if groups[0].0 == added.operator && groups[0].1.Object? {
      assert after[0] in after;
      forall change | Makes(groups, change) ensures Makes(after, change) {
        var i :| 0 <= i < |groups| && groups[i].0 == change.operator && groups[i].1.Object? && (change.name, change.value) in groups[i].1.fields;
        if i > 0 { assert after[i] == groups[i]; } else { assert (change.name, change.value) in after[0].1.fields; }
      }
    } else {
      WithKeeps(groups[1..], added);
      assert after[1..] == With(groups[1..], added);
      forall change | Makes(after[1..], change) ensures Makes(after, change) { var g :| g in after[1..] && g.0 == change.operator && g.1.Object? && (change.name, change.value) in g.1.fields; assert g in after; }
      forall change | Makes(groups, change) ensures Makes(after, change) {
        var i :| 0 <= i < |groups| && groups[i].0 == change.operator && groups[i].1.Object? && (change.name, change.value) in groups[i].1.fields;
        if i > 0 { assert groups[1..][i - 1] == groups[i]; assert groups[i] in groups[1..]; assert Makes(groups[1..], change); } else { assert after[0] == groups[0]; }
      }
    }
  }

  // ---------------------------------------------------------------- collections

  // The schema is that of a whole document. Give it a field "_id", such as Required("_id", Ids(), ...), to know its id; else MongoDB's own is there but not seen.
  datatype Collection<!T> = Collection(name: string, schema: Schema<T>)
  {
    function All(): Find<T> { Find(name, schema, Always, [], 0, None) }
    function Where(condition: Condition): Find<T> { All().Where(condition) }
    function WhereSome<V>(value: Option<V>, make: V -> Condition): Find<T> { All().WhereSome(value, make) }
    function OrderBy(order: Order): Find<T> { All().OrderBy(order) }
  }

  datatype Find<!T> = Find(collection: string, schema: Schema<T>, condition: Condition, orders: seq<Order>, skip: nat, limit: Option<nat>)
  {
    // Several count together: all have to be true.
    function Where(condition: Condition): Find<T> { this.(condition := this.condition.AndAlso(condition)) }
    function WhereSome<V>(value: Option<V>, make: V -> Condition): Find<T> { if value.Some? then Where(make(value.value)) else this }
    // The first one counts most, the next ones where it says nothing.
    function OrderBy(order: Order): Find<T> { this.(orders := orders + [order]) }
    function Limit(most: nat): Find<T> { this.(limit := Some(if limit.Some? && limit.value < most then limit.value else most)) }
    function Skip(count: nat): Find<T> { this.(skip := skip + count, limit := if limit.Some? then Some(if limit.value > count then limit.value - count else 0) else None) }
  }

  // ---------------------------------------------------------------- the schemas are right

  lemma SchemasAreCorrect()
    ensures S.Correct(Ids()) && S.Correct(Dates()) && S.Correct(Blobs())
  {
    forall x: seq<uint8> ensures ReadBlob(BlobJson(x)) == Success(x) {
      Base64.ReadWrite(x);
      var inner := [("base64", String(Base64.OfBytes(x))), ("subType", String("00"))];
      assert Get(inner, "base64") == Some(inner[0].1);
    }
  }
}
