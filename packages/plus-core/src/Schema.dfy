// Plus.Schema: one description of a datatype that reads it from JSON, writes it as JSON, checks its
// rules and documents it (JSON Schema). Pure and verified.
//
// The difference with a Json.Codec: reading reports everything that is wrong, not only the first thing,
// values can have rules (lengths, ranges), and the description is data, so an API can publish it.
module Plus.Schema {
  import opened Std.Wrappers
  import opened Values = Json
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

  // `absent` is what a missing property means, as JSON, when that is something else than null.
  datatype Property = Property(
    name: string, shape: Shape, required: bool, description: string, absent: Option<Json> := None)

  // How to write a T as JSON and read it back. `holds` are the rules: what `read` returns always follows
  // them, and what follows them is read back unchanged after `write`. That is what Correct says.
  datatype Schema<!T> = Schema(
    shape: Shape,
    ghost holds: T -> bool,
    write: T -> Json,
    read: Json -> Result<T, seq<Problem>>)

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

  function Bools(): Schema<bool> { OfCodec(BoolShape, Values.Bools()) }

  function Ints(): Schema<int> { OfCodec(IntShape(None, None), Values.Ints()) }

  // Any JSON at all.
  function Anything(): Schema<Json> {
    Schema(AnyShape, _ => true, (json: Json) => json, (json: Json) => Success(json))
  }

  function CheckRange(n: int, low: int, high: int): Result<int, seq<Problem>> {
    if n < low then Fails(TooSmall(low)) else if n > high then Fails(TooLarge(high)) else Success(n)
  }

  // From `low` to `high`, both included.
  function IntsBetween(low: int, high: int): Schema<int> {
    Schema(IntShape(Some(low), Some(high)), (n: int) => low <= n <= high, OfInt,
           (json: Json) => match ReadWith(json, AsInt) case Success(n) => CheckRange(n, low, high) case r => r)
  }

  function ReadNat(json: Json): Result<nat, seq<Problem>> {
    match ReadWith(json, AsInt)
    case Failure(problems) => Failure(problems)
    case Success(n) => if n < 0 then Fails(TooSmall(0)) else Success(n)
  }

  function Nats(): Schema<nat> {
    Schema(IntShape(Some(0), None), (n: nat) => true, (n: nat) => OfInt(n), ReadNat)
  }

  function NatsBetween(low: nat, high: nat): Schema<nat> {
    Schema(IntShape(Some(low), Some(high)), (n: nat) => low <= n <= high, (n: nat) => OfInt(n),
           (json: Json) => match ReadNat(json) case Success(n) => CheckNat(n, low, high) case Failure(problems) => Failure(problems))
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
    Schema(IntShape(Some(1), Some(most)), (n: Positive) => n <= most, (n: Positive) => OfInt(n),
           (json: Json) => match ReadNat(json) case Success(n) => CheckPositive(n, most) case Failure(problems) => Failure(problems))
  }

  function CheckPositive(n: nat, most: Positive): Result<Positive, seq<Problem>> {
    if n < 1 then Fails(TooSmall(1)) else if n > most then Fails(TooLarge(most)) else Success(n)
  }

  // Numbers with a fixed number of decimals, kept as a whole number: with 2 places, 12.50 is 1250.
  function Decimals(places: nat): Schema<int> { OfCodec(DecimalShape(places), Values.Decimals(places)) }

  function Strings(): Schema<string> { OfCodec(StringShape(0, None, ""), Values.Strings()) }

  // A time, as milliseconds since 1970: "2026-01-31T09:05:00Z". For the years 0000 to 9999.
  function Times(): Schema<int> {
    Schema(StringShape(0, None, "date-time"), (t: int) => Date.HasUsualYear(t),
           (t: int) => String(Date.FormatUnix(t)), ReadTime)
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
    Schema(StringShape(low, Some(high), ""), (s: string) => low <= |s| <= high, (s: string) => String(s),
           (json: Json) => match ReadWith(json, AsString) case Success(s) => CheckLength(s, low, high) case r => r)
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
    Schema(ChoiceShape(Names(options)), (x: T) => exists option <- options :: option.1 == x,
           (x: T) => String(NameOf(options, x)), (json: Json) => ReadChoice(json, options))
  }

  // ---------------------------------------------------------------- schemas from schemas

