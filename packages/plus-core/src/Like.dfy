// Plus.Like: what JSON should be like, place by place. What is not named may be anything.
//
//   Problems(json, [("id", AnyNumber), ("text", Is("milk")), ("tags[0].name", Is("home"))])
module Plus.Like {
  import opened Std.Wrappers
  import opened Json
  import Format
  import Parse
  import Text

  datatype Like =
    // Of this kind, whatever its value is.
    | AnyValue | AnyText | AnyNumber | AnyBool | AnyList | AnyObject
    | Null
    // There is nothing at this place, and something where it would be: "tag.name" needs a tag, so that a place with a wrong name is found.
    | NotThere
    | Is(text: string)
    | IsNumber(number: int)
    | IsBool(value: bool)
    // This JSON. The order of the fields in objects does not matter, and 1.50 is 1.5.
    | IsJson(json: Json)
    // A list with so many items.
    | Count(count: nat)
    // A list in which every item is like this.
    | Each(fields: Fields)
    // Anything else, with a few words for when it is not so.
    | So(holds: Json -> bool, words: string := "something else")

  // A place, and what is there: "id", "items[0].text", or "" for all of it.
  type Fields = seq<(string, Like)>

  // ---------------------------------------------------------------- places

  // "items[0].text" is Key("items"), Index(0), Key("text"). None when it is not written like this.
  function PlaceOf(path: string): Option<seq<Step>> { if path == "" then Some([]) else Read(path, 0, true) }

  // `isName`: a name can begin here, without a dot before it.
  function Read(path: string, i: nat, isName: bool): Option<seq<Step>>
    requires i <= |path|
    decreases |path| - i
  {
    if i == |path| then (if isName && i > 0 then None else Some([]))
    else if path[i] == '[' then
      var end := NameEnd(path, i + 1);
      if end == |path| || path[end] != ']' then None
      else match (Parse.Nat(path[i + 1..end]), Read(path, end + 1, false))
        case (Success(index), Some(rest)) => Some([Index(index)] + rest)
        case _ => None
    else if isName then
      var end := NameEnd(path, i);
      if end == i then None
      else match Read(path, end, false)
        case Some(rest) => Some([Key(path[i..end])] + rest)
        case None => None
    else if path[i] == '.' then Read(path, i + 1, true)
    else None
  }

  function NameEnd(path: string, i: nat): (end: nat)
    requires i <= |path|
    ensures i <= end <= |path|
    decreases |path| - i
  {
    if i == |path| || path[i] in ".[]" then i else NameEnd(path, i + 1)
  }

  // What is there.
  function At(json: Json, place: seq<Step>): Option<Json>
    decreases |place|
  {
    if place == [] then Some(json)
    else match (place[0], json)
      case (Key(name), Object(fields)) =>
        (match FieldOf(fields, name)
         case Some(value) => At(value, place[1..])
         case None => None)
      case (Index(index), Array(items)) => if index < |items| then At(items[index], place[1..]) else None
      case _ => None
  }

  function FieldOf(fields: seq<(string, Json)>, name: string): (value: Option<Json>)
    ensures value.Some? <==> exists field <- fields :: field.0 == name
    ensures value.Some? ==> (name, value.value) in fields
  {
    if fields == [] then None else if fields[0].0 == name then Some(fields[0].1) else FieldOf(fields[1..], name)
  }

  // ---------------------------------------------------------------- equal

  // The same values: the order of fields does not matter, nor how a number is written.
  predicate Same(a: Json, b: Json)
    decreases a
  {
    match (a, b)
    case (Number(m, e), Number(n, f)) => SameNumber(m, e, n, f)
    case (Array(xs), Array(ys)) => |xs| == |ys| && forall i | 0 <= i < |xs| :: Same(xs[i], ys[i])
    case (Object(xs), Object(ys)) =>
      && |xs| == |ys|
      && (forall i | 0 <= i < |xs| :: var there := FieldOf(ys, xs[i].0); there.Some? && Same(xs[i].1, there.value))
      && (forall i | 0 <= i < |ys| :: FieldOf(xs, ys[i].0).Some?)
    case _ => a == b
  }

  predicate SameNumber(m: int, e: int, n: int, f: int) {
    Short(m, e) == Short(n, f)
  }

