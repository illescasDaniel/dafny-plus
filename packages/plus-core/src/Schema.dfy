// Plus.Schema: one description of a datatype that reads it from JSON, writes it as JSON, checks its
// rules and documents it (JSON Schema). Pure and verified.
//
// The difference with a Json.Codec: reading reports everything that is wrong, not only the first thing,
// values can have rules (lengths, ranges), and the description is data, so an API can publish it.
module Plus.Schema {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Values = Json
  import Bytes = JsonBytes
  import Buffers
  import Parse_ = Parse
  import Utf8
  import Format
  import Date
  import Text

  // ---------------------------------------------------------------- what can be wrong

  datatype Fault =
    | Absent
    | NotOfKind(expected: Kind)
    // A number out of its range.
    | TooSmall(minimum: int)
    | TooLarge(maximum: int)
    // A string or an array of the wrong length.
    | TooShort(shortest: nat)
    | TooLong(longest: nat)
    | NotOneOf(names: seq<string>)
    // A rule given to Where, in its own words.
    | Rejected(rule: string)

  // A fault, and where in the value it is.
  datatype Problem = Problem(path: seq<Step>, fault: Fault)

  // ---------------------------------------------------------------- schemas

  // What a value looks like in JSON, for documentation.
  datatype Shape =
    | AnyShape
    | BoolShape
    | IntShape(minimum: Option<int>, maximum: Option<int>)
    | DecimalShape(places: nat)
    // `format` as in JSON Schema: "", "date-time", "uuid", "email", ...
    | StringShape(minLength: nat, maxLength: Option<nat>, format: string)
    | ChoiceShape(names: seq<string>)
    | ListShape(item: Shape, maxItems: Option<nat>)
    | OptionShape(inner: Shape)
    | ObjectShape(name: string, properties: seq<Property>)
    // One of several objects. The property `tag` says which one, by the name of its case.
    | UnionShape(name: string, tag: string, cases: seq<CaseShape>)

  datatype CaseShape = CaseShape(name: string, description: string, properties: seq<Property>)

  // `absent` is what a missing property means, as JSON, when that is something else than null.
  datatype Property = Property(
    name: string, shape: Shape, required: bool, description: string, absent: Option<Json> := None)

  // How to write a T as JSON and read it back. `holds` are the rules: what `read` returns always follows
  // them, and what follows them is read back unchanged after `write`. That is what Correct says.
  // `scan` reads a T from the bytes of JSON without the tree in between, for OfBytes. The schemas of this module have
  // one; one made with Schema(shape, holds, write, read) has none, and its values are read by way of the tree.
  datatype SchemaData<!T> = Schema(
    shape: Shape,
    ghost holds: T -> bool,
    write: T -> Json,
    read: Json -> Result<T, seq<Problem>>,
    scan: Option<Bytes.Scanner<T>> := None)

  // A scanner is only in a schema when it reads what `read` reads.
  type Schema<!T> = schema: SchemaData<T> | schema.scan.Some? ==> Faithful(schema.scan.value, schema.read)
    witness Schema(AnyShape, (_: T) => true, (_: T) => Null, (_: Json) => Failure([]))

  // At every place in every text, `scan` gives what `read` makes of the value that is there, and where the value ends;
  // nothing where there is no value or `read` refuses it.
  opaque ghost predicate Faithful<T>(scan: Bytes.Scanner<T>, read: Json -> Result<T, seq<Problem>>) {
    forall s: Bytes.Source, i: uint32, depth: uint32 :: scan(s, i, depth) == Bytes.Spec(read, s, i, depth)
  }

  // The scanner of a schema: its own, or the one that every schema has, which makes the tree and reads that.
  function ScannerOf<T>(schema: Schema<T>): (scan: Bytes.Scanner<T>)
    ensures Faithful(scan, schema.read)
  {
    reveal Faithful();
    if schema.scan.Some? then schema.scan.value
    else
      var read := schema.read;
      (s: Bytes.Source, i: uint32, depth: uint32) => Bytes.ScanTree(read, s, i, depth)
  }

  // The same schema with a scanner.
  function Scanning<T>(schema: Schema<T>, scan: Bytes.Scanner<T>): Schema<T>
    requires Faithful(scan, schema.read)
  {
    schema.(scan := Some(scan))
  }

  ghost predicate Correct<T(!new)>(schema: Schema<T>) {
    && (forall x: T :: schema.holds(x) ==> schema.read(schema.write(x)) == Success(x))
    && (forall json: Json :: schema.read(json).Success? ==> schema.holds(schema.read(json).value))
  }

  function Fails<T>(fault: Fault): Result<T, seq<Problem>> {
    Failure([Problem([], fault)])
  }

  function ProblemOf(error: Error): Problem {
    match error
    case Missing(path) => Problem(path, Absent)
    case WrongKind(path, expected) => Problem(path, NotOfKind(expected))
    case OutOfRange(path) => Problem(path, Rejected("must be in range"))
    case _ => Problem([], Rejected("must be JSON"))
  }

  function ReadWith<T>(json: Json, decoder: Decoder<T>): Result<T, seq<Problem>> {
    match decoder(json)
    case Failure(error) => Failure([ProblemOf(error)])
    case Success(x) => Success(x)
  }

  // A schema from a Json.Codec, with a shape to document it.
  function OfCodec<T>(shape: Shape, codec: Codec<T>): Schema<T> {
    Schema(shape, _ => true, codec.encode, (json: Json) => ReadWith(json, codec.decode))
  }

  // ---------------------------------------------------------------- simple values

  function Bools(): Schema<bool> {
    var schema := OfCodec(BoolShape, Values.Bools());
    reveal Faithful();
    Scanning(schema, Bytes.ScanBool)
  }

  function Ints(): Schema<int> {
    var schema := OfCodec(IntShape(None, None), Values.Ints());
    reveal Faithful();
    Scanning(schema, (s: Bytes.Source, i: uint32, depth: uint32) => ScanInt(schema.read, s, i, depth))
  }

  // Any JSON at all.
  function Anything(): Schema<Json> {
    Schema(AnyShape, _ => true, (json: Json) => json, (json: Json) => Success(json))
  }

  function CheckRange(n: int, low: int, high: int): Result<int, seq<Problem>> {
    if n < low then Fails(TooSmall(low)) else if n > high then Fails(TooLarge(high)) else Success(n)
  }