  // Every problem moved to where the part is.
  function Inside(step: Step, problems: seq<Problem>): seq<Problem> {
    seq(|problems|, i requires 0 <= i < |problems| => problems[i].(path := [step] + problems[i].path))
  }

  function {:tailrecursion} ReadItems<T>(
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
    Schema(ListShape(schema.shape, maxItems),
           (xs: seq<T>) => (forall x <- xs :: schema.holds(x)) && (maxItems.Some? ==> |xs| <= maxItems.value),
           (xs: seq<T>) => EncodeItems(xs, schema.write),
           (json: Json) => ReadList(json, schema.read, maxItems))
  }

  // One page of a longer list; the first is 1. Plus.Plans.Paged makes one.
  datatype Page<T> = Page(items: seq<T>, page: nat, pages: nat, total: nat)

  // `name` is for the documentation, such as "NotePage".
  function Pages<T(==)>(name: string, items: Schema<T>): Schema<Page<T>> {
    Object4(name, Required("items", ListOf(items)), Required("page", Nats()), Required("pages", Nats()),
            Required("total", Nats(), "In all pages"),
            (items: seq<T>, page: nat, pages: nat, total: nat) => Page(items, page, pages, total),
            (p: Page<T>) => (p.items, p.page, p.pages, p.total))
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
    Schema(OptionShape(schema.shape),
           (x: Option<T>) => x.Some? ==> schema.holds(x.value) && !schema.write(x.value).Null?,
           (x: Option<T>) => EncodeOption(x, schema.write),
           (json: Json) => ReadOption(json, schema.read))
  }

  // Only the values for which `rule` is true: Where(Strings(), IsEmail, "must be an e-mail address").
  function Where<T>(schema: Schema<T>, rule: T -> bool, description: string): Schema<T> {
    Schema(schema.shape, (x: T) => schema.holds(x) && rule(x), schema.write,
           (json: Json) =>
             match schema.read(json)
             case Success(x) => if rule(x) then Success(x) else Fails(Rejected(description))
             case r => r)
  }

  // Only the values that `parse` can make something of, as what it makes of them. For types with rules of your own:
  //   Refined(IntsBetween(2, 100), n => if IsPrime(n) then Some(n) else None, (p: Prime) => p, "must be a prime number")
  function Refined<A, T>(schema: Schema<A>, parse: A -> Option<T>, split: T -> A, description: string): Schema<T> {
    Schema(schema.shape, (x: T) => schema.holds(split(x)) && parse(split(x)) == Some(x), (x: T) => schema.write(split(x)),
           (json: Json) =>
             match schema.read(json)
             case Success(a) => OrRejected(parse(a), description)
             case Failure(problems) => Failure(problems))
  }

  function OrRejected<T>(value: Option<T>, description: string): Result<T, seq<Problem>> {
    if value.Some? then Success(value.value) else Fails(Rejected(description))
  }

  // The same JSON for another type: As(Strings(), OfText, ToText).
  function As<A, T>(schema: Schema<A>, make: A -> T, split: T -> A): Schema<T> {
    Schema(schema.shape, (x: T) => schema.holds(split(x)), (x: T) => schema.write(split(x)),
           (json: Json) =>
             match schema.read(json)
             case Success(a) => Success(make(a))
             case Failure(problems) => Failure(problems))
  }

  // A string with a `format` for the documentation: Formatted(Strings(), "uuid").
  function Formatted<T>(schema: Schema<T>, format: string): Schema<T> {
    if schema.shape.StringShape? then schema.(shape := schema.shape.(format := format)) else schema
  }

  // ---------------------------------------------------------------- objects

  // Some fields of an object together, read into one value. `write` gives every name of `properties`, with None
  // for one that is left out of the JSON.
  datatype Fields<!T> = Fields(
    properties: seq<Property>,
    ghost holds: T -> bool,
    write: T -> seq<(string, Option<Json>)>,
    read: seq<(string, Json)> -> Result<T, seq<Problem>>)

  // `fields` has the values that `written` has under the same names, and nothing for what is left out.
  ghost predicate Agree(written: seq<(string, Option<Json>)>, fields: seq<(string, Json)>) {
    forall i | 0 <= i < |written| :: Get(fields, written[i].0) == written[i].1
  }

