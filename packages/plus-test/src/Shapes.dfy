// Plus.TestShapes: JSON that a schema takes, and JSON that it refuses, made by rolling dice. The same number at the start gives the same values.
module Plus.TestShapes {
  import opened Std.Wrappers
  import opened Json
  import opened Schema
  import Format
  import Like
  import Text

  // ---------------------------------------------------------------- what fits

  // Whether the schema with this shape could have written it. A schema can have rules that its shape does not say; those are not asked here.
  predicate Fits(json: Json, shape: Shape) { Misfit(json, shape).None? }

  // The first place where it does not fit, and why.
  function Misfit(json: Json, shape: Shape, path: string := ""): Option<string>
    decreases shape, 0
  {
    match shape
    case AnyShape => None
    case BoolShape => Unless(json.Bool?, path, "true or false")
    case IntShape(minimum, maximum) =>
      if !json.Number? || Like.Short(json.mantissa, json.exponent).1 < 0 then Some(Here(path) + " should be a whole number")
      else
        var (m, e) := Like.Short(json.mantissa, json.exponent);
        // A number with so many zeros is above and below all limits that there are.
        if (minimum.Some? && (if e > 100 then m < 0 else m * Ten(e) < minimum.value)) then Some(Here(path) + " should be at least " + Format.Int(minimum.value))
        else if (maximum.Some? && (if e > 100 then m > 0 else m * Ten(e) > maximum.value)) then Some(Here(path) + " should be at most " + Format.Int(maximum.value))
        else None
    case DecimalShape(places) =>
      Unless(json.Number? && Like.Short(json.mantissa, json.exponent).1 >= -(places as int), path, "a number with at most " + Format.Nat(places) + " decimals")
    case StringShape(least, most, _) =>
      if !json.String? then Some(Here(path) + " should be a text")
      else if |json.text| < least then Some(Here(path) + " should have at least " + Format.Nat(least) + " characters")
      else if most.Some? && |json.text| > most.value then Some(Here(path) + " should have at most " + Format.Nat(most.value) + " characters")
      else None
    case ChoiceShape(names) => Unless(json.String? && json.text in names, path, "one of " + Text.Join(names, ", "))
    case ListShape(item, most) =>
      if !json.Array? then Some(Here(path) + " should be a list")
      else if most.Some? && |json.items| > most.value then Some(Here(path) + " should have at most " + Format.Nat(most.value) + " items")
      else MisfitItem(json.items, item, path, 0)
    case OptionShape(inner) => if json.Null? then None else Misfit(json, inner, path)
    case ObjectShape(_, properties) => if json.Object? then MisfitProperty(json.fields, properties, path) else Some(Here(path) + " should be an object")
    case UnionShape(_, tag, cases) =>
      if !json.Object? then Some(Here(path) + " should be an object")
      else match Like.FieldOf(json.fields, tag)
        case Some(String(name)) => MisfitCase(json.fields, name, cases, path)
        case _ => Some(Here(path) + " should have " + tag + ", which says what it is")
  }

  function Unless(fits: bool, path: string, words: string): Option<string> { if fits then None else Some(Here(path) + " should be " + words) }

  function Here(path: string): string { if path == "" then "the whole" else path }

  function Ten(n: nat): (r: nat)
    ensures r > 0
  {
    if n == 0 then 1 else 10 * Ten(n - 1)
  }

  function MisfitItem(items: seq<Json>, shape: Shape, path: string, i: nat): Option<string>
    decreases shape, 1, |items|
  {
    if items == [] then None
    else match Misfit(items[0], shape, path + "[" + Format.Nat(i) + "]")
      case Some(why) => Some(why)
      case None => MisfitItem(items[1..], shape, path, i + 1)
  }

  // A property that is not required can be missing, or null.
  function MisfitProperty(fields: seq<(string, Json)>, properties: seq<Property>, path: string): Option<string>
    decreases properties
  {
    if properties == [] then None
    else
      var one := properties[0];
      var here := if path == "" then one.name else path + "." + one.name;
      var first := match Like.FieldOf(fields, one.name)
        case Some(value) => if !one.required && value.Null? then None else Misfit(value, one.shape, here)
        case None => if one.required then Some(here + " is missing") else None;
      if first.Some? then first else MisfitProperty(fields, properties[1..], path)
  }

  function MisfitCase(fields: seq<(string, Json)>, name: string, cases: seq<CaseShape>, path: string): Option<string>
    decreases cases
  {
    if cases == [] then Some(Here(path) + " is " + name + ", which is none of its cases")
    else if cases[0].name == name then MisfitProperty(fields, cases[0].properties, path)
    else MisfitCase(fields, name, cases[1..], path)
  }