  // From `low` to `high`, both included.
  function IntsBetween(low: int, high: int): Schema<int> {
    var read := (json: Json) => ReadWith(json, AsInt);
    reveal Faithful();
    Schema(IntShape(Some(low), Some(high)), (n: int) => low <= n <= high, OfInt,
           (json: Json) => match ReadWith(json, AsInt) case Success(n) => CheckRange(n, low, high) case r => r,
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             var r := ScanInt(read, s, i, depth);
             if r.Yes? && !(low <= r.value <= high) then Bytes.No else r))
  }

  function ReadNat(json: Json): Result<nat, seq<Problem>> {
    match ReadWith(json, AsInt)
    case Failure(problems) => Failure(problems)
    case Success(n) => if n < 0 then Fails(TooSmall(0)) else Success(n)
  }

  function Nats(): Schema<nat> {
    var read := ReadNat;
    reveal Faithful();
    Schema(IntShape(Some(0), None), (n: nat) => true, (n: nat) => OfInt(n), read,
           Some((s: Bytes.Source, i: uint32, depth: uint32) => ScanNat(read, s, i, depth)))
  }

  function NatsBetween(low: nat, high: nat): Schema<nat> {
    var read := ReadNat;
    reveal Faithful();
    Schema(IntShape(Some(low), Some(high)), (n: nat) => low <= n <= high, (n: nat) => OfInt(n),
           (json: Json) => match ReadNat(json) case Success(n) => CheckNat(n, low, high) case Failure(problems) => Failure(problems),
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             var r := ScanNat(read, s, i, depth);
             if r.Yes? && !(low <= r.value <= high) then Bytes.No else r))
  }

  function CheckNat(n: nat, low: nat, high: nat): Result<nat, seq<Problem>> {
    if n < low then Fails(TooSmall(low)) else if n > high then Fails(TooLarge(high)) else Success(n)
  }

  // The largest number that a column of a database holds. For a larger one, Plus.Db fails with OutOfRange.
  const MostId := 0x7fff_ffff_ffff_ffff

  // The ids of rows.
  function Ids(): Schema<nat> { NatsBetween(0, MostId) }

  // Types that say what was checked: a function that takes a Positive can divide by it, and nobody can forget the check.
  type Positive = n: int | 0 < n witness 1

  function Positives(most: Positive): Schema<Positive> {
    var read := ReadNat;
    reveal Faithful();
    Schema(IntShape(Some(1), Some(most)), (n: Positive) => n <= most, (n: Positive) => OfInt(n),
           (json: Json) => match ReadNat(json) case Success(n) => CheckPositive(n, most) case Failure(problems) => Failure(problems),
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             match ScanNat(read, s, i, depth)
             case Yes(n, end) => if 1 <= n <= most then Bytes.Yes(n as Positive, end) else Bytes.No
             case No => Bytes.No))
  }

  function CheckPositive(n: nat, most: Positive): Result<Positive, seq<Problem>> {
    if n < 1 then Fails(TooSmall(1)) else if n > most then Fails(TooLarge(most)) else Success(n)
  }

  // Numbers with a fixed number of decimals, kept as a whole number: with 2 places, 12.50 is 1250.
  function Decimals(places: nat): Schema<int> {
    var schema := OfCodec(DecimalShape(places), Values.Decimals(places));
    reveal Faithful();
    Scanning(schema, (s: Bytes.Source, i: uint32, depth: uint32) => ScanDecimal(schema.read, places, s, i, depth))
  }

  function Strings(): Schema<string> {
    var schema := OfCodec(StringShape(0, None, ""), Values.Strings());
    reveal Faithful();
    Scanning(schema, Bytes.ScanString)
  }

  // A time, as milliseconds since 1970: "2026-01-31T09:05:00Z". For the years 0000 to 9999.
  function Times(): Schema<int> {
    reveal Faithful();
    Schema(StringShape(0, None, "date-time"), (t: int) => Date.HasUsualYear(t),
           (t: int) => String(Date.FormatUnix(t)), ReadTime,
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             match Bytes.ScanString(s, i, depth)
             case Yes(text, end) =>
               (match Date.ParseUnix(text)
                case Success(t) => if Date.HasUsualYear(t) then Bytes.Yes(t, end) else Bytes.No
                case Failure(_) => Bytes.No)
             case No => Bytes.No))
  }

  function ReadTime(json: Json): Result<int, seq<Problem>> {
    var text :- ReadWith(json, Values.AsString);
    match Date.ParseUnix(text)
    case Success(t) => if Date.HasUsualYear(t) then Success(t) else Fails(Rejected("must be in the years 0000 to 9999"))
    case Failure(error) => Fails(Rejected(Date.Describe(error)))
  }

  function CheckLength(s: string, low: nat, high: nat): Result<string, seq<Problem>> {
    if |s| < low then Fails(TooShort(low)) else if |s| > high then Fails(Fault.TooLong(high)) else Success(s)
  }

  // Strings of `low` to `high` characters.
  function StringsBetween(low: nat, high: nat): Schema<string> {
    reveal Faithful();
    Schema(StringShape(low, Some(high), ""), (s: string) => low <= |s| <= high, (s: string) => String(s),
           (json: Json) => match ReadWith(json, AsString) case Success(s) => CheckLength(s, low, high) case r => r,
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             var r := Bytes.ScanString(s, i, depth);
             if r.Yes? && !(low <= |r.value| <= high) then Bytes.No else r))
  }

  // ---------------------------------------------------------------- choices

  function NameOf<T(==)>(options: seq<(string, T)>, x: T): string {
    if |options| == 0 then "" else if options[0].1 == x then options[0].0 else NameOf(options[1..], x)
  }

  function Named<T>(options: seq<(string, T)>, name: string): (r: Option<T>)
    ensures r.Some? ==> exists option <- options :: option.1 == r.value
  {
    if |options| == 0 then None
    else if options[0].0 == name then Some(options[0].1)
    else Named(options[1..], name)
  }

  function Names<T>(options: seq<(string, T)>): seq<string> {
    seq(|options|, i requires 0 <= i < |options| => options[i].0)
  }

  function ReadChoice<T>(json: Json, options: seq<(string, T)>): Result<T, seq<Problem>> {
    if !json.String? then Fails(NotOfKind(StringKind))
    else
      match Named(options, json.text)
      case Some(x) => Success(x)
      case None => Fails(NotOneOf(Names(options)))
  }

  // Values that have names: Choice([("low", Low), ("high", High)]).
  function Choice<T(==)>(options: seq<(string, T)>): Schema<T> {
    reveal Faithful();
    Schema(ChoiceShape(Names(options)), (x: T) => exists option <- options :: option.1 == x,
           (x: T) => String(NameOf(options, x)), (json: Json) => ReadChoice(json, options),
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             match Bytes.ScanString(s, i, depth)
             case Yes(name, end) => (match Named(options, name) case Some(x) => Bytes.Yes(x, end) case None => Bytes.No)
             case No => Bytes.No))
  }

  // ---------------------------------------------------------------- schemas from schemas

  // Every problem moved to where the part is.
  function Inside(step: Step, problems: seq<Problem>): seq<Problem> {
    seq(|problems|, i requires 0 <= i < |problems| => problems[i].(path := [step] + problems[i].path))
  }

  function ReadItems<T>(
    items: seq<Json>, read: Json -> Result<T, seq<Problem>>, i: nat, done: seq<T>, problems: seq<Problem>)
    : Result<seq<T>, seq<Problem>>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then (if problems == [] then Success(done) else Failure(problems))
    else
      match read(items[i])
      case Success(x) => ReadItems(items, read, i + 1, done + [x], problems)
      case Failure(more) => ReadItems(items, read, i + 1, done, problems + Refused(Inside(Index(i), more), Index(i)))
  } by method {
    var all := new Buffers.Buffer<Option<T>>();
    var bad := new Buffers.Buffer<Problem>();
    bad.PutAll(problems);
    assert bad.all == problems;
    ghost var values: seq<T> := [];
    assert done + values == done;
    assert ReadItems(items, read, i, done, problems) == ReadItems(items, read, i, done + values, bad.all);
    for k := i to |items|
      invariant all.Valid() && fresh(all.Own()) && bad.Valid() && fresh(bad.Own()) && all.Own() !! bad.Own()
      invariant |values| == |all.all| && forall j | 0 <= j < |values| :: all.all[j] == Some(values[j])
      invariant ReadItems(items, read, i, done, problems) == ReadItems(items, read, k, done + values, bad.all)
    {
      match read(items[k])
      case Success(x) =>
        all.Put(Some(x));
        assert done + (values + [x]) == done + values + [x];
        values := values + [x];
      case Failure(more) => bad.PutAll(Refused(Inside(Index(k), more), Index(k)));
    }
    var left := bad.Contents();
    if left != [] { return Failure(left); }
    var found := all.Contents();
    var xs := seq(|found|, j requires 0 <= j < |found| && found[j].Some? => found[j].value);
    assert xs == values;
    var whole := if done == [] then xs else done + xs;
    assert whole == done + values;
    return Success(whole);
  }

  // A part that could not be read has at least one problem, whatever its own schema says.
  function Refused(problems: seq<Problem>, step: Step): (r: seq<Problem>)
    ensures r != []
  {
    if problems == [] then [Problem([step], Rejected("is not valid"))] else problems
  }

  function ReadList<T>(json: Json, read: Json -> Result<T, seq<Problem>>, maxItems: Option<nat>)
    : Result<seq<T>, seq<Problem>>
  {
    if !json.Array? then Fails(NotOfKind(ArrayKind))
    else if maxItems.Some? && |json.items| > maxItems.value then Fails(Fault.TooLong(maxItems.value))
    else ReadItems(json.items, read, 0, [], [])
  }

  function ListOf<T>(schema: Schema<T>, maxItems: Option<nat> := None): Schema<seq<T>> {
    var item := ScannerOf(schema);
    var read := (json: Json) => ReadList(json, schema.read, maxItems);
    reveal Faithful();
    Schema(ListShape(schema.shape, maxItems),
           (xs: seq<T>) => (forall x <- xs :: schema.holds(x)) && (maxItems.Some? ==> |xs| <= maxItems.value),
           (xs: seq<T>) => EncodeItems(xs, schema.write),
           read,
           Some((s: Bytes.Source, i: uint32, depth: uint32) => ScanList(item, schema.read, maxItems, read, s, i, depth)))
  }

  // One page of a longer list; the first is 1. Plus.Plans.Paged makes one.
  datatype Page<T> = Page(items: seq<T>, page: nat, pages: nat, total: nat)

  // `name` is for the documentation, such as "NotePage".
  function Pages<T(==, !new)>(name: string, items: Schema<T>): Schema<Page<T>> {
    Object4(name,
      Required("items", ListOf(items), from := (p: Page<T>) => p.items),
      Required("page", Nats(), from := (p: Page<T>) => p.page),
      Required("pages", Nats(), from := (p: Page<T>) => p.pages),
      Required("total", Nats(), from := (p: Page<T>) => p.total, description := "In all pages"),
      make := (items, page, pages, total) => Page(items, page, pages, total))
  }

  // A part of a longer list, and where it goes on: `next` is what the request for the next part says. None at the end.
  // Plus.Plans.Continued makes one.
  datatype Part<T> = Part(items: seq<T>, next: Option<string>)

  // `name` is for the documentation, such as "NotePart".
  function Parts<T(==, !new)>(name: string, items: Schema<T>): Schema<Part<T>> {
    Object2(name,
      Required("items", ListOf(items), from := (p: Part<T>) => p.items),
      Optional("next", Strings(), from := (p: Part<T>) => p.next, description := "For `after` of the next request; null at the end"),
      make := (items, next) => Part(items, next))
  }

  function ReadOption<T>(json: Json, read: Json -> Result<T, seq<Problem>>): Result<Option<T>, seq<Problem>> {
    if json.Null? then Success(None)
    else
      match read(json)
      case Failure(problems) => Failure(problems)
      case Success(x) => Success(Some(x))
  }

  // None is null. Not for a schema that writes null itself.
  function OptionOf<T>(schema: Schema<T>): Schema<Option<T>> {
    var inner := ScannerOf(schema);
    var read := (json: Json) => ReadOption(json, schema.read);
    reveal Faithful();
    Schema(OptionShape(schema.shape),
           (x: Option<T>) => x.Some? ==> schema.holds(x.value) && !schema.write(x.value).Null?,
           (x: Option<T>) => EncodeOption(x, schema.write),
           read,
           Some((s: Bytes.Source, i: uint32, depth: uint32) => ScanOption(inner, schema.read, read, s, i, depth)))
  }

  // Only the values for which `rule` is true: Where(Strings(), IsEmail, "must be an e-mail address").
  function Where<T>(schema: Schema<T>, rule: T -> bool, description: string): Schema<T> {
    var inner := ScannerOf(schema);
    reveal Faithful();
    Schema(schema.shape, (x: T) => schema.holds(x) && rule(x), schema.write,
           (json: Json) =>
             match schema.read(json)
             case Success(x) => if rule(x) then Success(x) else Fails(Rejected(description))
             case r => r,
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             var r := inner(s, i, depth);
             if r.Yes? && !rule(r.value) then Bytes.No else r))
  }

  // Only the values that `parse` can make something of, as what it makes of them. For types with rules of your own:
  //   Refined(IntsBetween(2, 100), n => if IsPrime(n) then Some(n) else None, (p: Prime) => p, "must be a prime number")
  function Refined<A, T>(schema: Schema<A>, parse: A -> Option<T>, split: T -> A, description: string): Schema<T> {
    var inner := ScannerOf(schema);
    RefinedIsFaithful(inner, schema.read, parse, description);
    Schema(schema.shape, (x: T) => schema.holds(split(x)) && parse(split(x)) == Some(x), (x: T) => schema.write(split(x)),
           ReadRefined(schema.read, parse, description), Some(ScanRefined(inner, parse)))
  }

  function ReadRefined<A, T>(read: Json -> Result<A, seq<Problem>>, parse: A -> Option<T>, description: string): Json -> Result<T, seq<Problem>> {
    (json: Json) =>
      match read(json)
      case Success(a) => OrRejected(parse(a), description)
      case Failure(problems) => Failure(problems)
  }

  function ScanRefined<A, T>(scan: Bytes.Scanner<A>, parse: A -> Option<T>): Bytes.Scanner<T> {
    (s: Bytes.Source, i: uint32, depth: uint32) =>
      match scan(s, i, depth)
      case Yes(a, end) => (match parse(a) case Some(x) => Bytes.Yes(x, end) case None => Bytes.No)
      case No => Bytes.No
  }

  // Apart from Refined, where the solver finds it or not by luck.
  lemma RefinedIsFaithful<A, T>(scan: Bytes.Scanner<A>, read: Json -> Result<A, seq<Problem>>, parse: A -> Option<T>, description: string)
    requires Faithful(scan, read)
    ensures Faithful(ScanRefined(scan, parse), ReadRefined(read, parse, description))
  {
    reveal Faithful();
    var one, other := ScanRefined(scan, parse), ReadRefined(read, parse, description);
    forall s: Bytes.Source, i: uint32, depth: uint32 ensures one(s, i, depth) == Bytes.Spec(other, s, i, depth) {
      assert scan(s, i, depth) == Bytes.Spec(read, s, i, depth);
    }
  }

  function OrRejected<T>(value: Option<T>, description: string): Result<T, seq<Problem>> {
    if value.Some? then Success(value.value) else Fails(Rejected(description))
  }

  // The same JSON for another type: As(Strings(), OfText, ToText).
  function As<A, T>(schema: Schema<A>, make: A -> T, split: T -> A): Schema<T> {
    var inner := ScannerOf(schema);
    reveal Faithful();
    Schema(schema.shape, (x: T) => schema.holds(split(x)), (x: T) => schema.write(split(x)),
           (json: Json) =>
             match schema.read(json)
             case Success(a) => Success(make(a))
             case Failure(problems) => Failure(problems),
           Some((s: Bytes.Source, i: uint32, depth: uint32) =>
             match inner(s, i, depth)
             case Yes(a, end) => Bytes.Yes(make(a), end)
             case No => Bytes.No))
  }

  // A string with a `format` for the documentation: Formatted(Strings(), "uuid").
  function Formatted<T>(schema: Schema<T>, format: string): Schema<T> {
    if schema.shape.StringShape? then schema.(shape := schema.shape.(format := format)) else schema
  }

  // ---------------------------------------------------------------- objects

  // Some fields of an object together, read into one value. `write` gives every name of `properties`, with None
  // for one that is left out of the JSON.
  // `walk` reads the same from the bytes of an object that has its fields in this order: see Walks.
  datatype FieldsData<!T> = Fields(
    properties: seq<Property>,
    ghost holds: T -> bool,
    write: T -> seq<(string, Option<Json>)>,
    read: seq<(string, Json)> -> Result<T, seq<Problem>>,
    walk: Option<FieldsWalker<T>> := None)

  type Fields<!T> = f: FieldsData<T> | f.walk.Some? ==> Walks(f.walk.value, f.properties, f.read)
    witness Fields([], (_: T) => true, (_: T) => [], (_: seq<(string, Json)>) => Failure([]))

  // `fields` has the values that `written` has under the same names, and nothing for what is left out.
  ghost predicate Agree(written: seq<(string, Option<Json>)>, fields: seq<(string, Json)>) {
    forall i | 0 <= i < |written| :: Get(fields, written[i].0) == written[i].1
  }

  function Present(written: seq<(string, Option<Json>)>): seq<(string, Json)> {
    if |written| == 0 then []
    else (match written[0].1 case Some(json) => [(written[0].0, json)] case None => []) + Present(written[1..])
  } by method {
    var all: seq<(string, Json)> := [];
    assert written[0..] == written;
    for i := 0 to |written|
      invariant Present(written) == all + Present(written[i..])
    {
      assert written[i..][0] == written[i] && written[i..][1..] == written[i + 1..];
      if written[i].1.Some? { all := all + [(written[i].0, written[i].1.value)]; }
    }
    return all;
  }

  ghost predicate CorrectFields<T(!new)>(f: Fields<T>) {
    && (forall x: T :: |f.write(x)| == |f.properties|)
    && (forall x: T, i | 0 <= i < |f.properties| :: f.write(x)[i].0 == f.properties[i].name)
    && (forall x: T, fields: seq<(string, Json)> | f.holds(x) && Agree(f.write(x), fields) :: f.read(fields) == Success(x))
    && (forall fields: seq<(string, Json)> :: f.read(fields).Success? ==> f.holds(f.read(fields).value))
  }

  function ReadField<T>(
    fields: seq<(string, Json)>, name: string, read: Json -> Result<T, seq<Problem>>, absent: Option<T>)
    : Result<T, seq<Problem>>
  {
    match Get(fields, name)
    case None => if absent.Some? then Success(absent.value) else Failure([Problem([Key(name)], Absent)])
    case Some(json) =>
      match read(json)
      case Success(x) => Success(x)
      case Failure(problems) => Failure(Inside(Key(name), problems))
  }

  // What a missing field means, for the documentation; null says nothing new.
  function AbsentJson<T>(schema: Schema<T>, absent: Option<T>): Option<Json> {
    var x :- absent;
    var json := schema.write(x);
    if json.Null? then None else Some(json)
  }

  function One<T>(name: string, schema: Schema<T>, absent: Option<T>, description: string): Fields<T> {
    var inner := ScannerOf(schema);
    var property := Property(name, schema.shape, absent.None?, description, AbsentJson(schema, absent));
    var read := (fields: seq<(string, Json)>) => ReadField(fields, name, schema.read, absent);
    Fields([property], schema.holds, (x: T) => [(name, Some(schema.write(x)))], read,
           FieldWalker(inner, schema.read, name, absent, property, read))
  }

  // The walker of one field.
  function FieldWalker<T>(
    inner: Bytes.Scanner<T>, item: Json -> Result<T, seq<Problem>>, name: string, absent: Option<T>, property: Property,
    read: seq<(string, Json)> -> Result<T, seq<Problem>>): (walk: Option<FieldsWalker<T>>)
    requires Faithful(inner, item) && property.name == name && ReadsOne(read, name, item, absent)
    ensures walk.Some? ==> Walks(walk.value, [property], read)
  {
    if |name| <= Buffers.Most then
      var length := |name| as uint32;
      var walk := (s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32) =>
        WalkField(inner, name, length, absent, s, names, open, c, depth);
      FieldWalks(inner, item, name, length, absent, walk, property, read);
      Some(walk)
    else None
  }

  // A field of an object, and where its value comes from.
  datatype Field<!T, !A> = Field(fields: Fields<A>, from: T -> A)

  // A field that must be there.
  function Required<T, A>(name: string, schema: Schema<A>, from: T -> A, description: string := ""): Field<T, A> {
    Field(One(name, schema, None, description), from)
  }

  // A field that can be missing or null: both are None. Written as null.
  function Optional<T, A>(name: string, schema: Schema<A>, from: T -> Option<A>, description: string := ""): Field<T, Option<A>> {
    Field(One(name, OptionOf(schema), Some(None), description), from)
  }

  // A field that means `value` when it is missing. The value must follow the rules of the schema.
  function Default<T, A>(name: string, schema: Schema<A>, value: A, from: T -> A, description: string := ""): Field<T, A> {
    Field(One(name, schema, Some(value), description), from)
  }

  // What a request to change something says about one field.
  datatype Edit<T> =
    | Keep              // the field is missing
    | Clear             // it is null
    | SetTo(value: T)

  function WriteEdit<T>(x: Edit<T>, write: T -> Json): Option<Json> {
    match x
    case Keep => None
    case Clear => Some(Null)
    case SetTo(value) => Some(write(value))
  }

  function ReadEdit<T>(fields: seq<(string, Json)>, name: string, read: Json -> Result<T, seq<Problem>>)
    : Result<Edit<T>, seq<Problem>>
  {
    match Get(fields, name)
    case None => Success(Keep)
    case Some(Null) => Success(Clear)
    case Some(json) =>
      match read(json)
      case Success(x) => Success(SetTo(x))
      case Failure(problems) => Failure(Inside(Key(name), problems))
  }

  // A field that can be left as it is, removed or set: for PATCH, where Optional could not tell the first two
  // apart. Not for a schema that writes null itself.
  function Editable<T, A>(name: string, schema: Schema<A>, from: T -> Edit<A>, description: string := ""): Field<T, Edit<A>> {
    Field(OneEdit(name, schema, description), from)
  }

  function OneEdit<T>(name: string, schema: Schema<T>, description: string): Fields<Edit<T>> {
    var inner, item := ScannerOf(schema), schema.read;
    var property := Property(name, OptionShape(schema.shape), false, description);
    var read := (fields: seq<(string, Json)>) => ReadEdit(fields, name, schema.read);
    var readValue := (json: Json) => ReadEditValue(json, item);
    reveal Faithful();
    var value := (s: Bytes.Source, i: uint32, depth: uint32) => ScanEditValue(inner, item, readValue, s, i, depth);
    Fields([property],
           (x: Edit<T>) => x.SetTo? ==> schema.holds(x.value) && !schema.write(x.value).Null?,
           (x: Edit<T>) => [(name, WriteEdit(x, schema.write))],
           read, FieldWalker(value, readValue, name, Some(Keep), property, read))
  }

  function ReadBoth<A, B>(a: Result<A, seq<Problem>>, b: Result<B, seq<Problem>>): Result<(A, B), seq<Problem>> {
    match (a, b)
    case (Success(x), Success(y)) => Success((x, y))
    case (Failure(p), Failure(q)) => Failure(p + q)
    case (Failure(p), _) => Failure(p)
    case (_, Failure(q)) => Failure(q)
  }

  // The fields of both, with the problems of both.
  function Both<A, B>(a: Fields<A>, b: Fields<B>): Fields<(A, B)> {
    var read := (fields: seq<(string, Json)>) => ReadBoth(a.read(fields), b.read(fields));
    var walk := BothWalker(a, b, read);
    var f: FieldsData<(A, B)> := Fields(a.properties + b.properties, (x: (A, B)) => a.holds(x.0) && b.holds(x.1),
           (x: (A, B)) => a.write(x.0) + b.write(x.1),
           read, walk);
    assert f.walk.Some? ==> Walks(f.walk.value, f.properties, f.read);
    f
  }

  // The walker of both, when both have one.
  function BothWalker<A, B>(a: Fields<A>, b: Fields<B>, read: seq<(string, Json)> -> Result<(A, B), seq<Problem>>)
    : (r: Option<FieldsWalker<(A, B)>>)
    requires forall fields: seq<(string, Json)> :: read(fields) == ReadBoth(a.read(fields), b.read(fields))
    ensures r.Some? ==> Walks(r.value, a.properties + b.properties, read)
  {
    if a.walk.Some? && b.walk.Some? then
      var first, second := a.walk.value, b.walk.value;
      var walk := (s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32) =>
        WalkBoth(first, second, s, names, open, c, depth);
      BothWalks(a, b, read, walk);
      Some(walk)
    else None
  }

  // The fields as an object of your own type. `split` takes a T apart into what `make` puts together.
  function Object<A, T>(name: string, f: Fields<A>, make: A -> T, split: T -> A): Schema<T> {
    var read := (json: Json) =>
      if !json.Object? then Fails(NotOfKind(ObjectKind))
      else
        match f.read(json.fields)
        case Success(a) => Success(make(a))
        case Failure(problems) => Failure(problems);
    Schema(ObjectShape(name, f.properties), (x: T) => f.holds(split(x)), (x: T) => Json.Object(Present(f.write(split(x)))),
           read, ObjectScanner(f, make, read))
  }

  // The scanner of an object, when its fields have a walker and no two of them have the same name.
  function ObjectScanner<A, T>(f: Fields<A>, make: A -> T, read: Json -> Result<T, seq<Problem>>): (r: Option<Bytes.Scanner<T>>)
    requires forall json: Json :: read(json) == ReadObject(json, f.read, make)
    ensures r.Some? ==> Faithful(r.value, read)
  {
    reveal Faithful();
    if f.walk.None? then None
    else
      match NamesOf(f.properties)
      case None => None
      case Some(names) =>
        var walk := f.walk.value;
        Some((s: Bytes.Source, i: uint32, depth: uint32) => ScanObject(walk, names, f.properties, f.read, make, read, s, i, depth))
  }

  function ReadObject<A, T>(json: Json, read: seq<(string, Json)> -> Result<A, seq<Problem>>, make: A -> T): Result<T, seq<Problem>> {
    if !json.Object? then Fails(NotOfKind(ObjectKind))
    else
      match read(json.fields)
      case Success(a) => Success(make(a))
      case Failure(problems) => Failure(problems)
  }

  // Object1 to Object10 do the same for separate fields, which say where their values come from:
  //   Object2("Note", Required("id", Nats(), from := (n: Note) => n.id),
  //                   Required("text", Strings(), from := (n: Note) => n.text),
  //           make := (id, text) => Note(id, text))
  // They ask for a proof that `make` gives back the value that the fields were taken from, which Dafny finds by
  // itself: two fields of the same type cannot be mixed up unnoticed.
  // Make and Split only turn (a, b, c) into (a, (b, c)) and back.

  function Object1<A, T(!new)>(
    name: string, a: Field<T, A>,
    make: (A) -> T): Schema<T>
    requires forall x: T :: make(a.from(x)) == x
  {
    Object(name, a.fields, make, a.from)
  }

  function Make2<A, B, T>(make: (A, B) -> T): ((A, B)) -> T {
    (x: (A, B)) => make(x.0, x.1)
  }

  function Split2<A, B, T>(a: T -> A, b: T -> B): T -> (A, B) {
    (x: T) => (a(x), b(x))
  }

  function Object2<A, B, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>,
    make: (A, B) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x)) == x
  {
    Object(name, Both(a.fields, b.fields), Make2(make), Split2(a.from, b.from))
  }

  function Make3<A, B, C, T>(make: (A, B, C) -> T): ((A, (B, C))) -> T {
    (x: (A, (B, C))) => make(x.0, x.1.0, x.1.1)
  }

  function Split3<A, B, C, T>(a: T -> A, b: T -> B, c: T -> C): T -> (A, (B, C)) {
    (x: T) => (a(x), (b(x), c(x)))
  }

  function Object3<A, B, C, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>,
    make: (A, B, C) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, c.fields)), Make3(make), Split3(a.from, b.from, c.from))
  }

  function Make4<A, B, C, D, T>(make: (A, B, C, D) -> T): ((A, (B, (C, D)))) -> T {
    (x: (A, (B, (C, D)))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1)
  }

  function Split4<A, B, C, D, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D): T -> (A, (B, (C, D))) {
    (x: T) => (a(x), (b(x), (c(x), d(x))))
  }

  function Object4<A, B, C, D, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>,
    make: (A, B, C, D) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, d.fields))), Make4(make), Split4(a.from, b.from, c.from, d.from))
  }

  function Make5<A, B, C, D, E, T>(make: (A, B, C, D, E) -> T): ((A, (B, (C, (D, E))))) -> T {
    (x: (A, (B, (C, (D, E))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1)
  }

  function Split5<A, B, C, D, E, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E): T -> (A, (B, (C, (D, E)))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), e(x)))))
  }

  function Object5<A, B, C, D, E, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>,
    make: (A, B, C, D, E) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, e.fields)))), Make5(make), Split5(a.from, b.from, c.from, d.from, e.from))
  }

  function Make6<A, B, C, D, E, F, T>(make: (A, B, C, D, E, F) -> T): ((A, (B, (C, (D, (E, F)))))) -> T {
    (x: (A, (B, (C, (D, (E, F)))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1)
  }

  function Split6<A, B, C, D, E, F, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E, f: T -> F): T -> (A, (B, (C, (D, (E, F))))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), (e(x), f(x))))))
  }

  function Object6<A, B, C, D, E, F, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>,
    make: (A, B, C, D, E, F) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x), f.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, f.fields))))), Make6(make), Split6(a.from, b.from, c.from, d.from, e.from, f.from))
  }

  function Make7<A, B, C, D, E, F, G, T>(make: (A, B, C, D, E, F, G) -> T): ((A, (B, (C, (D, (E, (F, G))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, G))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1)
  }

  function Split7<A, B, C, D, E, F, G, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E, f: T -> F, g: T -> G): T -> (A, (B, (C, (D, (E, (F, G)))))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), (e(x), (f(x), g(x)))))))
  }

  function Object7<A, B, C, D, E, F, G, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>,
    make: (A, B, C, D, E, F, G) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x), f.from(x), g.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields)))))), Make7(make), Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from))
  }

  function Make8<A, B, C, D, E, F, G, H, T>(make: (A, B, C, D, E, F, G, H) -> T): ((A, (B, (C, (D, (E, (F, (G, H)))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, H)))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1)
  }

  function Split8<A, B, C, D, E, F, G, H, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E, f: T -> F, g: T -> G, h: T -> H): T -> (A, (B, (C, (D, (E, (F, (G, H))))))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), (e(x), (f(x), (g(x), h(x))))))))
  }

  function Object8<A, B, C, D, E, F, G, H, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>,
    make: (A, B, C, D, E, F, G, H) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x), f.from(x), g.from(x), h.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields))))))), Make8(make), Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from))
  }

  function Make9<A, B, C, D, E, F, G, H, I, T>(make: (A, B, C, D, E, F, G, H, I) -> T): ((A, (B, (C, (D, (E, (F, (G, (H, I))))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, (H, I))))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1)
  }

  function Split9<A, B, C, D, E, F, G, H, I, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E, f: T -> F, g: T -> G, h: T -> H, i: T -> I): T -> (A, (B, (C, (D, (E, (F, (G, (H, I)))))))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), (e(x), (f(x), (g(x), (h(x), i(x)))))))))
  }

  function Object9<A, B, C, D, E, F, G, H, I, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>, i: Field<T, I>,
    make: (A, B, C, D, E, F, G, H, I) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x), f.from(x), g.from(x), h.from(x), i.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields)))))))), Make9(make), Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from))
  }

  function Make10<A, B, C, D, E, F, G, H, I, J, T>(make: (A, B, C, D, E, F, G, H, I, J) -> T): ((A, (B, (C, (D, (E, (F, (G, (H, (I, J)))))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, (H, (I, J)))))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1)
  }

  function Split10<A, B, C, D, E, F, G, H, I, J, T>(a: T -> A, b: T -> B, c: T -> C, d: T -> D, e: T -> E, f: T -> F, g: T -> G, h: T -> H, i: T -> I, j: T -> J): T -> (A, (B, (C, (D, (E, (F, (G, (H, (I, J))))))))) {
    (x: T) => (a(x), (b(x), (c(x), (d(x), (e(x), (f(x), (g(x), (h(x), (i(x), j(x))))))))))
  }

  function Object10<A, B, C, D, E, F, G, H, I, J, T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>, i: Field<T, I>, j: Field<T, J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> T): Schema<T>
    requires forall x: T :: make(a.from(x), b.from(x), c.from(x), d.from(x), e.from(x), f.from(x), g.from(x), h.from(x), i.from(x), j.from(x)) == x
  {
    Object(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))))))))), Make10(make), Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from))
  }

  // ---------------------------------------------------------------- one of several objects

  // One constructor of a T: its name in JSON, which values it `Has`, and its fields.
  datatype Case<!T> = Case(
    shape: CaseShape,
    ghost holds: T -> bool,
    Has: T -> bool,
    write: T -> seq<(string, Option<Json>)>,
    read: seq<(string, Json)> -> Result<T, seq<Problem>>)

  // For a constructor without fields.
  function NoFields(): Fields<()> {
    Fields([], (_: ()) => true, (_: ()) => [], (_: seq<(string, Json)>) => Success(()))
  }

  // `split` is None for the values of the other constructors:
  //   CaseOf("added", One("id", Nats(), None, ""), (id: nat) => Added(id), (x: Event) => if x.Added? then Some(x.id) else None)
  // More fields are put together with Both.
  function CaseOf<A, T>(name: string, f: Fields<A>, make: A -> T, split: T -> Option<A>, description: string := ""): Case<T> {
    Case(CaseShape(name, description, f.properties),
         (x: T) => split(x).Some? && f.holds(split(x).value),
         (x: T) => split(x).Some?,
         (x: T) => match split(x) case Some(a) => f.write(a) case None => [],
         (fields: seq<(string, Json)>) =>
           match f.read(fields) case Success(a) => Success(make(a)) case Failure(problems) => Failure(problems))
  }

  // A constructor without fields: JustName("ready", Ready, (x: Event) => x.Ready?)
  function JustName<T>(name: string, value: T, Is: T -> bool, description: string := ""): Case<T> {
    CaseOf(name, NoFields(), (_: ()) => value, (x: T) => if Is(x) then Some(()) else None, description)
  }

  // A datatype with several constructors, as an object with `tag` and the fields of its constructor:
  // {"type":"added","id":7}. For constructors that are only names, see Choice.
  function Union<T>(name: string, tag: string, cases: seq<Case<T>>): Schema<T> {
    Schema(UnionShape(name, tag, CaseShapes(cases)), (x: T) => HoldsIn(cases, x), (x: T) => WriteCase(tag, cases, x),
           (json: Json) =>
             if !json.Object? then Fails(NotOfKind(ObjectKind))
             else
               match Get(json.fields, tag)
               case None => Failure([Problem([Key(tag)], Absent)])
               case Some(String(which)) => ReadCase(tag, cases, 0, which, json.fields)
               case Some(_) => Failure([Problem([Key(tag)], NotOfKind(StringKind))]))
  }

  function CaseShapes<T>(cases: seq<Case<T>>): seq<CaseShape> {
    seq(|cases|, i requires 0 <= i < |cases| => cases[i].shape)
  }

  function WriteCase<T>(tag: string, cases: seq<Case<T>>, x: T): Json {
    if |cases| == 0 then Null
    else if cases[0].Has(x) then Json.Object([(tag, String(cases[0].shape.name))] + Present(cases[0].write(x)))
    else WriteCase(tag, cases[1..], x)
  }

  function ReadCase<T>(tag: string, cases: seq<Case<T>>, i: nat, which: string, fields: seq<(string, Json)>)
    : Result<T, seq<Problem>>
    requires i <= |cases|
    decreases |cases| - i
  {
    if i == |cases| then
      Failure([Problem([Key(tag)], NotOneOf(seq(|cases|, k requires 0 <= k < |cases| => cases[k].shape.name)))])
    else if cases[i].shape.name == which then cases[i].read(fields)
    else ReadCase(tag, cases, i + 1, which, fields)
  }

  ghost predicate HoldsIn<T>(cases: seq<Case<T>>, x: T) {
    |cases| > 0 && if cases[0].Has(x) then cases[0].holds(x) else HoldsIn(cases[1..], x)
  }

  // ---------------------------------------------------------------- whole texts

  datatype ReadError =
    // Not JSON at all.
    | NotJson(error: Error)
    | Invalid(problems: seq<Problem>)

  function ToText<T>(schema: Schema<T>, x: T): string {
    Write(schema.write(x))
  }

  function OfText<T>(schema: Schema<T>, text: string): Result<T, ReadError> {
    match Parse(text)
    case Failure(error) => Failure(NotJson(error))
    case Success(json) =>
      match schema.read(json)
      case Failure(problems) => Failure(Invalid(problems))
      case Success(x) => Success(x)
  }

  // Why bytes are not a value.
  datatype BytesError =
    // They are not text in UTF-8.
    | NotText(error: Utf8.Error)
    | NotValue(reason: ReadError)

  // A value from the bytes of JSON: the same as OfText of the text that the bytes are, and faster. With the scanners of
  // the schema, neither the text nor the tree of JSON is made.
  function OfBytes<T>(schema: Schema<T>, bytes: seq<uint8>): Result<T, BytesError> {
    OfBytesByText(schema, bytes)
  } by method {
    if |bytes| <= Buffers.Most {
      var n := |bytes| as uint32;
      var isText := Utf8.IsText(bytes);
      if isText {
        var s: Bytes.Source := Bytes.Input(bytes, n);
        ghost var text := Bytes.TextOf(s);
        Utf8.AlignedAtStart(bytes, text);
        var start := Bytes.AfterSpace(bytes, n, 0, text, 0);
        var scan := ScannerOf(schema);
        var r := scan(s, start, MaxDepth as uint32);
        if r.Yes? {
          reveal Faithful();
          ghost var after := Bytes.ValueAtOf(s, start, MaxDepth as uint32, start as nat);
          var last := Bytes.AfterSpace(bytes, n, r.end, text, after);
          Utf8.Peek(bytes, last as nat, text, after + (last - r.end) as nat);
          if last == n { return Success(r.value); }
        }
      }
    }
    return OfBytesByText(schema, bytes);   // which error it is
  }

  // By way of the text.
  function OfBytesByText<T>(schema: Schema<T>, bytes: seq<uint8>): Result<T, BytesError> {
    match Utf8.Decode(bytes)
    case Failure(error) => Failure(NotText(error))
    case Success(text) =>
      match OfText(schema, text)
      case Failure(error) => Failure(NotValue(error))
      case Success(x) => Success(x)
  }

  function DescribeBytesError(error: BytesError): string {
    match error
    case NotText(_) => "this is not text in UTF-8"
    case NotValue(reason) => DescribeReadError(reason)
  }

  // "must be at least 3 characters long"
  function DescribeFault(fault: Fault): string {
    match fault
    case Absent => "is missing"
    case NotOfKind(expected) => "must be " + DescribeKind(expected)
    case TooSmall(minimum) => "must be at least " + Format.Int(minimum)
    case TooLarge(maximum) => "must be at most " + Format.Int(maximum)
    case TooShort(shortest) => "must have at least " + Format.Nat(shortest) + (if shortest == 1 then " character" else " characters")
    case TooLong(longest) => "must have a length of at most " + Format.Nat(longest)
    case NotOneOf(names) => "must be one of: " + Text.Join(names, ", ")
    case Rejected(rule) => rule
  }

  function DescribeProblem(problem: Problem): string {
    (if problem.path == [] then "the value" else DescribePath(problem.path)) + " " + DescribeFault(problem.fault)
  }

  function DescribeReadError(error: ReadError): string {
    match error
    case NotJson(reason) => "this is not JSON: " + Values.Describe(reason)
    case Invalid(problems) =>
      Text.Join(seq(|problems|, i requires 0 <= i < |problems| => DescribeProblem(problems[i])), "; ")
  }

  // The path as a JSON pointer (RFC 6901): "/users/2/name".
  function Pointer(path: seq<Step>): string {
    if |path| == 0 then ""
    else
      "/" + (match path[0]
             case Index(i) => Format.Nat(i)
             case Key(name) => Text.Replace(Text.Replace(name, "~", "~0"), "/", "~1"))
      + Pointer(path[1..])
  }

  // ---------------------------------------------------------------- reading from bytes
  // The scanners of the schemas above. Each is a function that gives, at a place in the bytes, what `read` of its schema makes
  // of the value there (Bytes.Spec), and a loop that finds it without the tree. What a loop does not read, such as a value of
  // another kind or JSON with an error, is read by way of the tree (Bytes.ScanTree): slower, and never a guess.

  function ScanInt(read: Json -> Result<int, seq<Problem>>, s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<int>
    requires forall json: Json :: read(json) == ReadWith(json, AsInt)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    var ok, negative, size, places, end := Bytes.ReadDecimal(s, i, depth);
    if ok && places == 0 { return Bytes.Yes(if negative then -(size as int) else size as int, end); }
    return Bytes.ScanTree(read, s, i, depth);
  }

  function ScanNat(read: Json -> Result<nat, seq<Problem>>, s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<nat>
    requires forall json: Json :: read(json) == ReadNat(json)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    var ok, negative, size, places, end := Bytes.ReadDecimal(s, i, depth);
    if ok && places == 0 && !negative { return Bytes.Yes(size as nat, end); }
    return Bytes.ScanTree(read, s, i, depth);
  }

  // With 2 places, 12.50 is 1250, and so are 12.5 and 1250 hundredths written in any other way.
  function ScanDecimal(read: Json -> Result<int, seq<Problem>>, places: nat, s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<int>
    requires forall json: Json :: read(json) == ReadWith(json, AsDecimal(places))
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    var ok, negative, size, written, end := Bytes.ReadDecimal(s, i, depth);
    if ok && written as nat <= places <= written as nat + 1000 {
      var n := if negative then -(size as int) else size as int;
      return Bytes.Yes(if written as nat == places then n else n * Parse_.Power(10, places - written as nat), end);
    }
    return Bytes.ScanTree(read, s, i, depth);
  }

  function ScanOption<T>(
    inner: Bytes.Scanner<T>, item: Json -> Result<T, seq<Problem>>, read: Json -> Result<Option<T>, seq<Problem>>,
    s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<Option<T>>
    requires Faithful(inner, item) && forall json: Json :: read(json) == ReadOption(json, item)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    if i < s.n && s.bytes[i] == 0x6E { return Bytes.ScanTree(read, s, i, depth); }   // null, or nothing
    reveal Faithful();
    Bytes.NotNull(s, i, depth);
    match inner(s, i, depth) {
      case Yes(x, end) => return Bytes.Yes(Some(x), end);
      case No => return Bytes.No;
    }
  }

  // When every item is read, ReadItems has them all and no problem.
  lemma ReadItemsAll<T>(items: seq<Json>, read: Json -> Result<T, seq<Problem>>, values: seq<T>, i: nat)
    requires |items| == |values| && i <= |items| && forall j | 0 <= j < |items| :: read(items[j]) == Success(values[j])
    ensures ReadItems(items, read, i, values[..i], []) == Success(values)
    decreases |items| - i
  {
    if i < |items| {
      assert values[..i] + [values[i]] == values[..i + 1];
      ReadItemsAll(items, read, values, i + 1);
    } else {
      assert values[..i] == values;
    }
  }

  // An array, item by item. Each item is read by the scanner of its schema, where it is.
  function ScanList<T>(
    item: Bytes.Scanner<T>, itemRead: Json -> Result<T, seq<Problem>>, maxItems: Option<nat>,
    read: Json -> Result<seq<T>, seq<Problem>>, s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<seq<T>>
    requires Faithful(item, itemRead) && forall json: Json :: read(json) == ReadList(json, itemRead, maxItems)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    hide ValueAt, ItemsFrom, SkipSpace;
    var bytes, n := s.bytes, s.n;
    if i >= n || bytes[i] != 0x5B || depth == 0 { return Bytes.ScanTree(read, s, i, depth); }
    ghost var text := Bytes.TextOf(s);
    ghost var k := Utf8.AsciiIsAligned(bytes, i as nat, text);
    Utf8.Peek(bytes, i as nat, text, k);
    var start := Bytes.AfterSpace(bytes, n, i + 1, text, k + 1);
    ghost var first: nat := k + 1 + (start - i - 1) as nat;
    Utf8.Peek(bytes, start as nat, text, first);
    if start < n && bytes[start] == 0x5D {
      Bytes.EmptyArrayIs(text, k, depth as nat, first);
      Bytes.ValueIs(s, i, depth, k, Array([]), first + 1, start + 1);
      return Bytes.Yes([], start + 1);
    }
    reveal Faithful();
    var one := item(s, start, depth - 1);
    if one.No? { return Bytes.ScanTree(read, s, i, depth); }
    ghost var firstEnd := Bytes.ValueAtOf(s, start, depth - 1, first);
    var items := new Buffers.Buffer<Bytes.Scanned<T>>(16);
    items.Put(one);
    var end := one.end;
    ghost var after: nat := firstEnd;
    ghost var trees: seq<Json> := [Bytes.Value(s, start, depth - 1).value.0];
    ghost var values: seq<T> := [one.value];
    ghost var whole := ItemsFrom(text, firstEnd, depth as nat - 1, trees);
    while true
      invariant i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
      invariant items.Valid() && fresh(items.Own())
      invariant |trees| == |values| == |items.all| > 0
      invariant forall j | 0 <= j < |values| :: items.all[j].Yes? && items.all[j].value == values[j] && itemRead(trees[j]) == Success(values[j])
      invariant ValueAt(text, first, depth as nat - 1) == Success((trees[0], firstEnd))
      invariant whole == ItemsFrom(text, firstEnd, depth as nat - 1, [trees[0]]) == ItemsFrom(text, after, depth as nat - 1, trees)
      decreases n - end
    {
      var comma := Bytes.AfterSpace(bytes, n, end, text, after);
      ghost var mark: nat := after + (comma - end) as nat;
      Utf8.Peek(bytes, comma as nat, text, mark);
      if comma == n { return Bytes.ScanTree(read, s, i, depth); }
      if bytes[comma] == 0x5D {
        Bytes.LastItemIs(text, after, depth as nat - 1, trees, mark);
        Bytes.ArrayIs(text, k, depth as nat, first, trees[0], firstEnd, trees, mark + 1);
        Bytes.ValueIs(s, i, depth, k, Array(trees), mark + 1, comma + 1);
        var all := items.Contents();
        if maxItems.Some? && |all| > maxItems.value { return Bytes.ScanTree(read, s, i, depth); }
        ReadItemsAll(trees, itemRead, values, 0);
        assert values[..0] == [];
        var xs := seq(|all|, j requires 0 <= j < |all| && all[j].Yes? => all[j].value);
        assert xs == values;
        return Bytes.Yes(xs, comma + 1);
      }
      if bytes[comma] != 0x2C { return Bytes.ScanTree(read, s, i, depth); }
      var next := Bytes.AfterSpace(bytes, n, comma + 1, text, mark + 1);
      ghost var nextChar: nat := mark + 1 + (next - comma - 1) as nat;
      one := item(s, next, depth - 1);
      if one.No? { return Bytes.ScanTree(read, s, i, depth); }
      ghost var from := after;
      after := Bytes.ValueAtOf(s, next, depth - 1, nextChar);
      ghost var tree := Bytes.Value(s, next, depth - 1).value.0;
      Bytes.NextItemIs(text, from, depth as nat - 1, trees, mark, nextChar, tree, after);
      items.Put(one);
      end := one.end;
      trees, values := trees + [tree], values + [one.value];
    }
  }

  // `read` reads one field: what `item` makes of its value, or `absent` without the field.
  ghost predicate ReadsOne<T>(
    read: seq<(string, Json)> -> Result<T, seq<Problem>>, name: string, item: Json -> Result<T, seq<Problem>>, absent: Option<T>)
  {
    forall fields: seq<(string, Json)> ::
      read(fields).ToOption() == match Get(fields, name) case None => absent case Some(json) => item(json).ToOption()
  }

  // The value of a field of a request to change something: null, or a value.
  function ReadEditValue<T>(json: Json, read: Json -> Result<T, seq<Problem>>): Result<Edit<T>, seq<Problem>> {
    if json.Null? then Success(Clear)
    else
      match read(json)
      case Success(x) => Success(SetTo(x))
      case Failure(problems) => Failure(problems)
  }

  function ScanEditValue<T>(
    inner: Bytes.Scanner<T>, item: Json -> Result<T, seq<Problem>>, read: Json -> Result<Edit<T>, seq<Problem>>,
    s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<Edit<T>>
    requires Faithful(inner, item) && forall json: Json :: read(json) == ReadEditValue(json, item)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    if i < s.n && s.bytes[i] == 0x6E { return Bytes.ScanTree(read, s, i, depth); }   // null, or nothing
    reveal Faithful();
    Bytes.NotNull(s, i, depth);
    match inner(s, i, depth) {
      case Yes(x, end) => return Bytes.Yes(SetTo(x), end);
      case No => return Bytes.No;
    }
  }

  // ---------------------------------------------------------------- reading from bytes: objects
  // Most objects have their fields in the order of their schema, perhaps without some of them, perhaps with fields between
  // them that the schema does not know. A walker reads the fields of such an object in one pass: it is given the names of
  // all properties of the object and the byte after the fields that were read so far, and returns its value and the byte
  // after its own fields. What it returns is right for an object that has no field of its names after that: so only fields
  // that the schema does not know may follow, and then the '}'. When something else follows, or the walker returns
  // nothing, the object is read by way of its tree.

  type FieldsWalker<T> = (Bytes.Source, Bytes.Names, uint32, uint32, uint32) -> Bytes.Scanned<T>

  // The fields `done` of the object that begins at byte `open` are read, and byte `c` is after them: after the '{' when
  // there are none, else after the value of the last one.
  opaque ghost predicate Consumed(s: Bytes.Source, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>) {
    var text := Bytes.TextOf(s);
    var k, at := Utf8.CharAt(s.bytes, open as nat, text), Utf8.CharAt(s.bytes, c as nat, text);
    && k.Some? && at.Some? && k.value < |text| && text[k.value] == '{'
    && if done == [] then at.value == k.value + 1
       else
         && k.value + 1 < at.value
         && var first := FieldAt(text, SkipSpace(text, k.value + 1), depth as nat);
            && first.Success? && first.value.0 == done[0]
            && FieldsFrom(text, first.value.1, depth as nat, [done[0]]) == FieldsFrom(text, at.value, depth as nat, done)
  }

  // The character that begins at byte `c`.
  lemma ConsumedAt(s: Bytes.Source, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>) returns (at: nat)
    requires Consumed(s, open, c, depth, done)
    ensures Utf8.CharAt(s.bytes, c as nat, Bytes.TextOf(s)) == Some(at) && Utf8.Aligned(s.bytes, c as nat, Bytes.TextOf(s), at)
  {
    reveal Consumed();
    at := Utf8.CharAt(s.bytes, c as nat, Bytes.TextOf(s)).value;
  }

  // After the '{', before the first field.
  lemma NothingConsumed(s: Bytes.Source, open: uint32, depth: uint32)
    requires open < s.n && s.bytes[open] == 0x7B
    ensures Consumed(s, open, open + 1, depth, [])
  {
    reveal Consumed();
    var text := Bytes.TextOf(s);
    var k := Utf8.AsciiIsAligned(s.bytes, open as nat, text);
    Utf8.Peek(s.bytes, open as nat, text, k);
    Utf8.AlignedIs(s.bytes, open as nat, text, k);
    Utf8.AlignedIs(s.bytes, open as nat + 1, text, k + 1);
  }

  // No field has the name of a property.
  ghost predicate NotNamed(fields: seq<(string, Json)>, properties: seq<Property>) {
    forall i, j | 0 <= i < |fields| && 0 <= j < |properties| :: fields[i].0 != properties[j].name
  }

  ghost predicate IsProperty(name: string, properties: seq<Property>) {
    exists j | 0 <= j < |properties| :: name == properties[j].name
  }

  // The names of all these properties are in `names`.
  ghost predicate Covers(names: Bytes.Names, properties: seq<Property>) {
    forall j | 0 <= j < |properties| :: Bytes.IsKnown(properties[j].name, names)
  }

  // No field has one of `names`: the schema does not know them.
  ghost predicate Unknown(fields: seq<(string, Json)>, names: Bytes.Names) {
    forall i | 0 <= i < |fields| :: !Bytes.IsKnown(fields[i].0, names)
  }

  // Every field has the name of one of these properties, or the schema does not know it.
  ghost predicate OwnOrUnknown(fields: seq<(string, Json)>, properties: seq<Property>, names: Bytes.Names) {
    forall i | 0 <= i < |fields| :: IsProperty(fields[i].0, properties) || !Bytes.IsKnown(fields[i].0, names)
  }

  // After `done`, the walker read the fields `more`, and its value is what `read` makes of them, whatever fields of
  // other names the object has.
  ghost predicate WalkedOver<T>(
    r: Bytes.Scanned<T>, s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>,
    properties: seq<Property>, read: seq<(string, Json)> -> Result<T, seq<Problem>>, more: seq<(string, Json)>)
    requires r.Yes?
  {
    && c <= r.end && Consumed(s, open, r.end, depth, done + more) && OwnOrUnknown(more, properties, names)
    && forall rest: seq<(string, Json)> | NotNamed(rest, properties) :: read(done + more + rest) == Success(r.value)
  }

  opaque ghost predicate Walks<T>(
    walk: FieldsWalker<T>, properties: seq<Property>, read: seq<(string, Json)> -> Result<T, seq<Problem>>)
  {
    forall s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>
      | && Consumed(s, open, c, depth, done) && NotNamed(done, properties) && DistinctNames(properties) && Covers(names, properties)
        && walk(s, names, open, c, depth).Yes? ::
      exists more: seq<(string, Json)> :: WalkedOver(walk(s, names, open, c, depth), s, names, open, c, depth, done, properties, read, more)
  }

  // One field: the next one of the object when it has this name, or the one after the fields that the schema does not
  // know. When neither has it, the field is missing, as far as this walker can tell.
  function WalkField<T>(
    inner: Bytes.Scanner<T>, name: string, length: uint32, absent: Option<T>,
    s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32): Bytes.Scanned<T>
    requires length as nat == |name|
  {
    var v := Bytes.FieldValueAt(s.bytes, s.n, open, c, name, length);
    var at := if v != 0 then c else Bytes.UnknownsEnd(s, names, open, c, depth);
    if at == 0 then Bytes.No   // what follows is no JSON: the tree will say what is wrong with it
    else
      var w := if at == c then v else Bytes.FieldValueAt(s.bytes, s.n, open, at, name, length);
      var r := if w == 0 then Bytes.No else inner(s, w, depth);
      if r.No? && absent.Some? then Bytes.Yes(absent.value, at) else r
  }

  lemma GetAfter(fields: seq<(string, Json)>, more: seq<(string, Json)>, name: string)
    requires forall i | 0 <= i < |fields| :: fields[i].0 != name
    ensures Get(fields + more, name) == Get(more, name)
  {
    if |fields| > 0 {
      assert (fields + more)[1..] == fields[1..] + more;
      GetAfter(fields[1..], more, name);
    } else {
      assert fields + more == more;
    }
  }

  // After the fields `done`, the field that begins at character `start` and ends before character `after`, with a comma
  // before it unless it is the first: they are read up to byte `end`.
  lemma {:isolate_assertions} OneMoreField(
    s: Bytes.Source, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>, field: (string, Json), end: uint32,
    comma: nat, start: nat, after: nat)
    requires Consumed(s, open, c, depth, done) && Utf8.Aligned(s.bytes, end as nat, Bytes.TextOf(s), after)
    requires var text := Bytes.TextOf(s); var at := Utf8.CharAt(s.bytes, c as nat, text);
             && at.Some? && at.value <= start < after <= |text| && FieldAt(text, start, depth as nat) == Success((field, after))
             && (open < c && c - 1 == open ==> start == SkipSpace(text, at.value))
             && (!(open < c && c - 1 == open) ==>
                   && at.value <= comma < start && comma == SkipSpace(text, at.value) && text[comma] == ','
                   && start == SkipSpace(text, comma + 1))
    ensures Consumed(s, open, end, depth, done + [field])
  {
    hide ValueAt, FieldsFrom, FieldAt, SkipSpace;
    reveal Consumed();
    var text := Bytes.TextOf(s);
    var k, at := Utf8.CharAt(s.bytes, open as nat, text).value, Utf8.CharAt(s.bytes, c as nat, text).value;
    Utf8.Peek(s.bytes, open as nat, text, k);
    Utf8.AlignedOnce(s.bytes, c as nat, open as nat + 1, text, at, k + 1);
    Utf8.AlignedIs(s.bytes, end as nat, text, after);
    if done == [] {
      assert done + [field] == [field];
    } else {
      Bytes.NextFieldIs(text, at, depth as nat, done, comma, start, field, after);
      assert (done + [field])[0] == done[0];
    }
  }

  // The walker went over the field (name, json).
  lemma FieldWalked(
    s: Bytes.Source, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>, name: string, length: uint32,
    json: Json, end: uint32)
    requires Consumed(s, open, c, depth, done) && length as nat == |name|
    requires Bytes.FieldValueAt(s.bytes, s.n, open, c, name, length) != 0
    requires Bytes.Value(s, Bytes.FieldValueAt(s.bytes, s.n, open, c, name, length), depth) == Some((json, end))
    ensures c <= end && Consumed(s, open, end, depth, done + [(name, json)])
  {
    var at := ConsumedAt(s, open, c, depth, done);
    var comma, start, after := Bytes.FieldValueIs(s, open, c, name, length, depth, at);
    OneMoreField(s, open, c, depth, done, (name, json), end, comma, start, after);
  }

  // The fields that the schema does not know, after `done`.
  lemma UnknownsWalked(s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>)
    returns (more: seq<(string, Json)>)
    requires Consumed(s, open, c, depth, done) && Bytes.UnknownsEnd(s, names, open, c, depth) != 0
    ensures Unknown(more, names) && Consumed(s, open, Bytes.UnknownsEnd(s, names, open, c, depth), depth, done + more)
    decreases s.n as int - c as int
  {
    var next := Bytes.UnknownEnd(s, names, open, c, depth);
    if c < next <= s.n {
      var at := ConsumedAt(s, open, c, depth, done);
      var comma, start, after, field := Bytes.UnknownEndIs(s, names, open, c, depth, at);
      OneMoreField(s, open, c, depth, done, field, next, comma, start, after);
      var rest := UnknownsWalked(s, names, open, next, depth, done + [field]);
      more := [field] + rest;
      assert done + more == done + [field] + rest;
    } else {
      more := [];
      assert done + more == done;
    }
  }

  // By itself: in FieldWalks the solver needed luck for this.
  lemma InThree<T>(both: seq<T>, passed: seq<T>, one: seq<T>, rest: seq<T>)
    requires both == passed + one
    ensures both + rest == passed + (one + rest)
  {}

  // What is read from `fields`, where the one with this name comes after `passed`. On its own: inside FieldWalks, the solver needed luck.
  lemma ReadWithIt<T>(
    read: seq<(string, Json)> -> Result<T, seq<Problem>>, name: string, item: Json -> Result<T, seq<Problem>>, absent: Option<T>,
    passed: seq<(string, Json)>, json: Json, rest: seq<(string, Json)>, fields: seq<(string, Json)>, value: T)
    requires ReadsOne(read, name, item, absent) && item(json) == Success(value)
    requires forall i | 0 <= i < |passed| :: passed[i].0 != name
    requires fields == passed + ([(name, json)] + rest)
    ensures read(fields) == Success(value)
  {
    GetAfter(passed, [(name, json)] + rest, name);
    assert Get(fields, name) == Get([(name, json)] + rest, name) == Some(json);
    assert read(fields).ToOption() == item(json).ToOption() == Some(value);
  }

  lemma {:isolate_assertions} FieldWalks<T>(
    inner: Bytes.Scanner<T>, item: Json -> Result<T, seq<Problem>>, name: string, length: uint32, absent: Option<T>,
    walk: FieldsWalker<T>, property: Property, read: seq<(string, Json)> -> Result<T, seq<Problem>>)
    requires Faithful(inner, item) && property.name == name && length as nat == |name| && ReadsOne(read, name, item, absent)
    requires forall s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32 ::
               walk(s, names, open, c, depth) == WalkField(inner, name, length, absent, s, names, open, c, depth)
    ensures Walks(walk, [property], read)
  {
    reveal Faithful(), Walks();
    var properties := [property];
    forall s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>
      | && Consumed(s, open, c, depth, done) && NotNamed(done, properties) && DistinctNames(properties) && Covers(names, properties)
        && walk(s, names, open, c, depth).Yes?
      ensures exists more: seq<(string, Json)> :: WalkedOver(walk(s, names, open, c, depth), s, names, open, c, depth, done, properties, read, more)
    {
      var r := walk(s, names, open, c, depth);
      var v := Bytes.FieldValueAt(s.bytes, s.n, open, c, name, length);
      assert forall i | 0 <= i < |done| :: done[i].0 != properties[0].name;
      assert Bytes.IsKnown(properties[0].name, names);
      // the fields that the schema does not know, before this one
      var before: seq<(string, Json)>, at := [], c;
      if v == 0 {
        at := Bytes.UnknownsEnd(s, names, open, c, depth);
        before := UnknownsWalked(s, names, open, c, depth, done);
      }
      assert v != 0 ==> done + before == done;
      assert Consumed(s, open, at, depth, done + before);
      var passed := done + before;
      assert forall i | 0 <= i < |passed| :: passed[i].0 != name by {
        forall i | 0 <= i < |passed| ensures passed[i].0 != name {
          if i >= |done| { assert passed[i] == before[i - |done|]; }
        }
      }
      var w := if at == c then v else Bytes.FieldValueAt(s.bytes, s.n, open, at, name, length);
      if w != 0 && inner(s, w, depth).Yes? {
        var json := Bytes.Value(s, w, depth).value.0;
        FieldWalked(s, open, at, depth, passed, name, length, json, r.end);
        var more := before + [(name, json)];
        assert done + more == passed + [(name, json)];
        assert r == inner(s, w, depth) == Bytes.Spec(item, s, w, depth);
        assert item(json) == Success(r.value);
        forall rest: seq<(string, Json)> | NotNamed(rest, properties) ensures read(done + more + rest) == Success(r.value) {
          InThree(done + more, passed, [(name, json)], rest);
          ReadWithIt(read, name, item, absent, passed, json, rest, done + more + rest, r.value);
        }
        assert OwnOrUnknown(more, properties, names) by {
          forall i | 0 <= i < |more| ensures IsProperty(more[i].0, properties) || !Bytes.IsKnown(more[i].0, names) {
            if i == |before| { assert more[i].0 == properties[0].name; }
          }
        }
        assert WalkedOver(r, s, names, open, c, depth, done, properties, read, more);
      } else {
        assert r == Bytes.Yes(absent.value, at);
        forall rest: seq<(string, Json)> | NotNamed(rest, properties) ensures read(done + before + rest) == Success(r.value) {
          assert forall i | 0 <= i < |rest| :: rest[i].0 != properties[0].name;
          assert done + before + rest == passed + rest;
          GetAfter(passed, rest, name);
          GetAfter(rest, [], name);
          assert rest + [] == rest;
        }
        assert WalkedOver(r, s, names, open, c, depth, done, properties, read, before);
      }
    }
  }

  // The fields of both, one after the other.
  function WalkBoth<A, B>(
    a: FieldsWalker<A>, b: FieldsWalker<B>, s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32)
    : Bytes.Scanned<(A, B)>
  {
    match a(s, names, open, c, depth)
    case No => Bytes.No
    case Yes(x, next) =>
      match b(s, names, open, next, depth)
      case No => Bytes.No
      case Yes(y, end) => Bytes.Yes((x, y), end)
  }

  lemma NamesApart(a: seq<Property>, b: seq<Property>)
    requires DistinctNames(a + b)
    ensures DistinctNames(a) && DistinctNames(b)
    ensures forall i, j | 0 <= i < |a| && 0 <= j < |b| :: a[i].name != b[j].name
  {
    var all := a + b;
    forall i, j | 0 <= i < j < |a| ensures a[i].name != a[j].name { assert all[i] == a[i] && all[j] == a[j]; }
    forall i, j | 0 <= i < j < |b| ensures b[i].name != b[j].name { assert all[|a| + i] == b[i] && all[|a| + j] == b[j]; }
    forall i, j | 0 <= i < |a| && 0 <= j < |b| ensures a[i].name != b[j].name { assert all[i] == a[i] && all[|a| + j] == b[j]; }
  }

  lemma NotNamedInBoth(fields: seq<(string, Json)>, a: seq<Property>, b: seq<Property>)
    requires NotNamed(fields, a + b)
    ensures NotNamed(fields, a) && NotNamed(fields, b)
  {
    var all := a + b;
    forall i, j | 0 <= i < |fields| && 0 <= j < |a| ensures fields[i].0 != a[j].name { assert all[j] == a[j]; }
    forall i, j | 0 <= i < |fields| && 0 <= j < |b| ensures fields[i].0 != b[j].name { assert all[|a| + j] == b[j]; }
  }

  lemma CoversBoth(names: Bytes.Names, a: seq<Property>, b: seq<Property>)
    requires Covers(names, a + b)
    ensures Covers(names, a) && Covers(names, b)
  {
    var all := a + b;
    forall j | 0 <= j < |a| ensures Bytes.IsKnown(a[j].name, names) { assert all[j] == a[j]; }
    forall j | 0 <= j < |b| ensures Bytes.IsKnown(b[j].name, names) { assert all[|a| + j] == b[j]; }
  }

  // Fields of some properties, and fields that the schema does not know, have none of the names of other properties.
  lemma NamedElsewhere(fields: seq<(string, Json)>, a: seq<Property>, b: seq<Property>, names: Bytes.Names)
    requires OwnOrUnknown(fields, a, names) && Covers(names, b) && forall i, j | 0 <= i < |a| && 0 <= j < |b| :: a[i].name != b[j].name
    ensures NotNamed(fields, b)
  {
    forall i, j | 0 <= i < |fields| && 0 <= j < |b| ensures fields[i].0 != b[j].name {
      assert Bytes.IsKnown(b[j].name, names);
    }
  }

  lemma NotNamedTogether(x: seq<(string, Json)>, y: seq<(string, Json)>, properties: seq<Property>)
    requires NotNamed(x, properties) && NotNamed(y, properties)
    ensures NotNamed(x + y, properties)
  {}

  lemma OwnOrUnknownInBoth(x: seq<(string, Json)>, y: seq<(string, Json)>, a: seq<Property>, b: seq<Property>, names: Bytes.Names)
    requires OwnOrUnknown(x, a, names) && OwnOrUnknown(y, b, names)
    ensures OwnOrUnknown(x + y, a + b, names)
  {
    var all := a + b;
    forall i | 0 <= i < |x + y| ensures IsProperty((x + y)[i].0, all) || !Bytes.IsKnown((x + y)[i].0, names) {
      if i < |x| {
        if IsProperty(x[i].0, a) {
          var j :| 0 <= j < |a| && x[i].0 == a[j].name;
          assert all[j] == a[j];
        }
      } else {
        if IsProperty(y[i - |x|].0, b) {
          var j :| 0 <= j < |b| && y[i - |x|].0 == b[j].name;
          assert all[|a| + j] == b[j];
        }
      }
    }
  }

  lemma {:isolate_assertions} BothWalks<A, B>(
    a: Fields<A>, b: Fields<B>, read: seq<(string, Json)> -> Result<(A, B), seq<Problem>>, walk: FieldsWalker<(A, B)>)
    requires a.walk.Some? && b.walk.Some?
    requires forall s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32 ::
               walk(s, names, open, c, depth) == WalkBoth(a.walk.value, b.walk.value, s, names, open, c, depth)
    requires forall fields: seq<(string, Json)> :: read(fields) == ReadBoth(a.read(fields), b.read(fields))
    ensures Walks(walk, a.properties + b.properties, read)
  {
    reveal Walks();
    var all := a.properties + b.properties;
    forall s: Bytes.Source, names: Bytes.Names, open: uint32, c: uint32, depth: uint32, done: seq<(string, Json)>
      | && Consumed(s, open, c, depth, done) && NotNamed(done, all) && DistinctNames(all) && Covers(names, all)
        && walk(s, names, open, c, depth).Yes?
      ensures exists more: seq<(string, Json)> :: WalkedOver(walk(s, names, open, c, depth), s, names, open, c, depth, done, all, read, more)
    {
      var r := walk(s, names, open, c, depth);
      NamesApart(a.properties, b.properties);
      NamesBackwards(a.properties, b.properties);
      NotNamedInBoth(done, a.properties, b.properties);
      CoversBoth(names, a.properties, b.properties);
      var first := a.walk.value(s, names, open, c, depth);
      var x :| WalkedOver(first, s, names, open, c, depth, done, a.properties, a.read, x);
      NamedElsewhere(x, a.properties, b.properties, names);
      NotNamedTogether(done, x, b.properties);
      var second := b.walk.value(s, names, open, first.end, depth);
      var y :| WalkedOver(second, s, names, open, first.end, depth, done + x, b.properties, b.read, y);
      assert done + (x + y) == done + x + y;
      OwnOrUnknownInBoth(x, y, a.properties, b.properties, names);
      forall rest: seq<(string, Json)> | NotNamed(rest, all) ensures read(done + (x + y) + rest) == Success(r.value) {
        NotNamedInBoth(rest, a.properties, b.properties);
        NamedElsewhere(y, b.properties, a.properties, names);
        NotNamedTogether(y, rest, a.properties);
        assert done + (x + y) + rest == done + x + (y + rest) == (done + x) + y + rest;
      }
      assert WalkedOver(r, s, names, open, c, depth, done, all, read, x + y);
    }
  }

  lemma NamesBackwards(a: seq<Property>, b: seq<Property>)
    requires forall i, j | 0 <= i < |a| && 0 <= j < |b| :: a[i].name != b[j].name
    ensures forall i, j | 0 <= i < |b| && 0 <= j < |a| :: b[i].name != a[j].name
  {}

  // The '}' follows the fields that were read: they are the object.
  lemma {:isolate_assertions} ObjectWalked(
    s: Bytes.Source, i: uint32, depth: uint32, fields: seq<(string, Json)>, end: uint32, close: uint32, at: nat)
    requires depth > 0 && Consumed(s, i, end, depth - 1, fields) && Utf8.Aligned(s.bytes, end as nat, Bytes.TextOf(s), at)
    requires end <= close < s.n && s.bytes[close] == 0x7D
    requires Utf8.Aligned(s.bytes, close as nat, Bytes.TextOf(s), SkipSpace(Bytes.TextOf(s), at))
    ensures Bytes.Value(s, i, depth) == Some((Json.Object(fields), close + 1))
  {
    reveal Consumed();
    var text := Bytes.TextOf(s);
    var k := Utf8.CharAt(s.bytes, i as nat, text).value;
    Utf8.AlignedIs(s.bytes, end as nat, text, at);
    var mark := SkipSpace(text, at);
    Utf8.Peek(s.bytes, close as nat, text, mark);
    if fields == [] {
      Bytes.EmptyObjectIs(text, k, depth as nat, mark);
    } else {
      var first := SkipSpace(text, k + 1);
      var firstEnd := FieldAt(text, first, depth as nat - 1).value.1;
      Bytes.LastFieldIs(text, at, depth as nat - 1, fields, mark);
      Bytes.ObjectIs(text, k, depth as nat, first, fields[0], firstEnd, fields, mark + 1);
    }
    Bytes.ValueIs(s, i, depth, k, Json.Object(fields), mark + 1, close + 1);
  }

  // The names of some properties with their lengths, when no two of them are the same.
  function NamesOf(properties: seq<Property>): (r: Option<Bytes.Names>)
    ensures r.Some? ==> DistinctNames(properties) && Covers(r.value, properties)
  {
    if NamesDiffer(properties) then
      var names: Bytes.Names := seq(|properties|, j requires 0 <= j < |properties| => (properties[j].name, |properties[j].name| as uint32));
      assert Covers(names, properties) by {
        forall j | 0 <= j < |properties| ensures Bytes.IsKnown(properties[j].name, names) { assert names[j].0 == properties[j].name; }
      }
      Some(names)
    else None
  }

  // Whether no two properties have the same name, and no name is too long to count.
  predicate NamesDiffer(properties: seq<Property>) {
    DistinctNames(properties) && forall j | 0 <= j < |properties| :: |properties[j].name| <= Buffers.Most
  } by method {
    for j := 0 to |properties|
      invariant forall a, b | 0 <= a < b < j :: properties[a].name != properties[b].name
      invariant forall a | 0 <= a < j :: |properties[a].name| <= Buffers.Most
    {
      if |properties[j].name| > Buffers.Most { return false; }
      for m := 0 to j
        invariant forall a | 0 <= a < m :: properties[a].name != properties[j].name
      {
        if properties[m].name == properties[j].name { return false; }
      }
    }
    return true;
  }

  // What a walker read from the '{' on, when it read something.
  lemma WalkedFromStart<T>(
    walk: FieldsWalker<T>, properties: seq<Property>, read: seq<(string, Json)> -> Result<T, seq<Problem>>,
    s: Bytes.Source, names: Bytes.Names, open: uint32, depth: uint32) returns (fields: seq<(string, Json)>)
    requires Walks(walk, properties, read) && DistinctNames(properties) && Covers(names, properties)
    requires open < s.n && s.bytes[open] == 0x7B && walk(s, names, open, open + 1, depth).Yes?
    ensures open < walk(s, names, open, open + 1, depth).end && Consumed(s, open, walk(s, names, open, open + 1, depth).end, depth, fields)
    ensures forall rest: seq<(string, Json)> | NotNamed(rest, properties) ::
              read(fields + rest) == Success(walk(s, names, open, open + 1, depth).value)
  {
    NothingConsumed(s, open, depth);
    reveal Walks();
    var done: seq<(string, Json)> := [];
    assert NotNamed(done, properties);
    fields :| WalkedOver(walk(s, names, open, open + 1, depth), s, names, open, open + 1, depth, done, properties, read, fields);
    assert done + fields == fields;
    forall rest: seq<(string, Json)> | NotNamed(rest, properties)
      ensures read(fields + rest) == Success(walk(s, names, open, open + 1, depth).value)
    {
      assert done + fields + rest == fields + rest;
    }
  }

  // The fields that a walker read, fields that the schema does not know and the '}': that is the object, and its value
  // is what the walker made, with `make`.
  lemma ObjectScanned<A, T>(
    s: Bytes.Source, i: uint32, depth: uint32, fields: seq<(string, Json)>, others: seq<(string, Json)>, value: A,
    end: uint32, close: uint32, at: nat, names: Bytes.Names, properties: seq<Property>,
    readFields: seq<(string, Json)> -> Result<A, seq<Problem>>, make: A -> T, read: Json -> Result<T, seq<Problem>>)
    requires depth > 0 && Consumed(s, i, end, depth - 1, fields + others) && Utf8.Aligned(s.bytes, end as nat, Bytes.TextOf(s), at)
    requires end <= close < s.n && s.bytes[close] == 0x7D
    requires Utf8.Aligned(s.bytes, close as nat, Bytes.TextOf(s), SkipSpace(Bytes.TextOf(s), at))
    requires Unknown(others, names) && Covers(names, properties)
    requires forall rest: seq<(string, Json)> | NotNamed(rest, properties) :: readFields(fields + rest) == Success(value)
    requires forall json: Json :: read(json) == ReadObject(json, readFields, make)
    ensures Bytes.Spec(read, s, i, depth) == Bytes.Yes(make(value), close + 1)
  {
    assert NotNamed(others, properties) by {
      forall a, b | 0 <= a < |others| && 0 <= b < |properties| ensures others[a].0 != properties[b].name {
        assert Bytes.IsKnown(properties[b].name, names);
      }
    }
    ObjectWalked(s, i, depth, fields + others, end, close, at);
  }

  // An object: its fields in the order of its schema, then fields that the schema does not know, then the '}'; or else
  // by way of its tree.
  function ScanObject<A, T>(
    walk: FieldsWalker<A>, names: Bytes.Names, ghost properties: seq<Property>,
    ghost readFields: seq<(string, Json)> -> Result<A, seq<Problem>>,
    make: A -> T, read: Json -> Result<T, seq<Problem>>, s: Bytes.Source, i: uint32, depth: uint32): Bytes.Scanned<T>
    requires Walks(walk, properties, readFields) && DistinctNames(properties) && Covers(names, properties)
    requires forall json: Json :: read(json) == ReadObject(json, readFields, make)
  {
    Bytes.Spec(read, s, i, depth)
  } by method {
    if i < s.n && s.bytes[i] == 0x7B && depth > 0 {
      var r := walk(s, names, i, i + 1, depth - 1);
      if r.Yes? {
        ghost var fields := WalkedFromStart(walk, properties, readFields, s, names, i, depth - 1);
        ghost var others: seq<(string, Json)> := [];
        var end := r.end;
        if end < s.n && s.bytes[end] == 0x7D {
          assert fields + others == fields;
        } else {
          end := Bytes.UnknownsEnd(s, names, i, r.end, depth - 1);
          if end == 0 { return Bytes.ScanTree(read, s, i, depth); }
          others := UnknownsWalked(s, names, i, r.end, depth - 1, fields);
        }
        ghost var at := ConsumedAt(s, i, end, depth - 1, fields + others);
        var close := Bytes.AfterSpace(s.bytes, s.n, end, Bytes.TextOf(s), at);
        if close < s.n && s.bytes[close] == 0x7D {
          ObjectScanned(s, i, depth, fields, others, r.value, end, close, at, names, properties, readFields, make, read);
          return Bytes.Yes(make(r.value), close + 1);
        }
      }
    }
    return Bytes.ScanTree(read, s, i, depth);
  }

  // ---------------------------------------------------------------- JSON Schema

  // The shape as JSON Schema (draft 2020-12, as OpenAPI 3.1 uses). An object is a reference to
  // `prefix` + its name; Definitions has the objects themselves.
  function Document(shape: Shape, prefix: string): Json {
    match shape
    case AnyShape => Json.Object([])
    case BoolShape => OfType("boolean", [])
    case IntShape(minimum, maximum) =>
      OfType("integer", (if minimum.Some? then [("minimum", OfInt(minimum.value))] else [])
                        + (if maximum.Some? then [("maximum", OfInt(maximum.value))] else []))
    // In words: with multipleOf, most programs that check JSON refuse 0.07 and 19.99. They count in binary fractions.
    case DecimalShape(places) =>
      if places == 0 then OfType("integer", [])
      else OfType("number", [(Description, String("at most " + Format.Nat(places) + (if places == 1 then " decimal" else " decimals")))])
    case StringShape(minLength, maxLength, format) =>
      OfType("string", (if minLength > 0 then [("minLength", OfInt(minLength))] else [])
                       + (if maxLength.Some? then [("maxLength", OfInt(maxLength.value))] else [])
                       + (if format != "" then [("format", String(format))] else []))
    case ChoiceShape(names) => OfType("string", [("enum", StringArray(names))])
    case ListShape(item, maxItems) =>
      OfType("array", [("items", Document(item, prefix))]
                      + (if maxItems.Some? then [("maxItems", OfInt(maxItems.value))] else []))
    case OptionShape(inner) => Json.Object([("anyOf", Array([Document(inner, prefix), OfType("null", [])]))])
    case ObjectShape(name, _) => Json.Object([("$ref", String(prefix + name))])
    case UnionShape(name, _, _) => Json.Object([("$ref", String(prefix + name))])
  }

  function OfType(name: string, more: seq<(string, Json)>): Json {
    Json.Object([("type", String(name))] + more)
  }

  function StringArray(texts: seq<string>): Json {
    Array(seq(|texts|, i requires 0 <= i < |texts| => String(texts[i])))
  }

  function DocumentProperty(property: Property, prefix: string): (string, Json) {
    var shape := Document(property.shape, prefix);
    // In draft 2020-12 these can stand next to a $ref.
    var more := if property.absent.Some? then [("default", property.absent.value)] else [];
    (property.name, if shape.Object? then Json.Object(Described(shape.fields, property.description) + more) else shape)
  }

  const Description := "description"

  // With this description. What the shape says about itself stays, in brackets.
  function Described(fields: seq<(string, Json)>, text: string): seq<(string, Json)> {
    if text == "" then fields
    else match Get(fields, Description)
         case Some(String(own)) =>
           seq(|fields|, i requires 0 <= i < |fields| => if fields[i].0 == Description then (Description, String(text + " (" + own + ")")) else fields[i])
         case _ => fields + [(Description, String(text))]
  }

  function RequiredNames(properties: seq<Property>): seq<string> {
    if |properties| == 0 then []
    else (if properties[0].required then [properties[0].name] else []) + RequiredNames(properties[1..])
  }

  // Every named object inside the shape, itself included, once: the first one with a name wins.
  function Definitions(shape: Shape, prefix: string, done: seq<(string, Json)> := []): (r: seq<(string, Json)>)
    decreases shape, 1
  {
    match shape
    case ListShape(item, _) => Definitions(item, prefix, done)
    case OptionShape(inner) => Definitions(inner, prefix, done)
    case ObjectShape(name, properties) =>
      if Get(done, name).Some? then done
      else
        PropertyDefinitions(shape, 0, prefix, done + [(name, ObjectDefinition(properties, prefix))])
    case UnionShape(name, tag, cases) =>
      if Get(done, name).Some? then done
      else
        var definition := Json.Object([("oneOf", Array(
          seq(|cases|, i requires 0 <= i < |cases| => CaseDefinition(tag, cases[i], prefix))))]);
        CaseDefinitions(shape, 0, 0, prefix, done + [(name, definition)])
    case _ => done
  }

  function ObjectDefinition(properties: seq<Property>, prefix: string): Json {
    var required := RequiredNames(properties);
    OfType("object",
      [("properties", Json.Object(seq(|properties|, i requires 0 <= i < |properties| =>
                                        DocumentProperty(properties[i], prefix))))]
      + (if required == [] then [] else [("required", StringArray(required))]))
  }

  function CaseDefinition(tag: string, one: CaseShape, prefix: string): Json {
    var definition := ObjectDefinition([Property(tag, ChoiceShape([one.name]), true, "")] + one.properties, prefix);
    if one.description == "" || !definition.Object? then definition
    else Json.Object(definition.fields + [("description", String(one.description))])
  }

  // From the j-th property of the i-th case on.
  function CaseDefinitions(shape: Shape, i: nat, j: nat, prefix: string, done: seq<(string, Json)>): seq<(string, Json)>
    requires shape.UnionShape? && i <= |shape.cases| && (i < |shape.cases| ==> j <= |shape.cases[i].properties|)
    decreases shape, 0, |shape.cases| - i, if i < |shape.cases| then |shape.cases[i].properties| - j else 0
  {
    if i == |shape.cases| then done
    else if j == |shape.cases[i].properties| then CaseDefinitions(shape, i + 1, 0, prefix, done)
    else CaseDefinitions(shape, i, j + 1, prefix, Definitions(shape.cases[i].properties[j].shape, prefix, done))
  }

  function PropertyDefinitions(shape: Shape, i: nat, prefix: string, done: seq<(string, Json)>): seq<(string, Json)>
    requires shape.ObjectShape? && i <= |shape.properties|
    decreases shape, 0, |shape.properties| - i
  {
    if i == |shape.properties| then done
    else PropertyDefinitions(shape, i + 1, prefix, Definitions(shape.properties[i].shape, prefix, done))
  }

  // ---------------------------------------------------------------- lemmas

  lemma SimpleSchemasAreCorrect()
    ensures Correct(Bools()) && Correct(Ints()) && Correct(Nats()) && Correct(Strings()) && Correct(Anything())
  {}

  lemma OfCodecIsCorrect<T(!new)>(shape: Shape, codec: Codec<T>)
    requires Values.Correct(codec)
    ensures Correct(OfCodec(shape, codec))
  {}

  lemma DecimalsAreCorrect(places: nat)
    ensures Correct(Decimals(places))
  {
    Values.DecimalsAreCorrect(places);
  }

  lemma BetweenIsCorrect(low: int, high: int, shortest: nat, longest: nat)
    ensures Correct(IntsBetween(low, high)) && Correct(StringsBetween(shortest, longest))
  {}

  lemma NatsBetweenIsCorrect(low: nat, high: nat)
    ensures Correct(NatsBetween(low, high))
  {}

  lemma PositivesIsCorrect(most: Positive)
    ensures Correct(Positives(most))
  {}

  lemma TimesIsCorrect()
    ensures Correct(Times())
  {
    forall t: int | Date.HasUsualYear(t) ensures ReadTime(String(Date.FormatUnix(t))) == Success(t) {
      Date.ParseFormatUnix(t);
    }
  }

  // Different names for different values.
  ghost predicate DistinctOptions<T>(options: seq<(string, T)>) {
    forall i, j | 0 <= i < j < |options| :: options[i].0 != options[j].0
  }

  lemma NamedOfNameOf<T>(options: seq<(string, T)>, x: T)
    requires DistinctOptions(options) && exists option <- options :: option.1 == x
    ensures Named(options, NameOf(options, x)) == Some(x)
    ensures exists option <- options :: option.0 == NameOf(options, x)
  {
    if options[0].1 != x {
      var i :| 0 <= i < |options| && options[i].1 == x;
      assert options[1..][i - 1].1 == x;
      assert DistinctOptions(options[1..]) by {
        forall i, j | 0 <= i < j < |options[1..]| ensures options[1..][i].0 != options[1..][j].0 {
          assert options[i + 1].0 != options[j + 1].0;
        }
      }
      NamedOfNameOf(options[1..], x);
      var j :| 0 <= j < |options[1..]| && options[1..][j].0 == NameOf(options[1..], x);
      assert options[0].0 != options[j + 1].0;
    }
  }

  lemma ChoiceIsCorrect<T(!new)>(options: seq<(string, T)>)
    requires DistinctOptions(options)
    ensures Correct(Choice(options))
  {
    forall x: T | exists option <- options :: option.1 == x
      ensures Named(options, NameOf(options, x)) == Some(x)
    {
      NamedOfNameOf(options, x);
    }
  }

  lemma ReadItemsOfWrite<T(!new)>(schema: Schema<T>, xs: seq<T>, i: nat)
    requires Correct(schema) && i <= |xs| && forall x <- xs :: schema.holds(x)
    ensures ReadItems(EncodeItems(xs, schema.write).items, schema.read, i, xs[..i], []) == Success(xs)
    decreases |xs| - i
  {
    if i == |xs| {
      assert xs[..i] == xs;
    } else {
      var items := EncodeItems(xs, schema.write).items;
      assert schema.read(items[i]) == Success(xs[i]);
      assert xs[..i] + [xs[i]] == xs[..i + 1];
      ReadItemsOfWrite(schema, xs, i + 1);
    }
  }

  lemma ReadItemsHold<T(!new)>(schema: Schema<T>, items: seq<Json>, i: nat, done: seq<T>, problems: seq<Problem>)
    requires Correct(schema) && i <= |items| && |done| <= i && forall x <- done :: schema.holds(x)
    ensures var r := ReadItems(items, schema.read, i, done, problems);
            r.Success? ==> |r.value| <= |items| && forall x <- r.value :: schema.holds(x)
    decreases |items| - i
  {
    if i < |items| {
      match schema.read(items[i])
      case Success(x) => ReadItemsHold(schema, items, i + 1, done + [x], problems);
      case Failure(more) =>
        ReadItemsHold(schema, items, i + 1, done, problems + Refused(Inside(Index(i), more), Index(i)));
    }
  }

  lemma ListOfIsCorrect<T(!new)>(schema: Schema<T>, maxItems: Option<nat>)
    requires Correct(schema)
    ensures Correct(ListOf(schema, maxItems))
  {
    var list := ListOf(schema, maxItems);
    forall xs: seq<T> | list.holds(xs) ensures list.read(list.write(xs)) == Success(xs) {
      ReadItemsOfWrite(schema, xs, 0);
      assert xs[..0] == [];
    }
    forall json: Json | list.read(json).Success? ensures list.holds(list.read(json).value) {
      ReadItemsHold(schema, json.items, 0, [], []);
    }
  }

  // Needs a schema that never writes null.
  lemma OptionOfIsCorrect<T(!new)>(schema: Schema<T>)
    requires Correct(schema) && forall x: T :: !schema.write(x).Null?
    ensures Correct(OptionOf(schema))
  {}

  lemma WhereIsCorrect<T(!new)>(schema: Schema<T>, rule: T -> bool, description: string)
    requires Correct(schema)
    ensures Correct(Where(schema, rule, description))
  {}

  lemma AsIsCorrect<A(!new), T(!new)>(schema: Schema<A>, make: A -> T, split: T -> A)
    requires Correct(schema)
    requires forall x: T :: make(split(x)) == x
    requires forall a: A :: split(make(a)) == a
    ensures Correct(As(schema, make, split))
  {}

  // What was made can be taken apart again: that is all it takes.
  lemma RefinedIsCorrect<A(!new), T(!new)>(schema: Schema<A>, parse: A -> Option<T>, split: T -> A, description: string)
    requires Correct(schema)
    requires forall a: A :: parse(a).Some? ==> split(parse(a).value) == a
    ensures Correct(Refined(schema, parse, split, description))
  {}

  lemma OneIsCorrect<T(!new)>(name: string, schema: Schema<T>, absent: Option<T>, description: string)
    requires Correct(schema) && (absent.Some? ==> schema.holds(absent.value))
    ensures CorrectFields(One(name, schema, absent, description))
  {
    var f := One(name, schema, absent, description);
    forall x: T, fields: seq<(string, Json)> | f.holds(x) && Agree(f.write(x), fields)
      ensures f.read(fields) == Success(x)
    {
      assert f.write(x)[0] == (name, Some(schema.write(x)));
      assert Get(fields, name) == Some(schema.write(x));
    }
  }

  lemma EditableIsCorrect<T(!new)>(name: string, schema: Schema<T>, description: string)
    requires Correct(schema) && forall x: T :: !schema.write(x).Null?
    ensures CorrectFields(OneEdit(name, schema, description))
  {
    var f := OneEdit(name, schema, description);
    forall x: Edit<T>, fields: seq<(string, Json)> | f.holds(x) && Agree(f.write(x), fields)
      ensures f.read(fields) == Success(x)
    {
      assert f.write(x)[0] == (name, WriteEdit(x, schema.write));
      assert Get(fields, name) == WriteEdit(x, schema.write);
    }
    forall fields: seq<(string, Json)> | f.read(fields).Success? ensures f.holds(f.read(fields).value) {
      assert f.read(fields) == ReadEdit(fields, name, schema.read);
    }
  }

  lemma BothWrite<A(!new), B(!new)>(a: Fields<A>, b: Fields<B>, x: (A, B))
    requires CorrectFields(a) && CorrectFields(b)
    ensures var f := Both(a, b);
            |f.write(x)| == |f.properties| && forall i | 0 <= i < |f.properties| :: f.write(x)[i].0 == f.properties[i].name
  {
    var f, first, second := Both(a, b), a.write(x.0), b.write(x.1);
    var n := |a.properties|;
    assert |first| == n && |second| == |b.properties|;
    forall i | 0 <= i < |f.properties| ensures f.write(x)[i].0 == f.properties[i].name {
      if i < n {
        assert first[i].0 == a.properties[i].name;
      } else {
        assert second[i - n].0 == b.properties[i - n].name;
      }
    }
  }

  lemma BothRead<A(!new), B(!new)>(a: Fields<A>, b: Fields<B>, x: (A, B), fields: seq<(string, Json)>)
    requires CorrectFields(a) && CorrectFields(b)
    requires Both(a, b).holds(x) && Agree(Both(a, b).write(x), fields)
    ensures Both(a, b).read(fields) == Success(x)
  {
    var all, first, second := Both(a, b).write(x), a.write(x.0), b.write(x.1);
    assert all == first + second;
    forall i | 0 <= i < |first| ensures Get(fields, first[i].0) == first[i].1 {
      assert all[i] == first[i];
    }
    forall i | 0 <= i < |second| ensures Get(fields, second[i].0) == second[i].1 {
      assert all[|first| + i] == second[i];
    }
    assert a.read(fields) == Success(x.0) && b.read(fields) == Success(x.1);
  }

  lemma BothHold<A(!new), B(!new)>(a: Fields<A>, b: Fields<B>, fields: seq<(string, Json)>)
    requires CorrectFields(a) && CorrectFields(b) && Both(a, b).read(fields).Success?
    ensures Both(a, b).holds(Both(a, b).read(fields).value)
  {
    assert a.read(fields).Success? && b.read(fields).Success?;
  }

  lemma BothIsCorrect<A(!new), B(!new)>(a: Fields<A>, b: Fields<B>)
    requires CorrectFields(a) && CorrectFields(b)
    ensures CorrectFields(Both(a, b))
  {
    var f := Both(a, b);
    forall x: (A, B) ensures |f.write(x)| == |f.properties|
                     ensures forall i | 0 <= i < |f.properties| :: f.write(x)[i].0 == f.properties[i].name {
      BothWrite(a, b, x);
    }
    forall x: (A, B), fields: seq<(string, Json)> | f.holds(x) && Agree(f.write(x), fields)
      ensures f.read(fields) == Success(x)
    {
      BothRead(a, b, x, fields);
    }
    forall fields: seq<(string, Json)> | f.read(fields).Success? ensures f.holds(f.read(fields).value) {
      BothHold(a, b, fields);
    }
  }

  ghost predicate DistinctNames(properties: seq<Property>) {
    forall i, j | 0 <= i < j < |properties| :: properties[i].name != properties[j].name
  }

  lemma GetOfPresent(written: seq<(string, Option<Json>)>, i: nat)
    requires i < |written| && forall i, j | 0 <= i < j < |written| :: written[i].0 != written[j].0
    ensures Get(Present(written), written[i].0) == written[i].1
  {
    if i > 0 {
      GetOfPresent(written[1..], i - 1);
      assert Present(written)[|Present(written)| - |Present(written[1..])|..] == Present(written[1..]);
    } else {
      NothingPresent(written[1..], written[0].0);
    }
  }

  lemma NothingPresent(written: seq<(string, Option<Json>)>, name: string)
    requires forall i | 0 <= i < |written| :: written[i].0 != name
    ensures Get(Present(written), name) == None
  {
    if |written| > 0 {
      NothingPresent(written[1..], name);
    }
  }

  // The conditions for an object of your own: correct fields with different names, and a `make` and a
  // `split` that undo each other.
  lemma ObjectIsCorrect<A(!new), T(!new)>(name: string, f: Fields<A>, make: A -> T, split: T -> A)
    requires CorrectFields(f) && DistinctNames(f.properties)
    requires forall x: T :: make(split(x)) == x
    requires forall a: A :: split(make(a)) == a
    ensures Correct(Object(name, f, make, split))
  {
    var whole := Object(name, f, make, split);
    forall x: T | whole.holds(x) ensures whole.read(whole.write(x)) == Success(x) {
      var fields := f.write(split(x));
      assert forall i | 0 <= i < |fields| :: fields[i].0 == f.properties[i].name;
      forall i | 0 <= i < |fields| ensures Get(Present(fields), fields[i].0) == fields[i].1 {
        GetOfPresent(fields, i);
      }
      assert Agree(fields, Present(fields));
    }
    forall json: Json ensures whole.read(json).Success? ==> whole.holds(whole.read(json).value) {
      if !json.Object? {
        assert whole.read(json) == Fails(NotOfKind(ObjectKind));
      } else if whole.read(json).Success? {
        var a := f.read(json.fields).value;
        assert whole.read(json) == Success(make(a)) && split(make(a)) == a;
      }
    }
  }

  // Object1IsCorrect to Object10IsCorrect: for your own object, one call.

  lemma Object1IsCorrect<A(!new), T(!new)>(
    name: string, a: Field<T, A>,
    make: (A) -> T)
    requires CorrectFields(a.fields)
    requires DistinctNames(a.fields.properties)
    requires forall t: T :: make(a.from(t)) == t
    requires forall a_: A :: var made := make(a_); a.from(made) == a_
    ensures Correct(Object1(name, a, make))
  {
    assert a.fields.properties == a.fields.properties;
    ObjectIsCorrect(name, a.fields, make, a.from);
  }

  lemma Object2IsCorrect<A(!new), B(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>,
    make: (A, B) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t)) == t
    requires forall a_: A, b_: B :: var made := make(a_, b_); a.from(made) == a_ && b.from(made) == b_
    ensures Correct(Object2(name, a, b, make))
  {
    BothIsCorrect(a.fields, b.fields);
    forall t: T ensures Make2(make)(Split2(a.from, b.from)(t)) == t {
      assert make(a.from(t), b.from(t)) == t;
    }
    forall x: (A, B) ensures Split2(a.from, b.from)(Make2(make)(x)) == x {
      var made := make(x.0, x.1);
      assert a.from(made) == x.0 && b.from(made) == x.1;
    }
    assert Both(a.fields, b.fields).properties == a.fields.properties + b.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, b.fields), Make2(make), Split2(a.from, b.from));
  }

  lemma Object3IsCorrect<A(!new), B(!new), C(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>,
    make: (A, B, C) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t)) == t
    requires forall a_: A, b_: B, c_: C :: var made := make(a_, b_, c_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_
    ensures Correct(Object3(name, a, b, c, make))
  {
    BothIsCorrect(b.fields, c.fields);
    BothIsCorrect(a.fields, Both(b.fields, c.fields));
    forall t: T ensures Make3(make)(Split3(a.from, b.from, c.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t)) == t;
    }
    forall x: (A, (B, C)) ensures Split3(a.from, b.from, c.from)(Make3(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1;
    }
    assert Both(a.fields, Both(b.fields, c.fields)).properties == a.fields.properties + b.fields.properties + c.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, c.fields)), Make3(make), Split3(a.from, b.from, c.from));
  }

  lemma Object4IsCorrect<A(!new), B(!new), C(!new), D(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>,
    make: (A, B, C, D) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D :: var made := make(a_, b_, c_, d_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_
    ensures Correct(Object4(name, a, b, c, d, make))
  {
    BothIsCorrect(c.fields, d.fields);
    BothIsCorrect(b.fields, Both(c.fields, d.fields));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, d.fields)));
    forall t: T ensures Make4(make)(Split4(a.from, b.from, c.from, d.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t)) == t;
    }
    forall x: (A, (B, (C, D))) ensures Split4(a.from, b.from, c.from, d.from)(Make4(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, d.fields))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, d.fields))), Make4(make), Split4(a.from, b.from, c.from, d.from));
  }

  lemma Object5IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>,
    make: (A, B, C, D, E) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E :: var made := make(a_, b_, c_, d_, e_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_
    ensures Correct(Object5(name, a, b, c, d, e, make))
  {
    BothIsCorrect(d.fields, e.fields);
    BothIsCorrect(c.fields, Both(d.fields, e.fields));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, e.fields)));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, e.fields))));
    forall t: T ensures Make5(make)(Split5(a.from, b.from, c.from, d.from, e.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, E)))) ensures Split5(a.from, b.from, c.from, d.from, e.from)(Make5(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, e.fields)))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, e.fields)))), Make5(make), Split5(a.from, b.from, c.from, d.from, e.from));
  }

  lemma Object6IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>,
    make: (A, B, C, D, E, F) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields) && CorrectFields(f.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F :: var made := make(a_, b_, c_, d_, e_, f_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_
    ensures Correct(Object6(name, a, b, c, d, e, f, make))
  {
    BothIsCorrect(e.fields, f.fields);
    BothIsCorrect(d.fields, Both(e.fields, f.fields));
    BothIsCorrect(c.fields, Both(d.fields, Both(e.fields, f.fields)));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, f.fields))));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, f.fields)))));
    forall t: T ensures Make6(make)(Split6(a.from, b.from, c.from, d.from, e.from, f.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, (E, F))))) ensures Split6(a.from, b.from, c.from, d.from, e.from, f.from)(Make6(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, f.fields))))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, f.fields))))), Make6(make), Split6(a.from, b.from, c.from, d.from, e.from, f.from));
  }

  lemma Object7IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>,
    make: (A, B, C, D, E, F, G) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields) && CorrectFields(f.fields) && CorrectFields(g.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G :: var made := make(a_, b_, c_, d_, e_, f_, g_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_
    ensures Correct(Object7(name, a, b, c, d, e, f, g, make))
  {
    BothIsCorrect(f.fields, g.fields);
    BothIsCorrect(e.fields, Both(f.fields, g.fields));
    BothIsCorrect(d.fields, Both(e.fields, Both(f.fields, g.fields)));
    BothIsCorrect(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields))));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields)))));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields))))));
    forall t: T ensures Make7(make)(Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, G)))))) ensures Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from)(Make7(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields)))))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, g.fields)))))), Make7(make), Split7(a.from, b.from, c.from, d.from, e.from, f.from, g.from));
  }

  lemma Object8IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>,
    make: (A, B, C, D, E, F, G, H) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields) && CorrectFields(f.fields) && CorrectFields(g.fields) && CorrectFields(h.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_
    ensures Correct(Object8(name, a, b, c, d, e, f, g, h, make))
  {
    BothIsCorrect(g.fields, h.fields);
    BothIsCorrect(f.fields, Both(g.fields, h.fields));
    BothIsCorrect(e.fields, Both(f.fields, Both(g.fields, h.fields)));
    BothIsCorrect(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields))));
    BothIsCorrect(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields)))));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields))))));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields)))))));
    forall t: T ensures Make8(make)(Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, H))))))) ensures Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from)(Make8(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields))))))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, h.fields))))))), Make8(make), Split8(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from));
  }

  lemma Object9IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>, i: Field<T, I>,
    make: (A, B, C, D, E, F, G, H, I) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields) && CorrectFields(f.fields) && CorrectFields(g.fields) && CorrectFields(h.fields) && CorrectFields(i.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties + i.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t), i.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_, i_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_ && i.from(made) == i_
    ensures Correct(Object9(name, a, b, c, d, e, f, g, h, i, make))
  {
    BothIsCorrect(h.fields, i.fields);
    BothIsCorrect(g.fields, Both(h.fields, i.fields));
    BothIsCorrect(f.fields, Both(g.fields, Both(h.fields, i.fields)));
    BothIsCorrect(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields))));
    BothIsCorrect(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields)))));
    BothIsCorrect(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields))))));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields)))))));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields))))))));
    forall t: T ensures Make9(make)(Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t), i.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, I)))))))) ensures Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from)(Make9(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1.0 && i.from(made) == x.1.1.1.1.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields)))))))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties + i.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, i.fields)))))))), Make9(make), Split9(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from));
  }

  lemma Object10IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), J(!new), T(!new)>(
    name: string, a: Field<T, A>, b: Field<T, B>, c: Field<T, C>, d: Field<T, D>, e: Field<T, E>, f: Field<T, F>, g: Field<T, G>, h: Field<T, H>, i: Field<T, I>, j: Field<T, J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> T)
    requires CorrectFields(a.fields) && CorrectFields(b.fields) && CorrectFields(c.fields) && CorrectFields(d.fields) && CorrectFields(e.fields) && CorrectFields(f.fields) && CorrectFields(g.fields) && CorrectFields(h.fields) && CorrectFields(i.fields) && CorrectFields(j.fields)
    requires DistinctNames(a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties + i.fields.properties + j.fields.properties)
    requires forall t: T :: make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t), i.from(t), j.from(t)) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I, j_: J :: var made := make(a_, b_, c_, d_, e_, f_, g_, h_, i_, j_); a.from(made) == a_ && b.from(made) == b_ && c.from(made) == c_ && d.from(made) == d_ && e.from(made) == e_ && f.from(made) == f_ && g.from(made) == g_ && h.from(made) == h_ && i.from(made) == i_ && j.from(made) == j_
    ensures Correct(Object10(name, a, b, c, d, e, f, g, h, i, j, make))
  {
    BothIsCorrect(i.fields, j.fields);
    BothIsCorrect(h.fields, Both(i.fields, j.fields));
    BothIsCorrect(g.fields, Both(h.fields, Both(i.fields, j.fields)));
    BothIsCorrect(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))));
    BothIsCorrect(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields)))));
    BothIsCorrect(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))))));
    BothIsCorrect(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields)))))));
    BothIsCorrect(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))))))));
    BothIsCorrect(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields)))))))));
    forall t: T ensures Make10(make)(Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from)(t)) == t {
      assert make(a.from(t), b.from(t), c.from(t), d.from(t), e.from(t), f.from(t), g.from(t), h.from(t), i.from(t), j.from(t)) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, (I, J))))))))) ensures Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from)(Make10(make)(x)) == x {
      var made := make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1);
      assert a.from(made) == x.0 && b.from(made) == x.1.0 && c.from(made) == x.1.1.0 && d.from(made) == x.1.1.1.0 && e.from(made) == x.1.1.1.1.0 && f.from(made) == x.1.1.1.1.1.0 && g.from(made) == x.1.1.1.1.1.1.0 && h.from(made) == x.1.1.1.1.1.1.1.0 && i.from(made) == x.1.1.1.1.1.1.1.1.0 && j.from(made) == x.1.1.1.1.1.1.1.1.1;
    }
    assert Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))))))))).properties == a.fields.properties + b.fields.properties + c.fields.properties + d.fields.properties + e.fields.properties + f.fields.properties + g.fields.properties + h.fields.properties + i.fields.properties + j.fields.properties;
    ObjectIsCorrect(name, Both(a.fields, Both(b.fields, Both(c.fields, Both(d.fields, Both(e.fields, Both(f.fields, Both(g.fields, Both(h.fields, Both(i.fields, j.fields))))))))), Make10(make), Split10(a.from, b.from, c.from, d.from, e.from, f.from, g.from, h.from, i.from, j.from));
  }

  // Text that a correct schema wrote is read back as the same value.
  lemma OfTextToText<T(!new)>(schema: Schema<T>, x: T)
    requires Correct(schema) && schema.holds(x) && Fits(schema.write(x))
    ensures OfText(schema, ToText(schema, x)) == Success(x)
  {
    ParseWrite(schema.write(x));
  }

  // ---------------------------------------------------------------- lemmas: one of several objects

  lemma NoFieldsIsCorrect()
    ensures CorrectFields(NoFields())
  {
    forall x: (), fields: seq<(string, Json)> ensures NoFields().read(fields) == Success(x) { match x case () => }
  }

  // What is written with a case is read back by it, and what it reads belongs to it.
  ghost predicate CorrectCase<T(!new)>(c: Case<T>) {
    && (forall x: T | c.Has(x) :: |c.write(x)| == |c.shape.properties|)
    && (forall x: T, i | c.Has(x) && 0 <= i < |c.shape.properties| :: c.write(x)[i].0 == c.shape.properties[i].name)
    && (forall x: T, fields: seq<(string, Json)> | c.Has(x) && c.holds(x) && Agree(c.write(x), fields) ::
          c.read(fields) == Success(x))
    && (forall fields: seq<(string, Json)> | c.read(fields).Success? ::
          c.Has(c.read(fields).value) && c.holds(c.read(fields).value))
  }

  lemma CaseIsCorrect<A(!new), T(!new)>(name: string, f: Fields<A>, make: A -> T, split: T -> Option<A>, description: string)
    requires CorrectFields(f)
    requires forall x: T | split(x).Some? :: make(split(x).value) == x
    requires forall a: A :: split(make(a)) == Some(a)
    ensures CorrectCase(CaseOf(name, f, make, split, description))
  {
    var c := CaseOf(name, f, make, split, description);
    forall x: T, fields: seq<(string, Json)> | c.Has(x) && c.holds(x) && Agree(c.write(x), fields)
      ensures c.read(fields) == Success(x)
    {
      var a := split(x).value;
      assert c.write(x) == f.write(a);
      assert f.read(fields) == Success(a);
    }
    forall fields: seq<(string, Json)> | c.read(fields).Success?
      ensures c.Has(c.read(fields).value) && c.holds(c.read(fields).value)
    {
      var a := f.read(fields).value;
      assert split(make(a)) == Some(a);
    }
  }

  lemma JustNameIsCorrect<T(!new)>(name: string, value: T, Is: T -> bool, description: string)
    requires forall x: T :: Is(x) <==> x == value
    ensures CorrectCase(JustName(name, value, Is, description))
  {
    NoFieldsIsCorrect();
    var make, split := (_: ()) => value, (x: T) => if Is(x) then Some(()) else None;
    forall a: () ensures split(make(a)) == Some(a) { match a case () => }
    CaseIsCorrect(name, NoFields(), make, split, description);
    assert JustName(name, value, Is, description) == CaseOf(name, NoFields(), make, split, description);
  }

  // No value has two cases, and no two cases have the same name.
  ghost predicate Apart<T(!new)>(cases: seq<Case<T>>) {
    forall i, j | 0 <= i < j < |cases| ::
      cases[i].shape.name != cases[j].shape.name && forall x: T :: !(cases[i].Has(x) && cases[j].Has(x))
  }

  ghost predicate CorrectCases<T(!new)>(tag: string, cases: seq<Case<T>>) {
    forall c <- cases :: CorrectCase(c) && DistinctNames([Property(tag, AnyShape, true, "")] + c.shape.properties)
  }

  lemma ReadOfWriteCase<T(!new)>(tag: string, cases: seq<Case<T>>, i: nat, x: T)
    requires CorrectCases(tag, cases) && Apart(cases) && i <= |cases| && HoldsIn(cases[i..], x)
    ensures var json := WriteCase(tag, cases[i..], x);
            json.Object? && match Get(json.fields, tag)
                            case Some(String(which)) => ReadCase(tag, cases, i, which, json.fields) == Success(x)
                                                        && forall k | 0 <= k < i :: cases[k].shape.name != which
                            case _ => false
    decreases |cases| - i
  {
    var c := cases[i..][0];
    assert c == cases[i] && c in cases;
    if c.Has(x) {
      var written := c.write(x);
      var fields := [(tag, String(c.shape.name))] + Present(written);
      assert WriteCase(tag, cases[i..], x) == Json.Object(fields);
      var all := [Property(tag, AnyShape, true, "")] + c.shape.properties;
      forall k | 0 <= k < |written| ensures Get(fields, written[k].0) == written[k].1 && written[k].0 != tag {
        assert all[k + 1].name == written[k].0 && all[0].name == tag;
        forall a, b | 0 <= a < b < |written| ensures written[a].0 != written[b].0 {
          assert all[a + 1].name != all[b + 1].name;
        }
        GetOfPresent(written, k);
        assert fields[1..] == Present(written);
      }
      assert Agree(written, fields);
    } else {
      assert cases[i..][1..] == cases[i + 1..];
      ReadOfWriteCase(tag, cases, i + 1, x);
    }
  }

  lemma ReadCaseHolds<T(!new)>(tag: string, cases: seq<Case<T>>, i: nat, which: string, fields: seq<(string, Json)>)
    requires CorrectCases(tag, cases) && Apart(cases) && i <= |cases| && ReadCase(tag, cases, i, which, fields).Success?
    ensures var x := ReadCase(tag, cases, i, which, fields).value;
            HoldsIn(cases[i..], x) && exists k | i <= k < |cases| :: cases[k].Has(x)
    decreases |cases| - i
  {
    assert cases[i..][0] == cases[i] && cases[i] in cases && cases[i..][1..] == cases[i + 1..];
    if cases[i].shape.name != which { ReadCaseHolds(tag, cases, i + 1, which, fields); }
  }

  lemma UnionIsCorrect<T(!new)>(name: string, tag: string, cases: seq<Case<T>>)
    requires CorrectCases(tag, cases) && Apart(cases)
    ensures Correct(Union(name, tag, cases))
  {
    var union := Union(name, tag, cases);
    assert cases[0..] == cases;
    forall x: T | union.holds(x) ensures union.read(union.write(x)) == Success(x) { ReadOfWriteCase(tag, cases, 0, x); }
    forall json: Json | union.read(json).Success? ensures union.holds(union.read(json).value) {
      ReadCaseHolds(tag, cases, 0, Get(json.fields, tag).value.text, json.fields);
    }
  }

  // The same for many cases, without comparing each with each other: `Number` says which case a value has. One lemma can prove
  // this for each case, and all of them together are MadeOfIsCorrect. This is what derive writes.
  ghost predicate IsCase<T(!new)>(c: Case<T>, tag: string, name: string, Number: T -> nat, i: nat) {
    CorrectCase(c) && c.shape.name == name && DistinctNames([Property(tag, AnyShape, true, "")] + c.shape.properties)
    && forall x: T :: c.Has(x) <==> Number(x) == i
  }

  lemma WriteCaseIsThere<T>(tag: string, cases: seq<Case<T>>, x: T, i: nat)
    requires i < |cases| && cases[i].Has(x)
    ensures !WriteCase(tag, cases, x).Null?
  {
    if !cases[0].Has(x) {
      WriteCaseIsThere(tag, cases[1..], x, i - 1);
    }
  }

  lemma MadeOfIsCorrect<T(!new)>(name: string, tag: string, cases: seq<Case<T>>, names: seq<string>, Number: T -> nat)
    requires |names| == |cases| && forall i | 0 <= i < |cases| :: IsCase(cases[i], tag, names[i], Number, i)
    requires forall i, j | 0 <= i < j < |names| :: names[i] != names[j]
    requires forall x: T :: Number(x) < |cases|
    ensures Correct(Union(name, tag, cases)) && forall x: T :: !Union(name, tag, cases).write(x).Null?
  {
    forall x: T ensures !Union(name, tag, cases).write(x).Null? {
      assert IsCase(cases[Number(x)], tag, names[Number(x)], Number, Number(x));
      WriteCaseIsThere(tag, cases, x, Number(x));
    }
    forall i, j | 0 <= i < j < |cases|
      ensures cases[i].shape.name != cases[j].shape.name && forall x: T :: !(cases[i].Has(x) && cases[j].Has(x))
    {
      assert IsCase(cases[i], tag, names[i], Number, i) && IsCase(cases[j], tag, names[j], Number, j);
    }
    UnionIsCorrect(name, tag, cases);
  }
}