  function Present(written: seq<(string, Option<Json>)>): seq<(string, Json)> {
    if |written| == 0 then []
    else (match written[0].1 case Some(json) => [(written[0].0, json)] case None => []) + Present(written[1..])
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
    Fields([Property(name, schema.shape, absent.None?, description, AbsentJson(schema, absent))], schema.holds,
           (x: T) => [(name, Some(schema.write(x)))],
           (fields: seq<(string, Json)>) => ReadField(fields, name, schema.read, absent))
  }

  // A field that must be there.
  function Required<T>(name: string, schema: Schema<T>, description: string := ""): Fields<T> {
    One(name, schema, None, description)
  }

  // A field that can be missing or null: both are None. Written as null.
  function Optional<T>(name: string, schema: Schema<T>, description: string := ""): Fields<Option<T>> {
    One(name, OptionOf(schema), Some(None), description)
  }

  // A field that means `value` when it is missing. The value must follow the rules of the schema.
  function Default<T>(name: string, schema: Schema<T>, value: T, description: string := ""): Fields<T> {
    One(name, schema, Some(value), description)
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
  function Editable<T>(name: string, schema: Schema<T>, description: string := ""): Fields<Edit<T>> {
    Fields([Property(name, OptionShape(schema.shape), false, description)],
           (x: Edit<T>) => x.SetTo? ==> schema.holds(x.value) && !schema.write(x.value).Null?,
           (x: Edit<T>) => [(name, WriteEdit(x, schema.write))],
           (fields: seq<(string, Json)>) => ReadEdit(fields, name, schema.read))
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
    Fields(a.properties + b.properties, (x: (A, B)) => a.holds(x.0) && b.holds(x.1),
           (x: (A, B)) => a.write(x.0) + b.write(x.1),
           (fields: seq<(string, Json)>) => ReadBoth(a.read(fields), b.read(fields)))
  }

  // The fields as an object of your own type. `split` takes a T apart into what `make` puts together.
  function Object<A, T>(name: string, f: Fields<A>, make: A -> T, split: T -> A): Schema<T> {
    Schema(ObjectShape(name, f.properties), (x: T) => f.holds(split(x)), (x: T) => Json.Object(Present(f.write(split(x)))),
           (json: Json) =>
             if !json.Object? then Fails(NotOfKind(ObjectKind))
             else
               match f.read(json.fields)
               case Success(a) => Success(make(a))
               case Failure(problems) => Failure(problems))
  }

  // Object1 to Object10 do the same for separate fields:
  //   Object2("Note", Required("id", Nats()), Required("text", Strings()),
  //           (id, text) => Note(id, text), (note: Note) => (note.id, note.text))
  // Make and Split only turn (a, b, c) into (a, (b, c)) and back.

  function Object1<A, T>(
    name: string, a: Fields<A>,
    make: (A) -> T, split: T -> A): Schema<T>
  {
    Object(name, a, make, split)
  }

  function Make2<A, B, T>(make: (A, B) -> T): ((A, B)) -> T {
    (x: (A, B)) => make(x.0, x.1)
  }

  function Split2<A, B, T>(split: T -> (A, B)): T -> (A, B) {
    (t: T) => var y := split(t); (y.0, y.1)
  }

  function Object2<A, B, T>(
    name: string, a: Fields<A>, b: Fields<B>,
    make: (A, B) -> T, split: T -> (A, B)): Schema<T>
  {
    Object(name, Both(a, b), Make2(make), Split2(split))
  }

  function Make3<A, B, C, T>(make: (A, B, C) -> T): ((A, (B, C))) -> T {
    (x: (A, (B, C))) => make(x.0, x.1.0, x.1.1)
  }

  function Split3<A, B, C, T>(split: T -> (A, B, C)): T -> (A, (B, C)) {
    (t: T) => var y := split(t); (y.0, (y.1, y.2))
  }

  function Object3<A, B, C, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>,
    make: (A, B, C) -> T, split: T -> (A, B, C)): Schema<T>
  {
    Object(name, Both(a, Both(b, c)), Make3(make), Split3(split))
  }

  function Make4<A, B, C, D, T>(make: (A, B, C, D) -> T): ((A, (B, (C, D)))) -> T {
    (x: (A, (B, (C, D)))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1)
  }