  // Without zeros at the end: 1500 * 10^-3 is 15 * 10^-1, and 0.0 is 0.
  function Short(m: int, e: int): (int, int)
    decreases if m < 0 then -m else m
  {
    if m == 0 then (0, 0) else if m % 10 == 0 then Short(m / 10, e + 1) else (m, e)
  }

  // ---------------------------------------------------------------- like

  // Is it like this? `json` is None where nothing is.
  predicate IsLike(json: Option<Json>, like: Like)
    decreases like
  {
    if json.None? then like.NotThere?
    else
      var it := json.value;
      match like
      case NotThere => false
      case AnyValue => true
      case AnyText => it.String?
      case AnyNumber => it.Number?
      case AnyBool => it.Bool?
      case AnyList => it.Array?
      case AnyObject => it.Object?
      case Null => it.Null?
      case Is(text) => it == String(text)
      case IsNumber(number) => it.Number? && SameNumber(it.mantissa, it.exponent, number, 0)
      case IsBool(value) => it == Bool(value)
      case IsJson(other) => Same(it, other)
      case Count(count) => it.Array? && |it.items| == count
      case Each(fields) => it.Array? && forall i | 0 <= i < |it.items| :: AllLike(it.items[i], fields)
      case So(holds, _) => holds(it)
  }

  predicate AllLike(json: Json, fields: Fields)
    decreases fields
  {
    forall i | 0 <= i < |fields| :: IsFieldLike(json, fields[i])
  }

  predicate IsFieldLike(json: Json, field: (string, Like))
    decreases field
  {
    match field
    case (name, like) => match PlaceOf(name) case None => false case Some(place) => IsLike(At(json, place), like) && (like.NotThere? ==> HasRoom(json, place))
  }

  // There is something that could have it.
  predicate HasRoom(json: Json, place: seq<Step>) {
    place == [] || match At(json, place[..|place| - 1]) case Some(around) => if place[|place| - 1].Index? then around.Array? else around.Object? case None => false
  }

  // ---------------------------------------------------------------- what is not like it

  // Each place that is not as it should be, with what is there instead. `path` is where `json` itself is.
  function Problems(json: Json, fields: Fields, path: string := ""): (r: seq<string>)
    ensures r == [] <==> AllLike(json, fields)
    decreases fields, |fields|
  {
    ProblemsFrom(json, fields, path, 0)
  }

  function ProblemsFrom(json: Json, fields: Fields, path: string, i: nat): (r: seq<string>)
    requires i <= |fields|
    ensures r == [] <==> forall j | i <= j < |fields| :: IsFieldLike(json, fields[j])
    decreases fields, |fields| - i, 0
  {
    if i == |fields| then []
    else
      ProblemsOfField(json, fields[i], path) + ProblemsFrom(json, fields, path, i + 1)
  }

  function ProblemsOfField(json: Json, field: (string, Like), path: string): (r: seq<string>)
    ensures r == [] <==> IsFieldLike(json, field)
    decreases field, 0, 0
  {
    match field
    case (name, like) =>
      match PlaceOf(name)
      case None => ["\"" + name + "\" is not a place: write it as \"items[0].text\""]
      case Some(place) =>
        if like.NotThere? && !HasRoom(json, place) then ["there is nothing that could have " + Joined(path, name) + ": is its name right?"]
        else ProblemsAt(At(json, place), like, Joined(path, name))
  }

  function ProblemsAt(json: Option<Json>, like: Like, path: string): (r: seq<string>)
    ensures r == [] <==> IsLike(json, like)
    decreases like, 1, 0
  {
    if json.Some? && json.value.Array? && like.Each? then ProblemsOfEach(json.value.items, like.fields, path, 0)
    else if IsLike(json, like) then []
    else [Named(path) + " should be " + Describe(like) + ", and " + match json case None => "is not there" case Some(it) => "is " + Shown(it)]
  }

  function ProblemsOfEach(items: seq<Json>, fields: Fields, path: string, i: nat): (r: seq<string>)
    requires i <= |items|
    ensures r == [] <==> forall j | i <= j < |items| :: AllLike(items[j], fields)
    decreases fields, |fields| + 1, |items| - i
  {
    if i == |items| then []
    else Problems(items[i], fields, path + "[" + Format.Nat(i) + "]") + ProblemsOfEach(items, fields, path, i + 1)
  }