  // ---------------------------------------------------------------- dice

  // Not for secrets: whoever knows one number knows all that follow.
  datatype Dice = Dice(state: nat)
  {
    // Less than `sides`, and the dice for the next one.
    function Roll(sides: nat): (r: (nat, Dice))
      requires sides > 0
      ensures r.0 < sides
    {
      var next := (state * 48271 + 11) % 2147483647;
      ((next / 7) % sides, Dice(next))
    }
  }

  method Pick<T>(dice: Dice, all: seq<T>) returns (one: T, next: Dice)
    requires all != []
    ensures one in all
  {
    var (i, d) := dice.Roll(|all|);
    return all[i], d;
  }

  // ---------------------------------------------------------------- values that fit

  // Letters that something may stumble over: quotes, signs of HTML, SQL and of paths, and letters of more than two bytes.
  const Letters := "aZ09 _-.'\"\\<>&%;/+={}#?\U{E9}\U{6F22}\U{1F600}\t\n"

  method Word(dice: Dice, least: nat, most: nat) returns (text: string, next: Dice)
    requires least <= most
    ensures least <= |text| <= most
  {
    var (kind, d) := dice.Roll(4);
    var length := least;
    next := d;
    if kind == 1 && most <= least + 5000 { length := most; }
    if kind > 1 {
      var (more, e) := next.Roll(if most - least < 20 then most - least + 1 else 20);
      length, next := least + more, e;
    }
    text := "";
    for i := 0 to length
      invariant |text| == i
    {
      var letter;
      letter, next := Pick(next, Letters);
      text := text + [letter];
    }
  }

  // Near the limits, where mistakes are.
  method Whole(dice: Dice, minimum: Option<int>, maximum: Option<int>) returns (n: int, next: Dice) {
    var low := minimum.GetOr(if maximum.Some? && maximum.value < 0 then maximum.value - 1000 else -1000);
    var high := maximum.GetOr(if low > 1000 then low + 1000 else 1000);
    var (kind, d) := dice.Roll(6);
    next := d;
    if kind == 0 || high < low { return low, next; }
    if kind == 1 { return high, next; }
    // Small ones are the numbers of what is there.
    var span := if kind < 5 && high - low > 9 then 9 else high - low;
    var (more, e) := next.Roll(span + 1);
    return (if kind < 5 && low < 0 <= high - span then 0 else low) + more, e;
  }

  method Make(dice: Dice, shape: Shape) returns (json: Json, next: Dice)
    decreases shape, 0
  {
    match shape {
      case AnyShape => json, next := Pick(dice, [Null, Bool(true), Number(7, 0), String("anything"), Array([]), Object([("a", Number(1, 0))])]);
      case BoolShape => json, next := Pick(dice, [Bool(true), Bool(false)]);
      case IntShape(minimum, maximum) => var n; n, next := Whole(dice, minimum, maximum); json := Number(n, 0);
      case DecimalShape(places) => var n; n, next := Whole(dice, None, None); json := Number(n, -(places as int));
      case StringShape(least, most, format) =>
        match format {
          case "date-time" => json, next := Pick(dice, [String("2026-02-28T23:59:59Z"), String("1999-12-31T00:00:00.001Z"), String("2024-02-29T12:00:00+02:00")]);
          case "date" => json, next := Pick(dice, [String("2026-02-28"), String("2024-02-29")]);
          case "uuid" => json, next := Pick(dice, [String("123e4567-e89b-12d3-a456-426614174000"), String("00000000-0000-0000-0000-000000000000")]);
          case "email" => json, next := Pick(dice, [String("ana@example.com"), String("o'neil+notes@example.org")]);
          case _ =>
            var text;
            text, next := Word(dice, least, if most.None? || most.value < least then least + 50 else most.value);
            json := String(text);
        }
      case ChoiceShape(names) =>
        if names == [] { return String(""), dice; }
        var name;
        name, next := Pick(dice, names);
        json := String(name);
      case ListShape(item, most) =>
        var (count, d) := dice.Roll(if most.Some? && most.value < 3 then most.value + 1 else 4);
        next := d;
        var items := [];
        for i := 0 to count {
          var one;
          one, next := Make(next, item);
          items := items + [one];
        }
        json := Array(items);
      case OptionShape(inner) =>
        var (kind, d) := dice.Roll(3);
        if kind == 0 { return Null, d; }
        json, next := Make(d, inner);
      case ObjectShape(_, properties) =>
        var fields;
        fields, next := MakeFields(dice, properties);
        json := Object(fields);
      case UnionShape(_, tag, cases) =>
        if cases == [] { return Object([]), dice; }
        var (i, d) := dice.Roll(|cases|);
        var fields;
        fields, next := MakeFields(d, cases[i].properties);
        json := Object([(tag, String(cases[i].name))] + fields);
    }
  }