  function Split4<A, B, C, D, T>(split: T -> (A, B, C, D)): T -> (A, (B, (C, D))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, y.3)))
  }

  function Object4<A, B, C, D, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>,
    make: (A, B, C, D) -> T, split: T -> (A, B, C, D)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, d))), Make4(make), Split4(split))
  }

  function Make5<A, B, C, D, E, T>(make: (A, B, C, D, E) -> T): ((A, (B, (C, (D, E))))) -> T {
    (x: (A, (B, (C, (D, E))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1)
  }

  function Split5<A, B, C, D, E, T>(split: T -> (A, B, C, D, E)): T -> (A, (B, (C, (D, E)))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, y.4))))
  }

  function Object5<A, B, C, D, E, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>,
    make: (A, B, C, D, E) -> T, split: T -> (A, B, C, D, E)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, e)))), Make5(make), Split5(split))
  }

  function Make6<A, B, C, D, E, F, T>(make: (A, B, C, D, E, F) -> T): ((A, (B, (C, (D, (E, F)))))) -> T {
    (x: (A, (B, (C, (D, (E, F)))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1)
  }

  function Split6<A, B, C, D, E, F, T>(split: T -> (A, B, C, D, E, F)): T -> (A, (B, (C, (D, (E, F))))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, (y.4, y.5)))))
  }

  function Object6<A, B, C, D, E, F, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>,
    make: (A, B, C, D, E, F) -> T, split: T -> (A, B, C, D, E, F)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, Both(e, f))))), Make6(make), Split6(split))
  }

  function Make7<A, B, C, D, E, F, G, T>(make: (A, B, C, D, E, F, G) -> T): ((A, (B, (C, (D, (E, (F, G))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, G))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1)
  }

  function Split7<A, B, C, D, E, F, G, T>(split: T -> (A, B, C, D, E, F, G)): T -> (A, (B, (C, (D, (E, (F, G)))))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, (y.4, (y.5, y.6))))))
  }

  function Object7<A, B, C, D, E, F, G, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>,
    make: (A, B, C, D, E, F, G) -> T, split: T -> (A, B, C, D, E, F, G)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, g)))))), Make7(make), Split7(split))
  }

  function Make8<A, B, C, D, E, F, G, H, T>(make: (A, B, C, D, E, F, G, H) -> T): ((A, (B, (C, (D, (E, (F, (G, H)))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, H)))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1)
  }

  function Split8<A, B, C, D, E, F, G, H, T>(split: T -> (A, B, C, D, E, F, G, H)): T -> (A, (B, (C, (D, (E, (F, (G, H))))))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, (y.4, (y.5, (y.6, y.7)))))))
  }

  function Object8<A, B, C, D, E, F, G, H, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>,
    make: (A, B, C, D, E, F, G, H) -> T, split: T -> (A, B, C, D, E, F, G, H)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, h))))))), Make8(make), Split8(split))
  }

  function Make9<A, B, C, D, E, F, G, H, I, T>(make: (A, B, C, D, E, F, G, H, I) -> T): ((A, (B, (C, (D, (E, (F, (G, (H, I))))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, (H, I))))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1)
  }

  function Split9<A, B, C, D, E, F, G, H, I, T>(split: T -> (A, B, C, D, E, F, G, H, I)): T -> (A, (B, (C, (D, (E, (F, (G, (H, I)))))))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, (y.4, (y.5, (y.6, (y.7, y.8))))))))
  }

  function Object9<A, B, C, D, E, F, G, H, I, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>, i: Fields<I>,
    make: (A, B, C, D, E, F, G, H, I) -> T, split: T -> (A, B, C, D, E, F, G, H, I)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, i)))))))), Make9(make), Split9(split))
  }

  function Make10<A, B, C, D, E, F, G, H, I, J, T>(make: (A, B, C, D, E, F, G, H, I, J) -> T): ((A, (B, (C, (D, (E, (F, (G, (H, (I, J)))))))))) -> T {
    (x: (A, (B, (C, (D, (E, (F, (G, (H, (I, J)))))))))) => make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1)
  }

  function Split10<A, B, C, D, E, F, G, H, I, J, T>(split: T -> (A, B, C, D, E, F, G, H, I, J)): T -> (A, (B, (C, (D, (E, (F, (G, (H, (I, J))))))))) {
    (t: T) => var y := split(t); (y.0, (y.1, (y.2, (y.3, (y.4, (y.5, (y.6, (y.7, (y.8, y.9)))))))))
  }

  function Object10<A, B, C, D, E, F, G, H, I, J, T>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>, i: Fields<I>, j: Fields<J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> T, split: T -> (A, B, C, D, E, F, G, H, I, J)): Schema<T>
  {
    Object(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j))))))))), Make10(make), Split10(split))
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
    case DecimalShape(places) => OfType("number", [("multipleOf", OfDecimal(1, places))])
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
    var more := (if property.description != "" then [("description", String(property.description))] else [])
                + (if property.absent.Some? then [("default", property.absent.value)] else []);
    (property.name, if shape.Object? then Json.Object(shape.fields + more) else shape)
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
        var required := RequiredNames(properties);
        var definition := OfType("object",
          [("properties", Json.Object(seq(|properties|, i requires 0 <= i < |properties| =>
                                            DocumentProperty(properties[i], prefix))))]
          + (if required == [] then [] else [("required", StringArray(required))]));
        PropertyDefinitions(shape, 0, prefix, done + [(name, definition)])
    case _ => done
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
    ensures CorrectFields(Editable(name, schema, description))
  {
    var f := Editable(name, schema, description);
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
    name: string, a: Fields<A>,
    make: (A) -> T, split: T -> A)
    requires CorrectFields(a)
    requires DistinctNames(a.properties)
    requires forall t: T :: make(split(t)) == t
    requires forall a_: A :: split(make(a_)) == a_
    ensures Correct(Object1(name, a, make, split))
  {
    assert a.properties == a.properties;
    ObjectIsCorrect(name, a, make, split);
  }

  lemma Object2IsCorrect<A(!new), B(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>,
    make: (A, B) -> T, split: T -> (A, B))
    requires CorrectFields(a) && CorrectFields(b)
    requires DistinctNames(a.properties + b.properties)
    requires forall t: T :: make(split(t).0, split(t).1) == t
    requires forall a_: A, b_: B :: split(make(a_, b_)) == (a_, b_)
    ensures Correct(Object2(name, a, b, make, split))
  {
    BothIsCorrect(a, b);
    forall t: T ensures Make2(make)(Split2(split)(t)) == t {
      assert make(split(t).0, split(t).1) == t;
    }
    forall x: (A, B) ensures Split2(split)(Make2(make)(x)) == x {
      assert split(make(x.0, x.1)) == (x.0, x.1);
    }
    assert Both(a, b).properties == a.properties + b.properties;
    ObjectIsCorrect(name, Both(a, b), Make2(make), Split2(split));
  }

  lemma Object3IsCorrect<A(!new), B(!new), C(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>,
    make: (A, B, C) -> T, split: T -> (A, B, C))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c)
    requires DistinctNames(a.properties + b.properties + c.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2) == t
    requires forall a_: A, b_: B, c_: C :: split(make(a_, b_, c_)) == (a_, b_, c_)
    ensures Correct(Object3(name, a, b, c, make, split))
  {
    BothIsCorrect(b, c);
    BothIsCorrect(a, Both(b, c));
    forall t: T ensures Make3(make)(Split3(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2) == t;
    }
    forall x: (A, (B, C)) ensures Split3(split)(Make3(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1)) == (x.0, x.1.0, x.1.1);
    }
    assert Both(a, Both(b, c)).properties == a.properties + b.properties + c.properties;
    ObjectIsCorrect(name, Both(a, Both(b, c)), Make3(make), Split3(split));
  }

  lemma Object4IsCorrect<A(!new), B(!new), C(!new), D(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>,
    make: (A, B, C, D) -> T, split: T -> (A, B, C, D))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3) == t
    requires forall a_: A, b_: B, c_: C, d_: D :: split(make(a_, b_, c_, d_)) == (a_, b_, c_, d_)
    ensures Correct(Object4(name, a, b, c, d, make, split))
  {
    BothIsCorrect(c, d);
    BothIsCorrect(b, Both(c, d));
    BothIsCorrect(a, Both(b, Both(c, d)));
    forall t: T ensures Make4(make)(Split4(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3) == t;
    }
    forall x: (A, (B, (C, D))) ensures Split4(split)(Make4(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1);
    }
    assert Both(a, Both(b, Both(c, d))).properties == a.properties + b.properties + c.properties + d.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, d))), Make4(make), Split4(split));
  }

  lemma Object5IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>,
    make: (A, B, C, D, E) -> T, split: T -> (A, B, C, D, E))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E :: split(make(a_, b_, c_, d_, e_)) == (a_, b_, c_, d_, e_)
    ensures Correct(Object5(name, a, b, c, d, e, make, split))
  {
    BothIsCorrect(d, e);
    BothIsCorrect(c, Both(d, e));
    BothIsCorrect(b, Both(c, Both(d, e)));
    BothIsCorrect(a, Both(b, Both(c, Both(d, e))));
    forall t: T ensures Make5(make)(Split5(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4) == t;
    }
    forall x: (A, (B, (C, (D, E)))) ensures Split5(split)(Make5(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, e)))).properties == a.properties + b.properties + c.properties + d.properties + e.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, e)))), Make5(make), Split5(split));
  }

  lemma Object6IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>,
    make: (A, B, C, D, E, F) -> T, split: T -> (A, B, C, D, E, F))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e) && CorrectFields(f)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties + f.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F :: split(make(a_, b_, c_, d_, e_, f_)) == (a_, b_, c_, d_, e_, f_)
    ensures Correct(Object6(name, a, b, c, d, e, f, make, split))
  {
    BothIsCorrect(e, f);
    BothIsCorrect(d, Both(e, f));
    BothIsCorrect(c, Both(d, Both(e, f)));
    BothIsCorrect(b, Both(c, Both(d, Both(e, f))));
    BothIsCorrect(a, Both(b, Both(c, Both(d, Both(e, f)))));
    forall t: T ensures Make6(make)(Split6(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5) == t;
    }
    forall x: (A, (B, (C, (D, (E, F))))) ensures Split6(split)(Make6(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, Both(e, f))))).properties == a.properties + b.properties + c.properties + d.properties + e.properties + f.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, Both(e, f))))), Make6(make), Split6(split));
  }

  lemma Object7IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>,
    make: (A, B, C, D, E, F, G) -> T, split: T -> (A, B, C, D, E, F, G))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e) && CorrectFields(f) && CorrectFields(g)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G :: split(make(a_, b_, c_, d_, e_, f_, g_)) == (a_, b_, c_, d_, e_, f_, g_)
    ensures Correct(Object7(name, a, b, c, d, e, f, g, make, split))
  {
    BothIsCorrect(f, g);
    BothIsCorrect(e, Both(f, g));
    BothIsCorrect(d, Both(e, Both(f, g)));
    BothIsCorrect(c, Both(d, Both(e, Both(f, g))));
    BothIsCorrect(b, Both(c, Both(d, Both(e, Both(f, g)))));
    BothIsCorrect(a, Both(b, Both(c, Both(d, Both(e, Both(f, g))))));
    forall t: T ensures Make7(make)(Split7(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, G)))))) ensures Split7(split)(Make7(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, g)))))).properties == a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, g)))))), Make7(make), Split7(split));
  }

  lemma Object8IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>,
    make: (A, B, C, D, E, F, G, H) -> T, split: T -> (A, B, C, D, E, F, G, H))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e) && CorrectFields(f) && CorrectFields(g) && CorrectFields(h)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H :: split(make(a_, b_, c_, d_, e_, f_, g_, h_)) == (a_, b_, c_, d_, e_, f_, g_, h_)
    ensures Correct(Object8(name, a, b, c, d, e, f, g, h, make, split))
  {
    BothIsCorrect(g, h);
    BothIsCorrect(f, Both(g, h));
    BothIsCorrect(e, Both(f, Both(g, h)));
    BothIsCorrect(d, Both(e, Both(f, Both(g, h))));
    BothIsCorrect(c, Both(d, Both(e, Both(f, Both(g, h)))));
    BothIsCorrect(b, Both(c, Both(d, Both(e, Both(f, Both(g, h))))));
    BothIsCorrect(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, h)))))));
    forall t: T ensures Make8(make)(Split8(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, H))))))) ensures Split8(split)(Make8(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, h))))))).properties == a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, h))))))), Make8(make), Split8(split));
  }

  lemma Object9IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>, i: Fields<I>,
    make: (A, B, C, D, E, F, G, H, I) -> T, split: T -> (A, B, C, D, E, F, G, H, I))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e) && CorrectFields(f) && CorrectFields(g) && CorrectFields(h) && CorrectFields(i)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties + i.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7, split(t).8) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I :: split(make(a_, b_, c_, d_, e_, f_, g_, h_, i_)) == (a_, b_, c_, d_, e_, f_, g_, h_, i_)
    ensures Correct(Object9(name, a, b, c, d, e, f, g, h, i, make, split))
  {
    BothIsCorrect(h, i);
    BothIsCorrect(g, Both(h, i));
    BothIsCorrect(f, Both(g, Both(h, i)));
    BothIsCorrect(e, Both(f, Both(g, Both(h, i))));
    BothIsCorrect(d, Both(e, Both(f, Both(g, Both(h, i)))));
    BothIsCorrect(c, Both(d, Both(e, Both(f, Both(g, Both(h, i))))));
    BothIsCorrect(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, i)))))));
    BothIsCorrect(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, i))))))));
    forall t: T ensures Make9(make)(Split9(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7, split(t).8) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, I)))))))) ensures Split9(split)(Make9(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, i)))))))).properties == a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties + i.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, i)))))))), Make9(make), Split9(split));
  }

  lemma Object10IsCorrect<A(!new), B(!new), C(!new), D(!new), E(!new), F(!new), G(!new), H(!new), I(!new), J(!new), T(!new)>(
    name: string, a: Fields<A>, b: Fields<B>, c: Fields<C>, d: Fields<D>, e: Fields<E>, f: Fields<F>, g: Fields<G>, h: Fields<H>, i: Fields<I>, j: Fields<J>,
    make: (A, B, C, D, E, F, G, H, I, J) -> T, split: T -> (A, B, C, D, E, F, G, H, I, J))
    requires CorrectFields(a) && CorrectFields(b) && CorrectFields(c) && CorrectFields(d) && CorrectFields(e) && CorrectFields(f) && CorrectFields(g) && CorrectFields(h) && CorrectFields(i) && CorrectFields(j)
    requires DistinctNames(a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties + i.properties + j.properties)
    requires forall t: T :: make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7, split(t).8, split(t).9) == t
    requires forall a_: A, b_: B, c_: C, d_: D, e_: E, f_: F, g_: G, h_: H, i_: I, j_: J :: split(make(a_, b_, c_, d_, e_, f_, g_, h_, i_, j_)) == (a_, b_, c_, d_, e_, f_, g_, h_, i_, j_)
    ensures Correct(Object10(name, a, b, c, d, e, f, g, h, i, j, make, split))
  {
    BothIsCorrect(i, j);
    BothIsCorrect(h, Both(i, j));
    BothIsCorrect(g, Both(h, Both(i, j)));
    BothIsCorrect(f, Both(g, Both(h, Both(i, j))));
    BothIsCorrect(e, Both(f, Both(g, Both(h, Both(i, j)))));
    BothIsCorrect(d, Both(e, Both(f, Both(g, Both(h, Both(i, j))))));
    BothIsCorrect(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j)))))));
    BothIsCorrect(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j))))))));
    BothIsCorrect(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j)))))))));
    forall t: T ensures Make10(make)(Split10(split)(t)) == t {
      assert make(split(t).0, split(t).1, split(t).2, split(t).3, split(t).4, split(t).5, split(t).6, split(t).7, split(t).8, split(t).9) == t;
    }
    forall x: (A, (B, (C, (D, (E, (F, (G, (H, (I, J))))))))) ensures Split10(split)(Make10(make)(x)) == x {
      assert split(make(x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1)) == (x.0, x.1.0, x.1.1.0, x.1.1.1.0, x.1.1.1.1.0, x.1.1.1.1.1.0, x.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.0, x.1.1.1.1.1.1.1.1.1);
    }
    assert Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j))))))))).properties == a.properties + b.properties + c.properties + d.properties + e.properties + f.properties + g.properties + h.properties + i.properties + j.properties;
    ObjectIsCorrect(name, Both(a, Both(b, Both(c, Both(d, Both(e, Both(f, Both(g, Both(h, Both(i, j))))))))), Make10(make), Split10(split));
  }

  // Text that a correct schema wrote is read back as the same value.
  lemma OfTextToText<T(!new)>(schema: Schema<T>, x: T)
    requires Correct(schema) && schema.holds(x) && Fits(schema.write(x))
    ensures OfText(schema, ToText(schema, x)) == Success(x)
  {
    ParseWrite(schema.write(x));
  }
}