  function Joined(path: string, name: string): string {
    if path == "" || name == "" || name[0] == '[' then path + name else path + "." + name
  }

  function Named(path: string): string { if path == "" then "the body" else path }

  function Describe(like: Like): string {
    match like
    case AnyValue => "there"
    case AnyText => "a text"
    case AnyNumber => "a number"
    case AnyBool => "true or false"
    case AnyList => "a list"
    case AnyObject => "an object"
    case Null => "null"
    case NotThere => "absent"
    case Is(text) => Shown(String(text))
    case IsNumber(number) => Format.Int(number)
    case IsBool(value) => if value then "true" else "false"
    case IsJson(json) => Shown(json)
    case Count(count) => "a list of " + Format.Nat(count)
    case Each(_) => "a list"
    case So(_, words) => words
  }

  // Short enough to read.
  function Shown(json: Json): string {
    var text := Write(json);
    if |text| <= 300 then text else text[..300] + "..."
  }

  // ---------------------------------------------------------------- the first difference of two values

  // Where `is` differs from `wanted`. None when they are the same.
  function Difference(is_: Json, wanted: Json, path: string := ""): (r: Option<string>)
    ensures r.None? <==> Same(is_, wanted)
    decreases is_, 1, 0
  {
    match (is_, wanted)
    case (Array(xs), Array(ys)) =>
      if |xs| != |ys| then Some(Named(path) + " should have " + Format.Nat(|ys|) + (if |ys| == 1 then " item, and has " else " items, and has ") + Format.Nat(|xs|))
      else InItems(is_, xs, ys, path, 0)
    case (Object(xs), Object(ys)) =>
      (match InFields(is_, xs, ys, path, 0)
       case Some(difference) => Some(difference)
       case None =>
         match FirstMissing(xs, ys, path, 0)
         case Some(difference) => Some(difference)
         case None => if |xs| != |ys| then Some(Named(path) + " has a field twice") else None)
    case _ => if Same(is_, wanted) then None else Some(Named(path) + " should be " + Shown(wanted) + ", and is " + Shown(is_))
  }

  function InItems(ghost whole: Json, xs: seq<Json>, ys: seq<Json>, path: string, i: nat): (r: Option<string>)
    requires i <= |xs| == |ys| && whole == Array(xs)
    ensures r.None? <==> forall j | i <= j < |xs| :: Same(xs[j], ys[j])
    decreases whole, 0, |xs| - i
  {
    if i == |xs| then None
    else match Difference(xs[i], ys[i], path + "[" + Format.Nat(i) + "]")
      case Some(difference) => Some(difference)
      case None => InItems(whole, xs, ys, path, i + 1)
  }

  function InFields(ghost whole: Json, xs: seq<(string, Json)>, ys: seq<(string, Json)>, path: string, i: nat): (r: Option<string>)
    requires i <= |xs| && whole == Object(xs)
    ensures r.None? <==> forall j | i <= j < |xs| :: var there := FieldOf(ys, xs[j].0); there.Some? && Same(xs[j].1, there.value)
    decreases whole, 0, |xs| - i
  {
    if i == |xs| then None
    else match FieldOf(ys, xs[i].0)
      case None => Some(Joined(path, xs[i].0) + " should not be there, and is " + Shown(xs[i].1))
      case Some(wanted) =>
        match Difference(xs[i].1, wanted, Joined(path, xs[i].0))
        case Some(difference) => Some(difference)
        case None => InFields(whole, xs, ys, path, i + 1)
  }

  function FirstMissing(xs: seq<(string, Json)>, ys: seq<(string, Json)>, path: string, i: nat): (r: Option<string>)
    requires i <= |ys|
    ensures r.None? <==> forall j | i <= j < |ys| :: FieldOf(xs, ys[j].0).Some?
    decreases |ys| - i
  {
    if i == |ys| then None
    else if FieldOf(xs, ys[i].0).None? then Some(Joined(path, ys[i].0) + " should be " + Shown(ys[i].1) + ", and is not there")
    else FirstMissing(xs, ys, path, i + 1)
  }
}