  method MakeFields(dice: Dice, properties: seq<Property>) returns (fields: seq<(string, Json)>, next: Dice)
    decreases properties, 0
  {
    fields, next := [], dice;
    for i := 0 to |properties| {
      var (kind, d) := next.Roll(3);
      next := d;
      if properties[i].required || kind > 0 {
        var value;
        value, next := Make(next, properties[i].shape);
        fields := fields + [(properties[i].name, value)];
      }
    }
  }

  // None when it could not be made: nothing fits a choice without names.
  method Good(dice: Dice, shape: Shape) returns (json: Option<Json>, next: Dice)
    ensures json.Some? ==> Fits(json.value, shape)
  {
    var made;
    made, next := Make(dice, shape);
    json := if Fits(made, shape) then Some(made) else None;
  }

  // ---------------------------------------------------------------- values that do not fit

  // One thing is wrong with it, somewhere.
  method Spoil(dice: Dice, shape: Shape) returns (json: Json, next: Dice)
    decreases shape, 0
  {
    match shape {
      case AnyShape => return Null, dice;
      case BoolShape => json, next := Pick(dice, [String("true"), Number(1, 0), Null]);
      case IntShape(minimum, maximum) =>
        json, next := Pick(dice, [String("seven"), Number(15, -1), Null, Array([])]
          + (if minimum.Some? then [Number(minimum.value - 1, 0)] else []) + (if maximum.Some? then [Number(maximum.value + 1, 0), Number(1, 400)] else []));
      case DecimalShape(places) => json, next := Pick(dice, [String("1.5"), Number(1, -(places as int) - 1), Null]);
      case StringShape(least, most, _) =>
        json, next := Pick(dice, [Number(5, 0), Null, Object([])] + (if least > 0 then [String(seq(least - 1, _ => 'a'))] else [])
          + (if most.Some? && most.value <= 100_000 then [String(seq(most.value + 1, _ => 'a'))] else []));
      case ChoiceShape(_) => json, next := Pick(dice, [String("none of these"), String(""), Number(0, 0)]);
      case ListShape(item, _) =>
        var (kind, d) := dice.Roll(3);
        if kind == 0 { return Object([]), d; }
        json, next := Spoil(d, item);
        json := Array([json]);
      case OptionShape(inner) => json, next := Spoil(dice, inner);
      case ObjectShape(_, properties) =>
        if properties == [] { return Array([]), dice; }
        var fields;
        fields, next := SpoilFields(dice, properties);
        json := Object(fields);
      case UnionShape(_, tag, cases) =>
        var (kind, d) := dice.Roll(3);
        if kind == 0 || cases == [] { return Object([(tag, String("none of these"))]), d; }
        var (i, e) := d.Roll(|cases|);
        var fields;
        fields, next := SpoilFields(e, cases[i].properties);
        json := Object((if kind == 1 then [] else [(tag, String(cases[i].name))]) + fields);
    }
  }

  method SpoilFields(dice: Dice, properties: seq<Property>) returns (fields: seq<(string, Json)>, next: Dice)
    decreases properties, 1
  {
    fields, next := MakeFields(dice, properties);
    if properties == [] { return; }
    var (i, d) := next.Roll(|properties|);
    var (kind, e) := d.Roll(3);
    next := e;
    var others := Without(fields, properties[i].name);
    if kind == 0 && properties[i].required { return others, next; }
    var value;
    value, next := Spoil(next, properties[i].shape);
    fields := others + [(properties[i].name, value)];
  }

  function Without(fields: seq<(string, Json)>, name: string): seq<(string, Json)> {
    if fields == [] then [] else (if fields[0].0 == name then [] else [fields[0]]) + Without(fields[1..], name)
  }

  // None when nothing was found that is wrong for it.
  method Bad(dice: Dice, shape: Shape) returns (json: Option<Json>, next: Dice)
    ensures json.Some? ==> !Fits(json.value, shape)
  {
    next := dice;
    for i := 0 to 8 {
      var made;
      made, next := Spoil(next, shape);
      if !Fits(made, shape) { return Some(made), next; }
    }
    json := None;
  }
}
