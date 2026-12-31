// Plus.Json: JSON (RFC 8259) as values, as text, and as your own datatypes. Pure and verified:
// Parse(Write(value)) == Success(value), and the same for typed values (lemmas ParseWrite, DecodeEncode).
module Plus.Json {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Format
  import Parse_ = Parse
  import Text

  datatype Json =
    | Null
    | Bool(value: bool)
    // Exactly mantissa * 10^exponent: 12.50 is Number(1250, -2). Nothing is rounded.
    | Number(mantissa: int, exponent: int)
    | String(text: string)
    | Array(items: seq<Json>)
    // In order, repeated names included.
    | Object(fields: seq<(string, Json)>)

  // Where a value is inside another one.
  datatype Step = Key(name: string) | Index(index: nat)

  datatype Kind = BoolKind | IntegerKind | DecimalKind(places: nat) | StringKind | ArrayKind | ObjectKind

  datatype Error =
    // ---- the text is not JSON (Parse)
    | UnexpectedEnd
    | UnexpectedCharacter(position: nat)
    // A '\' followed by something else than an escape, or half of a surrogate pair.
    | InvalidEscape(position: nat)
    // Arrays and objects inside each other, more than MaxDepth levels.
    | TooDeep(position: nat)
    // A number with more than MaxDigits digits, or with an exponent of so many.
    | TooLong(position: nat)
    // ---- the JSON is not what was asked for (As..., Field, Decode)
    | Missing(path: seq<Step>)
    | WrongKind(path: seq<Step>, expected: Kind)
    | OutOfRange(path: seq<Step>)

  // Limits the stack that a hostile text can use.
  const MaxDepth: nat := 512

  // Limits the time that a hostile text can use: twice the digits take four times as long.
  const MaxDigits: nat := 1000

  // Whether Parse accepts what Write makes of a value: not too deep, and no number too long.
  ghost predicate Fits(json: Json, depth: nat := MaxDepth) {
    match json
    case Array(items) => depth > 0 && forall i | 0 <= i < |items| :: Fits(items[i], depth - 1)
    case Object(fields) => depth > 0 && forall i | 0 <= i < |fields| :: Fits(fields[i].1, depth - 1)
    case Number(mantissa, exponent) => HasFewDigits(mantissa) && HasFewDigits(exponent)
    case _ => true
  }

  ghost predicate HasFewDigits(n: int) {
    |Format.Nat(if n < 0 then -n else n)| <= MaxDigits
  }

  // ---------------------------------------------------------------- writing

  // Characters that stand for themselves inside a JSON string.
  predicate IsPlain(c: char) {
    c != '"' && c != '\\' && c >= ' '
  }

  function EscapeChar(c: char): string
    requires !IsPlain(c)
  {
    if c == '"' then "\\\""
    else if c == '\\' then "\\\\"
    else if c == '\n' then "\\n"
    else if c == '\r' then "\\r"
    else if c == '\t' then "\\t"
    else "\\u" + Format.FixedIn(c as nat, 4, 16)
  }

  // text[k..], escaped.
  opaque ghost function EscapeFrom(text: string, k: nat): string
    requires k <= |text|
    decreases |text| - k
  {
    var next := Text.SkipWhile(text, k, IsPlain);
    if next == |text| then text[k..]
    else text[k..next] + EscapeChar(text[next]) + EscapeFrom(text, next + 1)
  }

  function WriteString(text: string): (s: string) {
    "\"" + EscapeFrom(text, 0) + "\""
  } by method {
    var out := new Buffer<char>();
    PutString(out, text);
    s := out.Contents();
  }

  // `size` * 10^`exponent`: 1250, 12.50, 1250e30.
  function WriteSize(size: nat, exponent: int): string {
    if exponent == 0 then Format.Nat(size)
    else if -20 <= exponent < 0 then
      var places := -exponent;
      var p := Parse_.Power(10, places);
      Format.QuotientBounds(size, p);
      Format.Nat(size / p) + "." + Format.Fixed(size % p, places)
    else Format.Nat(size) + "e" + Format.Int(exponent)
  }

  function WriteNumber(mantissa: int, exponent: int): string {
    if mantissa < 0 then "-" + WriteSize(-mantissa, exponent) else WriteSize(mantissa, exponent)
  }

  // Compact JSON text, without spaces or line breaks.
  function Write(json: Json): (s: string)
    decreases json, 1
  {
    match json
    case Null => "null"
    case Bool(value) => if value then "true" else "false"
    case Number(mantissa, exponent) => WriteNumber(mantissa, exponent)
    case String(text) => WriteString(text)
    case Array(items) =>
      if |items| == 0 then "[]" else "[" + (Write(items[0]) + (WriteMoreItems(items[1..]) + "]"))
    case Object(fields) =>
      if |fields| == 0 then "{}" else "{" + (WriteField(fields[0]) + (WriteMoreFields(fields[1..]) + "}"))
  } by method {
    var out := new Buffer<char>(128);
    PutValue(out, json);
    s := out.Contents();
  }

  ghost function WriteField(field: (string, Json)): string
    decreases field, 2
  {
    WriteString(field.0) + (":" + Write(field.1))
  }

  // Every item with a comma in front.
  ghost function WriteMoreItems(items: seq<Json>): string
    decreases items, 0
  {
    if |items| == 0 then "" else "," + Write(items[0]) + WriteMoreItems(items[1..])
  }

  ghost function WriteMoreFields(fields: seq<(string, Json)>): string
    decreases fields, 0
  {
    if |fields| == 0 then "" else "," + WriteField(fields[0]) + WriteMoreFields(fields[1..])
  }

  // ---------------------------------------------------------------- writing, as loops
  // Each method puts what the function promises after what is in the buffer.

  lemma EscapeStep(text: string, k: nat)
    requires k < |text|
    ensures EscapeFrom(text, k) == (if IsPlain(text[k]) then [text[k]] else EscapeChar(text[k])) + EscapeFrom(text, k + 1)
  {
    reveal EscapeFrom;
    if IsPlain(text[k]) {
      var next := Text.SkipWhile(text, k, IsPlain);
      assert Text.SkipWhile(text, k + 1, IsPlain) == next;
      assert text[k..next] == [text[k]] + text[k + 1..next];
      assert text[k..] == [text[k]] + text[k + 1..];
    } else {
      assert text[k..k] == "";
    }
  }

  method PutString(out: Buffer<char>, text: string)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + WriteString(text)
  {
    out.Put('"');
    var n := Size(text);
    var from: uint32 := 0;
    while true
      invariant from <= n && out.Valid() && fresh(out.Own() - old(out.Own()))
      invariant out.all + EscapeFrom(text, from as nat) == old(out.all) + "\"" + EscapeFrom(text, 0)
      decreases n - from
    {
      reveal EscapeFrom;
      ghost var before := out.all;
      var i := from;
      while i < n && IsPlain(text[i])
        invariant from <= i <= n && forall k | from <= k < i :: IsPlain(text[k])
      {
        i := i + 1;
      }
      Text.SkipWhileIs(text, from as nat, i as nat, IsPlain);
      out.PutPart(text, from, i);
      if i == n {
        assert EscapeFrom(text, from as nat) == text[from..] == text[from..n];
        assert out.all == old(out.all) + "\"" + EscapeFrom(text, 0);
        break;
      }
      assert out.all == before + text[from..i];
      out.PutAll(EscapeChar(text[i]));
      from := i + 1;
      assert EscapeFrom(text, i as nat + 1) == EscapeFrom(text, from as nat);
    }
    assert out.all == old(out.all) + "\"" + EscapeFrom(text, 0);
    out.Put('"');
    assert out.all == old(out.all) + ("\"" + EscapeFrom(text, 0) + "\"");
  }

  method PutNumber(out: Buffer<char>, mantissa: int, exponent: int)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + WriteNumber(mantissa, exponent)
  {
    if exponent == 0 {
      Format.PutInt(out, mantissa);
    } else {
      out.PutAll(WriteNumber(mantissa, exponent));
    }
  }

  method PutValue(out: Buffer<char>, json: Json)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Write(json)
    decreases json, 1
  {
    match json
    case Null => out.PutAll("null");
    case Bool(value) => out.PutAll(if value then "true" else "false");
    case Number(mantissa, exponent) => PutNumber(out, mantissa, exponent);
    case String(text) => PutString(out, text);
    case Array(items) => PutArray(out, items);
    case Object(fields) => PutObject(out, fields);
  }

  method {:isolate_assertions} PutArray(out: Buffer<char>, items: seq<Json>)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Write(Array(items))
    decreases items, 0
  {
    out.Put('[');
    var n := Size(items);
    if n > 0 {
      PutValue(out, items[0]);
      ghost var whole := out.all + WriteMoreItems(items[1..]);
      for i: uint32 := 1 to n
        invariant out.Valid() && fresh(out.Own() - old(out.Own()))
        invariant whole == out.all + WriteMoreItems(items[i..])
      {
        ghost var before := out.all;
        assert items[i..][1..] == items[i + 1..];
        out.Put(',');
        PutValue(out, items[i]);
        assert out.all == before + ("," + Write(items[i]));
      }
      assert items[n..] == [];
      assert out.all == old(out.all) + "[" + Write(items[0]) + WriteMoreItems(items[1..]);
    }
    out.Put(']');
  }

  method {:isolate_assertions} PutObject(out: Buffer<char>, fields: seq<(string, Json)>)
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Write(Object(fields))
    decreases fields, 0
  {
    out.Put('{');
    var n := Size(fields);
    if n > 0 {
      PutField(out, fields[0]);
      ghost var whole := out.all + WriteMoreFields(fields[1..]);
      for i: uint32 := 1 to n
        invariant out.Valid() && fresh(out.Own() - old(out.Own()))
        invariant whole == out.all + WriteMoreFields(fields[i..])
      {
        ghost var before := out.all;
        assert fields[i..][1..] == fields[i + 1..];
        out.Put(',');
        PutField(out, fields[i]);
        assert out.all == before + ("," + WriteField(fields[i]));
      }
      assert fields[n..] == [];
      assert out.all == old(out.all) + "{" + WriteField(fields[0]) + WriteMoreFields(fields[1..]);
    }
    out.Put('}');
  }

  method PutField(out: Buffer<char>, field: (string, Json))
    requires out.Valid()
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + WriteField(field)
    decreases field, 2
  {
    PutString(out, field.0);
    out.Put(':');
    PutValue(out, field.1);
  }

  // ---------------------------------------------------------------- reading: strings
  // The functions called ...At read what starts at position `i` and return it with the position after it.

  type Read<T> = Result<(T, nat), Error>

  // The value of the four hexadecimal digits at `i`.
  function HexAt(s: string, i: nat): Option<nat> {
    if i + 4 <= |s| && forall k | i <= k < i + 4 :: Parse_.IsDigitIn(s[k], 16) then
      Some(((Parse_.DigitOf(s[i]).value * 16 + Parse_.DigitOf(s[i + 1]).value) * 16
            + Parse_.DigitOf(s[i + 2]).value) * 16 + Parse_.DigitOf(s[i + 3]).value)
    else None
  }

  // The character of the escape \uXXXX at `i`; two of them, \uD83D\uDE00, for characters beyond U+FFFF.
  function UnicodeEscapeAt(s: string, i: nat): (r: Read<char>)
    requires i + 1 < |s|
    ensures r.Success? ==> i + 1 < r.value.1 <= |s|
  {
    var unit := HexAt(s, i + 2);
    if unit.None? then Failure(InvalidEscape(i))
    else if unit.value < 0xD800 || 0xE000 <= unit.value <= 0xFFFF then Success((unit.value as char, i + 6))
    else if unit.value < 0xDC00 && i + 8 <= |s| && s[i + 6] == '\\' && s[i + 7] == 'u' then
      var low := HexAt(s, i + 8);
      if low.None? then Failure(InvalidEscape(i + 6))
      else if 0xDC00 <= low.value < 0xE000 then
        Success(((0x1_0000 + (unit.value - 0xD800) * 0x400 + (low.value - 0xDC00)) as char, i + 12))
      else Failure(InvalidEscape(i))
    else Failure(InvalidEscape(i))
  }

  // The character written by the escape whose '\' is at `i`.
  function EscapeAt(s: string, i: nat): (r: Read<char>)
    requires i < |s|
    ensures r.Success? ==> i + 1 < r.value.1 <= |s|
  {
    if i + 1 == |s| then Failure(UnexpectedEnd)
    else
      match s[i + 1]
      case '"' => Success(('"', i + 2))
      case '\\' => Success(('\\', i + 2))
      case '/' => Success(('/', i + 2))
      case 'n' => Success(('\n', i + 2))
      case 'r' => Success(('\r', i + 2))
      case 't' => Success(('\t', i + 2))
      case 'b' => Success(('\U{8}', i + 2))
      case 'f' => Success(('\U{C}', i + 2))
      case 'u' => UnicodeEscapeAt(s, i)
      case _ => Failure(InvalidEscape(i))
  }

  // The rest of a string, up to and including its closing quote; `done` is what was read of it.
  function {:tailrecursion} StringFrom(s: string, i: nat, done: string): (r: Read<string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i
  {
    var next := Text.SkipWhile(s, i, IsPlain);
    if next == |s| then Failure(UnexpectedEnd)
    else if s[next] == '"' then Success((done + s[i..next], next + 1))
    else if s[next] == '\\' then
      match EscapeAt(s, next)
      case Failure(error) => Failure(error)
      case Success((c, end)) => StringFrom(s, end, done + s[i..next] + [c])
    else Failure(UnexpectedCharacter(next))
  }

  // ---------------------------------------------------------------- reading: numbers

  function IsDecimalDigit(): char -> bool {
    Parse_.DigitsOf(10)
  }

  // One or more digits.
  function DigitsAt(s: string, i: nat): (r: Read<string>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s| && r.value.0 == s[i..r.value.1]
    ensures r.Success? ==> forall c <- r.value.0 :: Parse_.IsDigitIn(c, 10)
  {
    var end := Text.SkipWhile(s, i, IsDecimalDigit());
    if end > i + MaxDigits then Failure(TooLong(i))
    else if end > i then
      assert forall k | i <= k < end :: IsDecimalDigit()(s[k]);
      Success((s[i..end], end))
    else if i == |s| then Failure(UnexpectedEnd)
    else Failure(UnexpectedCharacter(i))
  }

  // ".digits", or nothing.
  function FractionAt(s: string, i: nat): (r: Read<string>)
    requires i <= |s|
    ensures r.Success? ==> i <= r.value.1 <= |s|
    ensures r.Success? ==> forall c <- r.value.0 :: Parse_.IsDigitIn(c, 10)
  {
    if i < |s| && s[i] == '.' then DigitsAt(s, i + 1) else Success(("", i))
  }

  // "e+digits", "e-digits", "edigits", with 'e' or 'E', or nothing.
  function ExponentAt(s: string, i: nat): (r: Read<int>)
    requires i <= |s|
    ensures r.Success? ==> i <= r.value.1 <= |s|
  {
    if i < |s| && (s[i] == 'e' || s[i] == 'E') then
      var signed := i + 1 < |s| && (s[i + 1] == '-' || s[i + 1] == '+');
      match DigitsAt(s, if signed then i + 2 else i + 1)
      case Failure(error) => Failure(error)
      case Success((digits, end)) =>
        var size: int := Parse_.ValueIn(digits, 10);
        Success((if s[i + 1] == '-' then -size else size, end))
    else Success((0, i))
  }

  // A number without its sign, as mantissa and exponent.
  function SizeAt(s: string, i: nat): (r: Read<(nat, int)>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    match DigitsAt(s, i)
    case Failure(error) => Failure(error)
    case Success((whole, wholeEnd)) =>
      if whole[0] == '0' && |whole| > 1 then Failure(UnexpectedCharacter(i + 1))   // no leading zeros
      else
        match FractionAt(s, wholeEnd)
        case Failure(error) => Failure(error)
        case Success((fraction, fractionEnd)) =>
          if |whole| + |fraction| > MaxDigits then Failure(TooLong(i)) else   // written, they are one number
          match ExponentAt(s, fractionEnd)
          case Failure(error) => Failure(error)
          case Success((exponent, end)) =>
            assert forall c <- whole + fraction :: Parse_.IsDigitIn(c, 10);
            Success(((Parse_.ValueIn(whole + fraction, 10), exponent - |fraction|), end))
  }

  function NumberAt(s: string, i: nat): (r: Read<Json>)
    requires i < |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    var negative := s[i] == '-';
    match SizeAt(s, if negative then i + 1 else i)
    case Failure(error) => Failure(error)
    case Success(((size, exponent), end)) =>
      Success((Number(if negative then -(size as int) else size, exponent), end))
  }

  // ---------------------------------------------------------------- reading: values

  predicate IsSpace(c: char) {
    c == ' ' || c == '\n' || c == '\r' || c == '\t'
  }

  function SkipSpace(s: string, i: nat): (end: nat)
    requires i <= |s|
    ensures i <= end <= |s|
    ensures end < |s| ==> !IsSpace(s[end])
  {
    Text.SkipWhile(s, i, IsSpace)
  } by method {
    if i == |s| || !IsSpace(s[i]) { return i; }   // compact JSON: nearly always
    return Text.SkipWhile(s, i, IsSpace);
  }

  function WordAt(s: string, i: nat, word: string, json: Json): (r: Read<Json>)
    requires i < |s| && |word| > 0
    ensures r.Success? ==> i < r.value.1 <= |s|
  {
    if Text.At(s, i, word) then Success((json, i + |word|)) else Failure(UnexpectedCharacter(i))
  }

  // A value that can still contain `depth` levels of arrays and objects.
  function ValueAt(s: string, i: nat, depth: nat): (r: Read<Json>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 0
  {
    if i == |s| then Failure(UnexpectedEnd)
    else if s[i] == '"' then
      match StringFrom(s, i + 1, "")
      case Failure(error) => Failure(error)
      case Success((text, end)) => Success((String(text), end))
    else if s[i] == '{' || s[i] == '[' then
      if depth == 0 then Failure(TooDeep(i))
      else
        var first := SkipSpace(s, i + 1);
        if s[i] == '[' then
          if first < |s| && s[first] == ']' then Success((Array([]), first + 1))
          else
            match ValueAt(s, first, depth - 1)
            case Failure(error) => Failure(error)
            case Success((item, end)) =>
              match ItemsFrom(s, end, depth - 1, [item])
              case Failure(error) => Failure(error)
              case Success((items, end)) => Success((Array(items), end))
        else if first < |s| && s[first] == '}' then Success((Object([]), first + 1))
        else
          match FieldAt(s, first, depth - 1)
          case Failure(error) => Failure(error)
          case Success((field, end)) =>
            match FieldsFrom(s, end, depth - 1, [field])
            case Failure(error) => Failure(error)
            case Success((fields, end)) => Success((Object(fields), end))
    else if s[i] == '-' || Parse_.IsDigit(s[i]) then NumberAt(s, i)
    else if s[i] == 't' then WordAt(s, i, "true", Bool(true))
    else if s[i] == 'f' then WordAt(s, i, "false", Bool(false))
    else if s[i] == 'n' then WordAt(s, i, "null", Null)
    else Failure(UnexpectedCharacter(i))
  }

  // What follows an item: the next one, or None for the ']'.
  function NextItem(s: string, i: nat, depth: nat): (r: Read<Option<Json>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    var comma := SkipSpace(s, i);
    if comma == |s| then Failure(UnexpectedEnd)
    else if s[comma] == ']' then Success((None, comma + 1))
    else if s[comma] != ',' then Failure(UnexpectedCharacter(comma))
    else
      match ValueAt(s, SkipSpace(s, comma + 1), depth)
      case Failure(error) => Failure(error)
      case Success((item, end)) => Success((Some(item), end))
  }

  // The rest of an array after the items in `done`, with its ']'.
  function ItemsFrom(s: string, i: nat, depth: nat, done: seq<Json>): (r: Read<seq<Json>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 2
  {
    ItemsAfter(s, NextItem(s, i, depth), depth, done)
  } by method {
    var next, items := NextItem(s, i, depth), done;
    ghost var result := ItemsAfter(s, next, depth, items);
    while next.Success? && next.value.0.Some?
      invariant next.Success? ==> i < next.value.1 <= |s|
      invariant result == ItemsAfter(s, next, depth, items)
      decreases if next.Success? then 1 + |s| - next.value.1 else 0
    {
      items := items + [next.value.0.value];
      next := NextItem(s, next.value.1, depth);
    }
    return if next.Failure? then Failure(next.error) else Success((items, next.value.1));
  }

  function ItemsAfter(s: string, next: Read<Option<Json>>, depth: nat, done: seq<Json>): (r: Read<seq<Json>>)
    requires next.Success? ==> next.value.1 <= |s|
    ensures r.Success? ==> next.Success? && next.value.1 <= r.value.1 <= |s|
    decreases if next.Success? then |s| - next.value.1 else 0, if next.Success? then 3 else 0
  {
    match next
    case Failure(error) => Failure(error)
    case Success((None, end)) => Success((done, end))
    case Success((Some(item), end)) => ItemsFrom(s, end, depth, done + [item])
  }

  // "name": value
  function FieldAt(s: string, i: nat, depth: nat): (r: Read<(string, Json)>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    if i == |s| then Failure(UnexpectedEnd)
    else if s[i] != '"' then Failure(UnexpectedCharacter(i))
    else
      match StringFrom(s, i + 1, "")
      case Failure(error) => Failure(error)
      case Success((name, nameEnd)) =>
        var colon := SkipSpace(s, nameEnd);
        if colon == |s| then Failure(UnexpectedEnd)
        else if s[colon] != ':' then Failure(UnexpectedCharacter(colon))
        else
          match ValueAt(s, SkipSpace(s, colon + 1), depth)
          case Failure(error) => Failure(error)
          case Success((json, end)) => Success(((name, json), end))
  }

  // What follows a field: the next one, or None for the '}'.
  function NextField(s: string, i: nat, depth: nat): (r: Read<Option<(string, Json)>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 1
  {
    var comma := SkipSpace(s, i);
    if comma == |s| then Failure(UnexpectedEnd)
    else if s[comma] == '}' then Success((None, comma + 1))
    else if s[comma] != ',' then Failure(UnexpectedCharacter(comma))
    else
      match FieldAt(s, SkipSpace(s, comma + 1), depth)
      case Failure(error) => Failure(error)
      case Success((field, end)) => Success((Some(field), end))
  }

  // The rest of an object after the fields in `done`, with its '}'.
  function FieldsFrom(s: string, i: nat, depth: nat, done: seq<(string, Json)>): (r: Read<seq<(string, Json)>>)
    requires i <= |s|
    ensures r.Success? ==> i < r.value.1 <= |s|
    decreases |s| - i, 2
  {
    FieldsAfter(s, NextField(s, i, depth), depth, done)
  } by method {
    var next, fields := NextField(s, i, depth), done;
    ghost var result := FieldsAfter(s, next, depth, fields);
    while next.Success? && next.value.0.Some?
      invariant next.Success? ==> i < next.value.1 <= |s|
      invariant result == FieldsAfter(s, next, depth, fields)
      decreases if next.Success? then 1 + |s| - next.value.1 else 0
    {
      fields := fields + [next.value.0.value];
      next := NextField(s, next.value.1, depth);
    }
    return if next.Failure? then Failure(next.error) else Success((fields, next.value.1));
  }

  function FieldsAfter(s: string, next: Read<Option<(string, Json)>>, depth: nat, done: seq<(string, Json)>)
    : (r: Read<seq<(string, Json)>>)
    requires next.Success? ==> next.value.1 <= |s|
    ensures r.Success? ==> next.Success? && next.value.1 <= r.value.1 <= |s|
    decreases if next.Success? then |s| - next.value.1 else 0, if next.Success? then 3 else 0
  {
    match next
    case Failure(error) => Failure(error)
    case Success((None, end)) => Success((done, end))
    case Success((Some(field), end)) => FieldsFrom(s, end, depth, done + [field])
  }

  // One JSON value with nothing but white space around it.
  function Parse(s: string): (r: Result<Json, Error>) {
    WholeText(s)
  } by method {
    var n := Size(s);
    var start := AfterSpace(s, n, 0);
    var ok, json, end := ReadValue(s, n, start, MaxDepth as uint32);
    if ok {
      end := AfterSpace(s, n, end);
      return if end == n then Success(json) else Failure(UnexpectedCharacter(end as nat));
    }
    return WholeText(s);   // which error it is
  }

  function WholeText(s: string): Result<Json, Error> {
    match ValueAt(s, SkipSpace(s, 0), MaxDepth)
    case Failure(error) => Failure(error)
    case Success((json, end)) =>
      var after := SkipSpace(s, end);
      if after == |s| then Success(json) else Failure(UnexpectedCharacter(after))
  }

  // ---------------------------------------------------------------- reading, as loops
  // The same as the functions above, in machine integers: `n` is |s|. When `ok`, the rest is what the function returns. When not, there
  // was an error or something unusual, and the function has to say what.

  method AfterSpace(s: string, n: uint32, i: uint32) returns (end: uint32)
    requires i <= n && n as nat == |s| <= Most
    ensures i <= end <= n && end as nat == SkipSpace(s, i as nat)
  {
    end := i;
    while end < n && IsSpace(s[end])
      invariant i <= end <= n && forall k | i <= k < end :: IsSpace(s[k])
    {
      end := end + 1;
    }
    Text.SkipWhileIs(s, i as nat, end as nat, IsSpace);
  }

  method ReadString(s: string, n: uint32, i: uint32) returns (ok: bool, text: string, end: uint32)
    requires i <= n && n as nat == |s| <= Most
    ensures ok ==> StringFrom(s, i as nat, "") == Success((text, end as nat))
  {
    var quote := i;
    while quote < n && IsPlain(s[quote])
      invariant i <= quote <= n && forall k | i <= k < quote :: IsPlain(s[k])
    {
      quote := quote + 1;
    }
    Text.SkipWhileIs(s, i as nat, quote as nat, IsPlain);
    if quote < n && s[quote] == '"' {
      assert "" + s[i..quote] == s[i..quote];
      return true, s[i..quote], quote + 1;
    }
    ok, text, end := ReadEscapedString(s, n, i);
  }

  // Any string, piece by piece: what is plain, and then an escape.
  method {:isolate_assertions} ReadEscapedString(s: string, n: uint32, i: uint32) returns (ok: bool, text: string, end: uint32)
    requires i <= n && n as nat == |s| <= Most
    ensures ok ==> StringFrom(s, i as nat, "") == Success((text, end as nat))
  {
    var out := new Buffer<char>();
    var from := i;
    text, end := "", i;
    while true
      invariant i <= from <= n && out.Valid() && fresh(out.Own())
      invariant StringFrom(s, i as nat, "") == StringFrom(s, from as nat, out.all)
      decreases n - from
    {
      ghost var done := out.all;
      end := from;
      while end < n && IsPlain(s[end])
        invariant from <= end <= n && out.Valid() && fresh(out.Own()) && forall k | from <= k < end :: IsPlain(s[k])
        invariant out.all == done + s[from..end]
      {
        assert s[from..end + 1] == s[from..end] + [s[end]];
        out.Put(s[end]);
        end := end + 1;
      }
      Text.SkipWhileIs(s, from as nat, end as nat, IsPlain);
      if end == n || (s[end] != '"' && s[end] != '\\') { return false, "", end; }
      if s[end] == '"' {
        text := out.Contents();
        return true, text, end + 1;
      }
      var c := if end + 1 < n then SimpleEscape(s[end + 1]) else ' ';
      if c != ' ' {
        out.Put(c);
        from := end + 2;
      } else {
        match EscapeAt(s, end as nat)
        case Failure(_) => return false, "", end;
        case Success((other, after)) =>
          out.Put(other);
          from := after as uint32;
      }
    }
  }

  // The character that a letter after '\' stands for, for the usual ones; ' ' for all others.
  function SimpleEscape(letter: char): char {
    match letter
    case '"' => '"'
    case '\\' => '\\'
    case '/' => '/'
    case 'n' => '\n'
    case 'r' => '\r'
    case 't' => '\t'
    case _ => ' '
  }

  lemma OneMoreDigit(digits: string, c: char)
    requires (forall d <- digits :: Parse_.IsDigitIn(d, 10)) && Parse_.IsDigit(c)
    ensures forall d <- digits + [c] :: Parse_.IsDigitIn(d, 10)
    ensures Parse_.ValueIn(digits + [c], 10) == Parse_.ValueIn(digits, 10) * 10 + Parse_.SmallDigit(c) as nat
  {
    var all := digits + [c];
    Parse_.ValueStep(all, |digits|, 10);
    assert all[..|digits|] == digits && all[..|digits| + 1] == all;
  }

  // The digits from `i` on, after a number `before` that is in `small`.
  method {:isolate_assertions} ReadDigits(s: string, n: uint32, i: uint32, ghost before: string, start: uint64) returns (small: uint64, end: uint32)
    requires i <= n && n as nat == |s| <= Most
    requires (forall c <- before :: Parse_.IsDigitIn(c, 10)) && start as nat == Parse_.ValueIn(before, 10)
    ensures i <= end <= n && forall c <- before + s[i..end] :: Parse_.IsDigitIn(c, 10)
    ensures small as nat == Parse_.ValueIn(before + s[i..end], 10)
  {
    hide Parse_.ValueIn, Parse_.IsDigitIn;
    var value, at := start, i;
    assert before + s[i..i] == before;
    while at < n && Parse_.IsDigit(s[at]) && value <= 100_000_000_000_000_000
      invariant i <= at <= n && forall c <- before + s[i..at] :: Parse_.IsDigitIn(c, 10)
      invariant value as nat == Parse_.ValueIn(before + s[i..at], 10)
    {
      OneMore(s, i as nat, at as nat);
      assert before + s[i..at + 1] == before + s[i..at] + [s[at]];
      OneMoreDigit(before + s[i..at], s[at]);
      value, at := value * 10 + Parse_.SmallDigit(s[at]) as uint64, at + 1;
    }
    return value, at;
  }

  // Most numbers: 12, -3, 12.50. For the others it asks NumberAt.
  method {:isolate_assertions} ReadNumber(s: string, n: uint32, i: uint32) returns (ok: bool, json: Json, end: uint32)
    requires i < n && n as nat == |s| <= Most
    ensures ok ==> NumberAt(s, i as nat) == Success((json, end as nat))
  {
    hide NumberAt, Parse_.ValueIn, Parse_.IsDigitIn;
    assert Parse_.ValueIn("", 10) == 0 by { reveal Parse_.ValueIn; }
    var negative := s[i] == '-';
    var first := if negative then i + 1 else i;
    var size, point := ReadDigits(s, n, first, "", 0);
    assert "" + s[first..point] == s[first..point] == s[first..point] + "";
    var exponent := 0;
    end := point;
    if point < n && s[point] == '.' {
      size, end := ReadDigits(s, n, point + 1, s[first..point], size);
      exponent := -((end - point - 1) as int);
    }
    var usual := point > first && (point == first + 1 || s[first] != '0') && end != point + 1 && end - first <= MaxDigits as uint32
      && (end == n || !(Parse_.IsDigit(s[end]) || s[end] == '.' || s[end] == 'e' || s[end] == 'E'));
    if usual {
      ghost var digits := if point < end then s[point + 1..end] else "";
      UsualNumber(s, i as nat, first as nat, point as nat, end as nat, digits);
      return true, Number(if negative then -(size as int) else size as int, exponent), end;
    }
    match NumberAt(s, i as nat)
    case Failure(_) => return false, Null, end;
    case Success((number, after)) => return true, number, after as uint32;
  }

  // s[first..point] are the digits before the point, `digits` those after it.
  lemma {:isolate_assertions} UsualNumber(s: string, i: nat, first: nat, point: nat, end: nat, digits: string)
    requires i <= first < point <= end <= |s| && i < |s| && first == (if s[i] == '-' then i + 1 else i) && end - first <= MaxDigits
    requires point == first + 1 || s[first] != '0'
    requires if point == end then digits == "" else s[point] == '.' && point + 1 < end && digits == s[point + 1..end]
    requires forall c <- s[first..point] + digits :: Parse_.IsDigitIn(c, 10)
    requires end < |s| ==> !Parse_.IsDigit(s[end]) && s[end] != '.' && s[end] != 'e' && s[end] != 'E'
    ensures NumberAt(s, i) == (var size := Parse_.ValueIn(s[first..point] + digits, 10);
                               Success((Number(if s[i] == '-' then -(size as int) else size, -|digits|), end)))
  {
    var whole := s[first..point];
    assert forall c <- whole :: c in whole + digits;
    assert forall c <- digits :: c in whole + digits;
    DigitsAre(s, first, point);
    if point < end { DigitsAre(s, point + 1, end); }
    SizeAtParts(s, first, whole, point, digits, end, 0, end);
  }

  lemma DigitsAre(s: string, i: nat, end: nat)
    requires i < end <= |s| && end - i <= MaxDigits && forall c <- s[i..end] :: Parse_.IsDigitIn(c, 10)
    requires end < |s| ==> !Parse_.IsDigit(s[end])
    ensures DigitsAt(s, i) == Success((s[i..end], end))
  {
    forall k | i <= k < end ensures IsDecimalDigit()(s[k]) { assert s[k] == s[i..end][k - i]; }
    Text.SkipWhileIs(s, i, end, IsDecimalDigit());
  }

  method ReadValue(s: string, n: uint32, i: uint32, depth: uint32) returns (ok: bool, json: Json, end: uint32)
    requires i <= n && n as nat == |s| <= Most
    ensures ok ==> ValueAt(s, i as nat, depth as nat) == Success((json, end as nat))
    decreases n - i, 1
  {
    if i == n { return false, Null, i; }
    var c := s[i];
    if c == '"' {
      var text;
      ok, text, end := ReadString(s, n, i + 1);
      return ok, String(text), end;
    }
    if c == '{' { ok, json, end := ReadObject(s, n, i, depth); return; }
    if c == '[' { ok, json, end := ReadArray(s, n, i, depth); return; }
    if c == '-' || Parse_.IsDigit(c) { ok, json, end := ReadNumber(s, n, i); return; }
    match ValueAt(s, i as nat, depth as nat)   // true, false or null
    case Failure(_) => return false, Null, i;
    case Success((word, after)) => return true, word, after as uint32;
  }

  method {:isolate_assertions} ReadArray(s: string, n: uint32, i: uint32, depth: uint32) returns (ok: bool, json: Json, end: uint32)
    requires i < n && n as nat == |s| <= Most && s[i] == '['
    ensures ok ==> ValueAt(s, i as nat, depth as nat) == Success((json, end as nat))
    decreases n - i, 0
  {
    if depth == 0 { return false, Null, i; }
    end := AfterSpace(s, n, i + 1);
    if end < n && s[end] == ']' { return true, Array([]), end + 1; }
    var item;
    ok, item, end := ReadValue(s, n, end, depth - 1);
    if !ok { return false, Null, end; }
    var items := new Buffer<Json>(4);
    items.Put(item);
    assert items.all == [item];
    ghost var whole := ItemsFrom(s, end as nat, depth as nat - 1, [item]);
    while true
      invariant i < end <= n && items.Valid() && fresh(items.Own())
      invariant whole == ItemsFrom(s, end as nat, depth as nat - 1, items.all)
      decreases n - end
    {
      ghost var from, done := end as nat, items.all;
      end := AfterSpace(s, n, end);
      if end == n { return false, Null, end; }
      if s[end] == ']' {
        assert NextItem(s, from, depth as nat - 1) == Success((None, end as nat + 1));
        var all := items.Contents();
        return true, Array(all), end + 1;
      }
      if s[end] != ',' { return false, Null, end; }
      end := AfterSpace(s, n, end + 1);
      ok, item, end := ReadValue(s, n, end, depth - 1);
      if !ok { return false, Null, end; }
      assert NextItem(s, from, depth as nat - 1) == Success((Some(item), end as nat));
      items.Put(item);
    }
  }

  method {:isolate_assertions} ReadObject(s: string, n: uint32, i: uint32, depth: uint32) returns (ok: bool, json: Json, end: uint32)
    requires i < n && n as nat == |s| <= Most && s[i] == '{'
    ensures ok ==> ValueAt(s, i as nat, depth as nat) == Success((json, end as nat))
    decreases n - i, 0
  {
    if depth == 0 { return false, Null, i; }
    end := AfterSpace(s, n, i + 1);
    if end < n && s[end] == '}' { return true, Object([]), end + 1; }
    var name, value;
    ok, name, value, end := ReadField(s, n, end, depth - 1);
    if !ok { return false, Null, i; }
    var fields := new Buffer<(string, Json)>(4);
    fields.Put((name, value));
    assert fields.all == [(name, value)];
    ghost var whole := FieldsFrom(s, end as nat, depth as nat - 1, [(name, value)]);
    while true
      invariant i < end <= n && fields.Valid() && fresh(fields.Own())
      invariant whole == FieldsFrom(s, end as nat, depth as nat - 1, fields.all)
      decreases n - end
    {
      ghost var from, done := end as nat, fields.all;
      end := AfterSpace(s, n, end);
      if end == n { return false, Null, end; }
      if s[end] == '}' {
        assert NextField(s, from, depth as nat - 1) == Success((None, end as nat + 1));
        var all := fields.Contents();
        return true, Object(all), end + 1;
      }
      if s[end] != ',' { return false, Null, end; }
      end := AfterSpace(s, n, end + 1);
      ok, name, value, end := ReadField(s, n, end, depth - 1);
      if !ok { return false, Null, i; }
      assert NextField(s, from, depth as nat - 1) == Success((Some((name, value)), end as nat));
      fields.Put((name, value));
    }
  }

  method ReadField(s: string, n: uint32, i: uint32, depth: uint32) 
    returns (ok: bool, name: string, json: Json, end: uint32)
    requires i <= n && n as nat == |s| <= Most
    ensures ok ==> FieldAt(s, i as nat, depth as nat) == Success(((name, json), end as nat))
    decreases n - i, 2
  {
    if i == n || s[i] != '"' { return false, "", Null, i; }
    json := Null;
    ok, name, end := ReadString(s, n, i + 1);
    if !ok { return; }
    end := AfterSpace(s, n, end);
    if end == n || s[end] != ':' { return false, name, json, end; }
    end := AfterSpace(s, n, end + 1);
    ok, json, end := ReadValue(s, n, end, depth);
  }

  // ---------------------------------------------------------------- from JSON to your datatypes

  type Decoder<T> = Json -> Result<T, Error>

  function OfInt(n: int): Json {
    Number(n, 0)
  }

  // `n` divided by ten `places` times, exactly: OfDecimal(1250, 2) is 12.50.
  function OfDecimal(n: int, places: nat): Json {
    Number(n, -(places as int))
  }

  function AsBool(json: Json): Result<bool, Error> {
    if json.Bool? then Success(json.value) else Failure(WrongKind([], BoolKind))
  }

  function AsString(json: Json): Result<string, Error> {
    if json.String? then Success(json.text) else Failure(WrongKind([], StringKind))
  }

  // A number without decimals, however it is written: 12, 12.0 and 1.2e1 are all 12. Numbers with an
  // exponent beyond 1000 are refused: "1e1000000000" is a short text and a number of 400 MB.
  function AsInt(json: Json): Result<int, Error> {
    match json
    case Number(mantissa, exponent) =>
      if exponent == 0 || mantissa == 0 then Success(mantissa)
      else if !(-1000 <= exponent <= 1000) then Failure(OutOfRange([]))
      else if exponent > 0 then Success(mantissa * Parse_.Power(10, exponent))
      else
        var p := Parse_.Power(10, -exponent);
        if mantissa % p == 0 then Success(mantissa / p) else Failure(WrongKind([], IntegerKind))
    case _ => Failure(WrongKind([], IntegerKind))
  }

  function AsNat(json: Json): Result<nat, Error> {
    match AsInt(json)
    case Failure(error) => Failure(error)
    case Success(n) => if n < 0 then Failure(OutOfRange([])) else Success(n)
  }

  // Numbers times ten `places` times, exactly: AsDecimal(2) reads 12.5 as 1250, and refuses 0.001. For
  // amounts kept as a whole number of cents and the like; there are no floating-point numbers here.
  function AsDecimal(places: nat): Decoder<int> {
    (json: Json) => ScaledInt(json, places)
  }

  function ScaledInt(json: Json, places: nat): Result<int, Error> {
    if !json.Number? then Failure(WrongKind([], DecimalKind(places)))
    else
      match AsInt(Number(json.mantissa, json.exponent + places))
      case Failure(WrongKind(path, _)) => Failure(WrongKind(path, DecimalKind(places)))
      case r => r
  }

  // The fields of an object, in order.
  function AsObject(json: Json): Result<seq<(string, Json)>, Error> {
    if json.Object? then Success(json.fields) else Failure(WrongKind([], ObjectKind))
  }

  // The same number without zeros at the end of its mantissa, so that equal numbers are equal values:
  // 500, 500.0 and 5e2 are all Number(5, 2). Other values stay as they are, also the numbers inside them.
  function Simplest(json: Json): Json {
    if json.Number? then SimplestNumber(json.mantissa, json.exponent) else json
  }

  function {:tailrecursion} SimplestNumber(mantissa: int, exponent: int): Json
    decreases if mantissa < 0 then -mantissa else mantissa
  {
    if mantissa == 0 then Number(0, 0)
    else if mantissa % 10 == 0 then SimplestNumber(mantissa / 10, exponent + 1)
    else Number(mantissa, exponent)
  }

  // Puts the errors of a part where the part is.
  function Under<T>(step: Step, r: Result<T, Error>): Result<T, Error> {
    match r
    case Failure(Missing(path)) => Failure(Missing([step] + path))
    case Failure(WrongKind(path, expected)) => Failure(WrongKind([step] + path, expected))
    case Failure(OutOfRange(path)) => Failure(OutOfRange([step] + path))
    case _ => r
  }

  // The value of the first field called `name`.
  function Get(fields: seq<(string, Json)>, name: string): (r: Option<Json>)
    ensures r.Some? ==> (name, r.value) in fields
    ensures r.None? ==> forall field <- fields :: field.0 != name
  {
    if |fields| == 0 then None
    else if fields[0].0 == name then Some(fields[0].1)
    else Get(fields[1..], name)
  } by method {
    for i := 0 to |fields|
      invariant Get(fields, name) == Get(fields[i..], name)
    {
      assert fields[i..][1..] == fields[i + 1..];
      if fields[i].0 == name { return Some(fields[i].1); }
    }
    return None;
  }

  // The field `name` of an object, read with `decoder`: Field(json, "age", AsNat).
  function Field<T>(json: Json, name: string, decoder: Decoder<T>): Result<T, Error> {
    if !json.Object? then Failure(WrongKind([], ObjectKind))
    else
      match Get(json.fields, name)
      case None => Failure(Missing([Key(name)]))
      case Some(value) => Under(Key(name), decoder(value))
  }

  // None when the field is missing or null.
  function OptionalField<T>(json: Json, name: string, decoder: Decoder<T>): Result<Option<T>, Error> {
    if !json.Object? then Failure(WrongKind([], ObjectKind))
    else
      match Get(json.fields, name)
      case None => Success(None)
      case Some(Null) => Success(None)
      case Some(value) =>
        match Under(Key(name), decoder(value))
        case Failure(error) => Failure(error)
        case Success(x) => Success(Some(x))
  }

  // An array whose items are all read with `decoder`.
  function AsList<T>(json: Json, decoder: Decoder<T>): Result<seq<T>, Error> {
    if json.Array? then DecodeItems(json.items, decoder, 0, []) else Failure(WrongKind([], ArrayKind))
  }

  function {:tailrecursion} DecodeItems<T>(items: seq<Json>, decoder: Decoder<T>, i: nat, done: seq<T>)
    : Result<seq<T>, Error>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Success(done)
    else
      match Under(Index(i), decoder(items[i]))
      case Failure(error) => Failure(error)
      case Success(x) => DecodeItems(items, decoder, i + 1, done + [x])
  }

  // ---------------------------------------------------------------- codecs

  // The two directions of a datatype together. Prove Correct for yours and DecodeEncode follows.
  datatype Codec<!T> = Codec(encode: T -> Json, decode: Decoder<T>)

  ghost predicate Correct<T(!new)>(codec: Codec<T>) {
    forall x: T :: codec.decode(codec.encode(x)) == Success(x)
  }

  function Bools(): Codec<bool> { Codec((b: bool) => Bool(b), AsBool) }
  function Ints(): Codec<int> { Codec(OfInt, AsInt) }
  function Nats(): Codec<nat> { Codec((n: nat) => OfInt(n), AsNat) }
  function Decimals(places: nat): Codec<int> { Codec((n: int) => OfDecimal(n, places), AsDecimal(places)) }
  function Strings(): Codec<string> { Codec((s: string) => String(s), AsString) }

  function EncodeItems<T>(xs: seq<T>, encode: T -> Json): Json {
    Array(seq(|xs|, i requires 0 <= i < |xs| => encode(xs[i])))
  }

  function ListOf<T>(codec: Codec<T>): Codec<seq<T>> {
    Codec((xs: seq<T>) => EncodeItems(xs, codec.encode), (json: Json) => AsList(json, codec.decode))
  }

  function EncodeOption<T>(x: Option<T>, encode: T -> Json): Json {
    if x.Some? then encode(x.value) else Null
  }

  function DecodeOption<T>(json: Json, decode: Decoder<T>): Result<Option<T>, Error> {
    if json.Null? then Success(None)
    else
      match decode(json)
      case Failure(error) => Failure(error)
      case Success(x) => Success(Some(x))
  }

  // None is null. Correct only for a codec that never writes null itself, so not for an option of an option.
  function OptionOf<T>(codec: Codec<T>): Codec<Option<T>> {
    Codec((x: Option<T>) => EncodeOption(x, codec.encode), (json: Json) => DecodeOption(json, codec.decode))
  }

  function Encode<T>(codec: Codec<T>, x: T): string {
    Write(codec.encode(x))
  }

  function Decode<T>(codec: Codec<T>, text: string): Result<T, Error> {
    match Parse(text)
    case Failure(error) => Failure(error)
    case Success(json) => codec.decode(json)
  }

  // ---------------------------------------------------------------- errors as text

  // "users[2].name"
  function DescribePath(path: seq<Step>): string {
    if |path| == 0 then ""
    else
      (if path[0].Key? then path[0].name else "[" + Format.Nat(path[0].index) + "]")
      + (if |path| > 1 && path[1].Key? then "." else "") + DescribePath(path[1..])
  }

  function DescribeKind(kind: Kind): string {
    match kind
    case BoolKind => "true or false"
    case IntegerKind => "a whole number"
    case DecimalKind(places) => "a number with at most " + Format.Nat(places) + " decimals"
    case StringKind => "a string"
    case ArrayKind => "an array"
    case ObjectKind => "an object"
  }

  function Describe(error: Error): string {
    match error
    case UnexpectedEnd => "the JSON text ends too early"
    case UnexpectedCharacter(position) => "unexpected character at position " + Format.Nat(position)
    case InvalidEscape(position) => "invalid escape at position " + Format.Nat(position)
    case TooDeep(position) => "too many nested arrays or objects at position " + Format.Nat(position)
    case TooLong(position) => "too many digits at position " + Format.Nat(position)
    case Missing(path) => DescribePath(path) + " is missing"
    case WrongKind(path, expected) =>
      (if path == [] then "the value" else DescribePath(path)) + " must be " + DescribeKind(expected)
    case OutOfRange(path) => (if path == [] then "the value" else DescribePath(path)) + " is out of range"
  }

  // ---------------------------------------------------------------- lemmas: strings

  lemma EscapeAtEscapeChar(s: string, i: nat, c: char)
    requires !IsPlain(c) && Text.At(s, i, EscapeChar(c))
    ensures i < |s| && EscapeAt(s, i) == Success((c, i + |EscapeChar(c)|))
  {
    var e := EscapeChar(c);
    assert forall k | 0 <= k < |e| :: s[i + k] == s[i..i + |e|][k] == e[k];
    if c != '"' && c != '\\' && c != '\n' && c != '\r' && c != '\t' {
      var n := c as nat;
      var digits := Format.FixedIn(n, 4, 16);
      assert n < 32;
      FourDigits(n);
      assert e[0] == '\\' && e[1] == 'u';
      assert forall k | 0 <= k < 4 :: e[2 + k] == digits[k];
      assert forall k | 0 <= k < 4 :: s[i + 2 + k] == digits[k];
      assert Parse_.DigitOf('0') == Some(0);
      assert Parse_.DigitOf(digits[2]) == Some(n / 16) && Parse_.DigitOf(digits[3]) == Some(n % 16);
      assert s[i + 2] == '0' && s[i + 3] == '0' && s[i + 4] == digits[2] && s[i + 5] == digits[3];
      assert forall k | i + 2 <= k < i + 6 :: Parse_.IsDigitIn(s[k], 16);
      assert HexAt(s, i + 2) == Some(n);
    }
  }

  lemma FourDigits(n: nat)
    requires n < 32
    ensures Format.FixedIn(n, 4, 16) == ['0', '0', Format.DigitChar(n / 16), Format.DigitChar(n % 16)]
  {
    assert Format.FixedIn(n, 4, 16) == Format.FixedIn(n / 16, 3, 16) + [Format.DigitChar(n % 16)];
    assert n / 16 < 16;
    assert Format.FixedIn(n / 16, 3, 16) == Format.FixedIn(0, 2, 16) + [Format.DigitChar(n / 16)];
    Format.FixedInOfZero(2, 16);
  }

  // One step of StringFrom, over plain characters and one escape.
  lemma StringFromStep(s: string, i: nat, done: string, at: nat, c: char, end: nat)
    requires i <= at < |s| && Text.SkipWhile(s, i, IsPlain) == at && s[at] == '\\'
    requires EscapeAt(s, at) == Success((c, end))
    ensures StringFrom(s, i, done) == StringFrom(s, end, done + s[i..at] + [c])
  {}

  lemma StringFromEnd(s: string, i: nat, done: string, at: nat)
    requires i <= at < |s| && Text.SkipWhile(s, i, IsPlain) == at && s[at] == '"'
    ensures StringFrom(s, i, done) == Success((done + s[i..at], at + 1))
  {}

  // Where the pieces of an escaped text are: plain characters, one escape, the rest.
  lemma EscapedParts(s: string, i: nat, text: string, k: nat, next: nat)
    requires k <= next < |text| && Text.At(s, i, EscapeFrom(text, k) + "\"")
    requires next == Text.SkipWhile(text, k, IsPlain)
    ensures var at, e := i + next - k, |EscapeChar(text[next])|;
            Text.At(s, i, text[k..next]) && Text.At(s, at, EscapeChar(text[next]))
            && Text.At(s, at + e, EscapeFrom(text, next + 1) + "\"")
            && |EscapeFrom(text, k)| == next - k + e + |EscapeFrom(text, next + 1)|
  {
    reveal EscapeFrom;
    var plain, e, rest := text[k..next], EscapeChar(text[next]), EscapeFrom(text, next + 1) + "\"";
    assert EscapeFrom(text, k) + "\"" == plain + (e + rest);
    Text.AtConcat(s, i, plain, e + rest);
    Text.AtConcat(s, i + |plain|, e, rest);
  }

  // Reading a string up to its closing quote undoes the escapes.
  lemma {:isolate_assertions} StringFromEscape(s: string, i: nat, done: string, text: string, k: nat)
    requires k <= |text| && Text.At(s, i, EscapeFrom(text, k) + "\"")
    ensures i <= |s|
    ensures StringFrom(s, i, done) == Success((done + text[k..], i + |EscapeFrom(text, k)| + 1))
    decreases |text| - k
  {
    var next := Text.SkipWhile(text, k, IsPlain);
    if next == |text| {
      StringFromPlain(s, i, done, text, k);
    } else {
      var c := text[next];
      var at, plain := i + next - k, text[k..next];
      EscapedParts(s, i, text, k, next);
      EscapeAtEscapeChar(s, at, c);
      FirstCharacter(s, at, EscapeChar(c));
      assert forall x <- plain :: IsPlain(x);
      Text.SkipWhileAt(s, i, plain, IsPlain);
      StringFromStep(s, i, done, at, c, at + |EscapeChar(c)|);
      StringFromEscape(s, at + |EscapeChar(c)|, done + plain + [c], text, next + 1);
      JoinedText(done, text, k, next);
      var length, more := |EscapeFrom(text, k)|, |EscapeFrom(text, next + 1)|;
      assert at + |EscapeChar(c)| + more + 1 == i + length + 1;
      assert StringFrom(s, i, done) == Success((done + text[k..], i + length + 1));
    }
  }

  lemma JoinedText(done: string, text: string, k: nat, next: nat)
    requires k <= next < |text|
    ensures done + text[k..next] + [text[next]] + text[next + 1..] == done + text[k..]
  {}

  lemma StringFromPlain(s: string, i: nat, done: string, text: string, k: nat)
    requires k <= |text| && Text.At(s, i, EscapeFrom(text, k) + "\"")
    requires Text.SkipWhile(text, k, IsPlain) == |text|
    ensures i <= |s|
    ensures StringFrom(s, i, done) == Success((done + text[k..], i + |EscapeFrom(text, k)| + 1))
  {
    reveal EscapeFrom;
    var plain := text[k..];
    assert EscapeFrom(text, k) == plain;
    Text.AtConcat(s, i, plain, "\"");
    var at := i + |plain|;
    FirstCharacter(s, at, "\"");
    assert forall x <- plain :: IsPlain(x);
    Text.SkipWhileAt(s, i, plain, IsPlain);
    StringFromEnd(s, i, done, at);
  }

  // The string that WriteString wrote at `i`.
  lemma StringFromWriteString(s: string, i: nat, text: string)
    requires Text.At(s, i, WriteString(text))
    ensures i < |s| && s[i] == '"'
    ensures StringFrom(s, i + 1, "") == Success((text, i + |WriteString(text)|))
  {
    var body := EscapeFrom(text, 0) + "\"";
    assert WriteString(text) == "\"" + body;
    Text.AtConcat(s, i, "\"", body);
    assert s[i] == s[i..i + 1][0];
    StringFromEscape(s, i + 1, "", text, 0);
    assert "" + text[0..] == text;
  }

  // ---------------------------------------------------------------- lemmas: numbers

  // What follows a value inside an array or object, or the end.
  predicate EndsAt(s: string, i: nat) {
    i == |s| || (i < |s| && (s[i] == ',' || s[i] == ']' || s[i] == '}'))
  }

  lemma DigitsAtText(s: string, i: nat, digits: string)
    requires 0 < |digits| <= MaxDigits && Text.At(s, i, digits)
    requires forall c <- digits :: Parse_.IsDigitIn(c, 10)
    requires i + |digits| < |s| ==> !Parse_.IsDigitIn(s[i + |digits|], 10)
    ensures DigitsAt(s, i) == Success((digits, i + |digits|))
  {
    assert forall c <- digits :: IsDecimalDigit()(c);
    Text.SkipWhileAt(s, i, digits, IsDecimalDigit());
  }

  lemma ValueOfNat(n: nat)
    ensures forall c <- Format.Nat(n) :: Parse_.IsDigitIn(c, 10)
    ensures Parse_.ValueIn(Format.Nat(n), 10) == n
    ensures |Format.Nat(n)| > 1 ==> Format.Nat(n)[0] != '0'
  {
    Format.ParseNat(n);
  }

  // A smaller number has no more digits.
  lemma FewerDigits(small: nat, large: nat)
    requires small <= large
    ensures |Format.Nat(small)| <= |Format.Nat(large)|
  {
    if small >= 10 { FewerDigits(small / 10, large / 10); }
  }

  lemma ExponentAtWrite(s: string, i: nat, exponent: int)
    requires Text.At(s, i, "e" + Format.Int(exponent))
    requires EndsAt(s, i + 1 + |Format.Int(exponent)|) && HasFewDigits(exponent)
    ensures ExponentAt(s, i) == Success((exponent, i + 1 + |Format.Int(exponent)|))
  {
    var text := Format.Int(exponent);
    Text.AtConcat(s, i, "e", text);
    assert s[i] == s[i..i + 1][0];
    var size: nat := if exponent < 0 then -exponent else exponent;
    var digits := Format.Nat(size);
    ValueOfNat(size);
    assert s[i + 1] == s[i + 1..i + 1 + |text|][0] == text[0];
    if exponent < 0 {
      assert text == "-" + digits;
      Text.AtConcat(s, i + 1, "-", digits);
      DigitsAtText(s, i + 2, digits);
    } else {
      assert text == digits;
      assert digits[0] in digits;
      DigitsAtText(s, i + 1, digits);
    }
  }

  lemma SizeAtParts(s: string, i: nat, whole: string, e1: nat, fraction: string, e2: nat, exponent: int, end: nat)
    requires i <= e1 <= e2 <= |s| && DigitsAt(s, i) == Success((whole, e1)) && (|whole| > 1 ==> whole[0] != '0')
    requires FractionAt(s, e1) == Success((fraction, e2)) && ExponentAt(s, e2) == Success((exponent, end))
    requires |whole| + |fraction| <= MaxDigits
    ensures forall c <- whole + fraction :: Parse_.IsDigitIn(c, 10)
    ensures SizeAt(s, i) == Success(((Parse_.ValueIn(whole + fraction, 10), exponent - |fraction|), end))
  {}

  lemma SizeAtWrite(s: string, i: nat, size: nat, exponent: int)
    requires HasFewDigits(size) && HasFewDigits(exponent)
    requires Text.At(s, i, WriteSize(size, exponent))
    requires EndsAt(s, i + |WriteSize(size, exponent)|)
    ensures SizeAt(s, i) == Success(((size, exponent), i + |WriteSize(size, exponent)|))
  {
    if exponent == 0 {
      var text := Format.Nat(size);
      ValueOfNat(size);
      DigitsAtText(s, i, text);
      assert text + "" == text;
      SizeAtParts(s, i, text, i + |text|, "", i + |text|, 0, i + |text|);
    } else if -20 <= exponent < 0 {
      DecimalAtWrite(s, i, size, exponent);
    } else {
      ScientificAtWrite(s, i, size, exponent);
    }
  }

  lemma DecimalAtWrite(s: string, i: nat, size: nat, exponent: int)
    requires -20 <= exponent < 0 && HasFewDigits(size)
    requires Text.At(s, i, WriteSize(size, exponent)) && EndsAt(s, i + |WriteSize(size, exponent)|)
    ensures SizeAt(s, i) == Success(((size, exponent), i + |WriteSize(size, exponent)|))
  {
    var places: nat := -exponent;
    Format.QuotientBounds(size, Parse_.Power(10, places));
    var whole, fraction := WholePart(size, places), FractionPart(size, places);
    assert WriteSize(size, exponent) == whole + "." + fraction == whole + ("." + fraction);
    ValueOfParts(size, places);
    FewerDigits(size / Parse_.Power(10, places), size) by {
      if size > 0 && size / Parse_.Power(10, places) > size { assert Parse_.Power(10, places) == 1; }
    }
    if size / Parse_.Power(10, places) > 0 { DigitsBeforePoint(size, places); }
    PartsAt(s, i, whole, fraction);
  }

  // The last `places` digits go behind the point.
  lemma DigitsBeforePoint(size: nat, places: nat)
    requires size / Parse_.Power(10, places) > 0
    ensures |Format.Nat(size / Parse_.Power(10, places))| + places == |Format.Nat(size)|
    decreases places
  {
    if places > 0 {
      var p := Parse_.Power(10, places - 1);
      assert Parse_.Power(10, places) == 10 * p;
      Format.DivideTwice(size, 10, p);
      Format.QuotientBounds(size, 10);
      assert size >= 10 by { if size < 10 { Format.QuotientBounds(size / 10, p); } }
      DigitsBeforePoint(size / 10, places - 1);
    } else {
      assert size / 1 == size;
    }
  }

  function WholePart(size: nat, places: nat): string {
    var p := Parse_.Power(10, places);
    Format.QuotientBounds(size, p);
    Format.Nat(size / p)
  }

  function FractionPart(size: nat, places: nat): string {
    Format.Fixed(size % Parse_.Power(10, places), places)
  }

  lemma ValueOfParts(size: nat, places: nat)
    ensures forall c <- WholePart(size, places) :: Parse_.IsDigitIn(c, 10)
    ensures forall c <- FractionPart(size, places) :: Parse_.IsDigitIn(c, 10)
    ensures forall c <- WholePart(size, places) + FractionPart(size, places) :: Parse_.IsDigitIn(c, 10)
    ensures Parse_.ValueIn(WholePart(size, places) + FractionPart(size, places), 10) == size
    ensures |WholePart(size, places)| > 1 ==> WholePart(size, places)[0] != '0'
  {
    var p := Parse_.Power(10, places);
    Format.QuotientBounds(size, p);
    var high, low := size / p, size % p;
    ValueOfNat(high);
    Parse_.ValueOfConcat(Format.Nat(high), Format.Fixed(low, places), 10);
    Format.ValueOfFixedIn(low, places, 10);
    assert high * p + low == size;
  }

  // "whole.fraction", whatever the digits are.
  lemma {:isolate_assertions} PartsAt(s: string, i: nat, whole: string, fraction: string)
    requires 0 < |whole| && 0 < |fraction| && |whole| + |fraction| <= MaxDigits && (|whole| > 1 ==> whole[0] != '0')
    requires forall c <- whole :: Parse_.IsDigitIn(c, 10)
    requires forall c <- fraction :: Parse_.IsDigitIn(c, 10)
    requires Text.At(s, i, whole + ("." + fraction)) && EndsAt(s, i + |whole| + 1 + |fraction|)
    ensures forall c <- whole + fraction :: Parse_.IsDigitIn(c, 10)
    ensures SizeAt(s, i)
         == Success(((Parse_.ValueIn(whole + fraction, 10), -|fraction|), i + |whole| + 1 + |fraction|))
  {
    var point := i + |whole|;
    Text.AtConcat(s, i, whole, "." + fraction);
    var end := point + 1 + |fraction|;
    FractionAtText(s, point, fraction);
    DigitsAtText(s, i, whole);
    assert ExponentAt(s, end) == Success((0, end));
    SizeAtParts(s, i, whole, point, fraction, end, 0, end);
  }

  lemma FractionAtText(s: string, i: nat, fraction: string)
    requires 0 < |fraction| <= MaxDigits && Text.At(s, i, "." + fraction) && EndsAt(s, i + 1 + |fraction|)
    requires forall c <- fraction :: Parse_.IsDigitIn(c, 10)
    ensures i < |s| && s[i] == '.'
    ensures FractionAt(s, i) == Success((fraction, i + 1 + |fraction|))
  {
    Text.AtConcat(s, i, ".", fraction);
    FirstCharacter(s, i, ".");
    DigitsAtText(s, i + 1, fraction);
  }

  lemma {:isolate_assertions} ScientificAtWrite(s: string, i: nat, size: nat, exponent: int)
    requires (exponent > 0 || exponent < -20) && HasFewDigits(size) && HasFewDigits(exponent)
    requires Text.At(s, i, WriteSize(size, exponent)) && EndsAt(s, i + |WriteSize(size, exponent)|)
    ensures SizeAt(s, i) == Success(((size, exponent), i + |WriteSize(size, exponent)|))
  {
    var digits, suffix := Format.Nat(size), "e" + Format.Int(exponent);
    assert WriteSize(size, exponent) == digits + suffix;
    Text.AtConcat(s, i, digits, suffix);
    var e := i + |digits|;
    FirstCharacter(s, e, suffix);
    ValueOfNat(size);
    DigitsAtText(s, i, digits);
    ExponentAtWrite(s, e, exponent);
    assert digits + "" == digits;
    SizeAtParts(s, i, digits, e, "", e, exponent, e + |suffix|);
  }

  lemma WriteSizeStart(size: nat, exponent: int)
    ensures |WriteSize(size, exponent)| > 0 && Parse_.IsDigit(WriteSize(size, exponent)[0])
  {
    if -20 <= exponent < 0 {
      var p := Parse_.Power(10, -exponent);
      Format.QuotientBounds(size, p);
      assert Format.Nat(size / p)[0] in Format.Nat(size / p);
    } else {
      assert Format.Nat(size)[0] in Format.Nat(size);
    }
  }

  lemma NumberAtWrite(s: string, i: nat, mantissa: int, exponent: int)
    requires Text.At(s, i, WriteNumber(mantissa, exponent))
    requires EndsAt(s, i + |WriteNumber(mantissa, exponent)|)
    requires HasFewDigits(mantissa) && HasFewDigits(exponent)
    ensures i < |s| && (s[i] == '-' || Parse_.IsDigit(s[i]))
    ensures NumberAt(s, i) == Success((Number(mantissa, exponent), i + |WriteNumber(mantissa, exponent)|))
  {
    var text := WriteNumber(mantissa, exponent);
    if mantissa < 0 {
      Text.AtConcat(s, i, "-", WriteSize(-mantissa, exponent));
      assert s[i] == s[i..i + 1][0];
      SizeAtWrite(s, i + 1, -mantissa, exponent);
    } else {
      WriteSizeStart(mantissa, exponent);
      assert s[i] == s[i..i + |text|][0];
      SizeAtWrite(s, i, mantissa, exponent);
    }
  }

  // ---------------------------------------------------------------- lemmas: values

  // The first character of a value: never white space nor the end of an array or object.
  lemma WriteStart(json: Json)
    ensures |Write(json)| > 0
    ensures !IsSpace(Write(json)[0]) && Write(json)[0] != ']' && Write(json)[0] != '}'
  {
    if json.Number? {
      if json.mantissa >= 0 { WriteSizeStart(json.mantissa, json.exponent); }
    }
  }

  lemma SkipNoSpace(s: string, i: nat)
    requires i <= |s| && (i < |s| ==> !IsSpace(s[i]))
    ensures SkipSpace(s, i) == i
  {}

  lemma FirstCharacter(s: string, i: nat, t: string)
    requires Text.At(s, i, t) && |t| > 0
    ensures i < |s| && s[i] == t[0]
  {
    assert s[i..i + |t|][0] == s[i];
  }

  lemma ArrayAt(s: string, i: nat, depth: nat, item: Json, end: nat, items: seq<Json>, last: nat)
    requires i + 1 < |s| && s[i] == '[' && depth > 0 && s[i + 1] != ']' && !IsSpace(s[i + 1])
    requires ValueAt(s, i + 1, depth - 1) == Success((item, end))
    requires ItemsFrom(s, end, depth - 1, [item]) == Success((items, last))
    ensures ValueAt(s, i, depth) == Success((Array(items), last))
  {
    SkipNoSpace(s, i + 1);
  }

  lemma ObjectAt(
    s: string, i: nat, depth: nat, field: (string, Json), end: nat, fields: seq<(string, Json)>, last: nat)
    requires i + 1 < |s| && s[i] == '{' && depth > 0 && s[i + 1] != '}' && !IsSpace(s[i + 1])
    requires FieldAt(s, i + 1, depth - 1) == Success((field, end))
    requires FieldsFrom(s, end, depth - 1, [field]) == Success((fields, last))
    ensures ValueAt(s, i, depth) == Success((Object(fields), last))
  {
    SkipNoSpace(s, i + 1);
  }

  lemma ItemsFromStep(s: string, i: nat, depth: nat, done: seq<Json>, item: Json, end: nat)
    requires i + 1 < |s| && s[i] == ',' && !IsSpace(s[i + 1])
    requires ValueAt(s, i + 1, depth) == Success((item, end))
    ensures ItemsFrom(s, i, depth, done) == ItemsFrom(s, end, depth, done + [item])
  {
    SkipNoSpace(s, i);
    SkipNoSpace(s, i + 1);
    assert NextItem(s, i, depth) == Success((Some(item), end));
  }

  lemma FieldsFromStep(s: string, i: nat, depth: nat, done: seq<(string, Json)>, field: (string, Json), end: nat)
    requires i + 1 < |s| && s[i] == ',' && !IsSpace(s[i + 1])
    requires FieldAt(s, i + 1, depth) == Success((field, end))
    ensures FieldsFrom(s, i, depth, done) == FieldsFrom(s, end, depth, done + [field])
  {
    SkipNoSpace(s, i);
    SkipNoSpace(s, i + 1);
    assert NextField(s, i, depth) == Success((Some(field), end));
  }

  lemma ValueAtWrite(s: string, i: nat, json: Json, depth: nat)
    requires Text.At(s, i, Write(json)) && EndsAt(s, i + |Write(json)|)
    requires Fits(json, depth)
    ensures ValueAt(s, i, depth) == Success((json, i + |Write(json)|))
    decreases json, 1
  {
    match json
    case Array(items) => if |items| == 0 { EmptyAtWrite(s, i, json, depth); } else { ArrayAtWrite(s, i, items, depth); }
    case Object(fields) => if |fields| == 0 { EmptyAtWrite(s, i, json, depth); } else { ObjectAtWrite(s, i, fields, depth); }
    case _ => SimpleAtWrite(s, i, json, depth);
  }

  lemma SimpleAtWrite(s: string, i: nat, json: Json, depth: nat)
    requires Text.At(s, i, Write(json)) && EndsAt(s, i + |Write(json)|)
    requires !json.Array? && !json.Object? && Fits(json, depth)
    ensures ValueAt(s, i, depth) == Success((json, i + |Write(json)|))
  {
    WriteStart(json);
    FirstCharacter(s, i, Write(json));
    match json
    case Number(mantissa, exponent) => NumberAtWrite(s, i, mantissa, exponent);
    case String(text) => StringFromWriteString(s, i, text);
    case _ =>
  }

  lemma EmptyAtWrite(s: string, i: nat, json: Json, depth: nat)
    requires Text.At(s, i, Write(json)) && depth > 0
    requires json == Array([]) || json == Object([])
    ensures ValueAt(s, i, depth) == Success((json, i + |Write(json)|))
  {
    var text := Write(json);
    assert s[i] == s[i..i + 2][0] == text[0] && s[i + 1] == s[i..i + 2][1] == text[1];
    SkipNoSpace(s, i + 1);
  }

  lemma {:isolate_assertions} ArrayAtWrite(s: string, i: nat, items: seq<Json>, depth: nat)
    requires |items| > 0 && Text.At(s, i, Write(Array(items)))
    requires Fits(Array(items), depth)
    ensures ValueAt(s, i, depth) == Success((Array(items), i + |Write(Array(items))|))
    decreases items, 1
  {
    var first, more := Write(items[0]), WriteMoreItems(items[1..]) + "]";
    assert Write(Array(items)) == "[" + (first + more);
    Text.AtConcat(s, i, "[", first + more);
    Text.AtConcat(s, i + 1, first, more);
    FirstCharacter(s, i, "[");
    WriteStart(items[0]);
    FirstCharacter(s, i + 1, first);
    MoreItemsStart(s, i + 1 + |first|, items[1..]);
    ValueAtWrite(s, i + 1, items[0], depth - 1);
    ItemsFromWrite(s, i + 1 + |first|, items[1..], depth - 1, [items[0]]);
    assert [items[0]] + items[1..] == items;
    ArrayAt(s, i, depth, items[0], i + 1 + |first|, items, i + 1 + |first| + |more|);
  }

  lemma {:isolate_assertions} ObjectAtWrite(s: string, i: nat, fields: seq<(string, Json)>, depth: nat)
    requires |fields| > 0 && Text.At(s, i, Write(Object(fields)))
    requires Fits(Object(fields), depth)
    ensures ValueAt(s, i, depth) == Success((Object(fields), i + |Write(Object(fields))|))
    decreases fields, 1
  {
    var first, more := WriteField(fields[0]), WriteMoreFields(fields[1..]) + "}";
    assert Write(Object(fields)) == "{" + (first + more);
    Text.AtConcat(s, i, "{", first + more);
    Text.AtConcat(s, i + 1, first, more);
    FirstCharacter(s, i, "{");
    FirstCharacter(s, i + 1, first);
    assert first[0] == '"';
    MoreFieldsStart(s, i + 1 + |first|, fields[1..]);
    FieldAtWrite(s, i + 1, fields[0], depth - 1);
    FieldsFromWrite(s, i + 1 + |first|, fields[1..], depth - 1, [fields[0]]);
    assert [fields[0]] + fields[1..] == fields;
    ObjectAt(s, i, depth, fields[0], i + 1 + |first|, fields, i + 1 + |first| + |more|);
  }

  lemma MoreItemsStart(s: string, i: nat, items: seq<Json>)
    requires Text.At(s, i, WriteMoreItems(items) + "]")
    ensures i < |s| && s[i] == (if |items| == 0 then ']' else ',')
  {
    FirstCharacter(s, i, WriteMoreItems(items) + "]");
  }

  lemma MoreFieldsStart(s: string, i: nat, fields: seq<(string, Json)>)
    requires Text.At(s, i, WriteMoreFields(fields) + "}")
    ensures i < |s| && s[i] == (if |fields| == 0 then '}' else ',')
  {
    FirstCharacter(s, i, WriteMoreFields(fields) + "}");
  }

  lemma {:isolate_assertions} ItemsFromWrite(s: string, i: nat, items: seq<Json>, depth: nat, done: seq<Json>)
    requires Text.At(s, i, WriteMoreItems(items) + "]")
    requires forall i | 0 <= i < |items| :: Fits(items[i], depth)
    ensures ItemsFrom(s, i, depth, done) == Success((done + items, i + |WriteMoreItems(items)| + 1))
    decreases items, 0
  {
    MoreItemsStart(s, i, items);
    SkipNoSpace(s, i);
    if |items| == 0 {
      assert done + items == done;
    } else {
      var first, more := Write(items[0]), WriteMoreItems(items[1..]) + "]";
      assert WriteMoreItems(items) + "]" == "," + (first + more);
      Text.AtConcat(s, i, ",", first + more);
      Text.AtConcat(s, i + 1, first, more);
      WriteStart(items[0]);
      FirstCharacter(s, i + 1, first);
      SkipNoSpace(s, i + 1);
      MoreItemsStart(s, i + 1 + |first|, items[1..]);
      ValueAtWrite(s, i + 1, items[0], depth);
      ItemsFromWrite(s, i + 1 + |first|, items[1..], depth, done + [items[0]]);
      assert done + [items[0]] + items[1..] == done + items;
      ItemsFromStep(s, i, depth, done, items[0], i + 1 + |first|);
    }
  }

  lemma {:isolate_assertions} FieldAtWrite(s: string, i: nat, field: (string, Json), depth: nat)
    requires Text.At(s, i, WriteField(field)) && EndsAt(s, i + |WriteField(field)|)
    requires Fits(field.1, depth)
    ensures FieldAt(s, i, depth) == Success((field, i + |WriteField(field)|))
    decreases field, 2
  {
    var name, value := WriteString(field.0), Write(field.1);
    Text.AtConcat(s, i, name, ":" + value);
    var colon := i + |name|;
    Text.AtConcat(s, colon, ":", value);
    StringFromWriteString(s, i, field.0);
    FirstCharacter(s, colon, ":");
    SkipNoSpace(s, colon);
    WriteStart(field.1);
    FirstCharacter(s, colon + 1, value);
    SkipNoSpace(s, colon + 1);
    ValueAtWrite(s, colon + 1, field.1, depth);
  }

  lemma {:isolate_assertions} FieldsFromWrite(
    s: string, i: nat, fields: seq<(string, Json)>, depth: nat, done: seq<(string, Json)>)
    requires Text.At(s, i, WriteMoreFields(fields) + "}")
    requires forall i | 0 <= i < |fields| :: Fits(fields[i].1, depth)
    ensures FieldsFrom(s, i, depth, done) == Success((done + fields, i + |WriteMoreFields(fields)| + 1))
    decreases fields, 0
  {
    hide ValueAt, Write, StringFrom, EscapeFrom;
    MoreFieldsStart(s, i, fields);
    SkipNoSpace(s, i);
    if |fields| == 0 {
      assert done + fields == done;
    } else {
      var first, more := WriteField(fields[0]), WriteMoreFields(fields[1..]) + "}";
      assert WriteMoreFields(fields) + "}" == "," + (first + more);
      Text.AtConcat(s, i, ",", first + more);
      Text.AtConcat(s, i + 1, first, more);
      FirstCharacter(s, i + 1, first);
      assert first[0] == '"';
      SkipNoSpace(s, i + 1);
      MoreFieldsStart(s, i + 1 + |first|, fields[1..]);
      FieldAtWrite(s, i + 1, fields[0], depth);
      FieldsFromWrite(s, i + 1 + |first|, fields[1..], depth, done + [fields[0]]);
      assert done + [fields[0]] + fields[1..] == done + fields;
      FieldsFromStep(s, i, depth, done, fields[0], i + 1 + |first|);
    }
  }

  // Parse reads back what Write wrote, for every value within the limits.
  lemma ParseWrite(json: Json)
    requires Fits(json)
    ensures Parse(Write(json)) == Success(json)
  {
    var s := Write(json);
    WriteStart(json);
    SkipNoSpace(s, 0);
    assert Text.At(s, 0, s);
    ValueAtWrite(s, 0, json, MaxDepth);
    SkipNoSpace(s, |s|);
  }

  // ---------------------------------------------------------------- lemmas: one line

  // Without the end of a line and every other control character below the space, so a line can hold any value.
  ghost predicate IsOneLine(s: string) { forall c <- s :: c >= ' ' }

  lemma WriteIsOneLine(json: Json)
    ensures IsOneLine(Write(json))
    decreases json, 1
  {
    match json
    case Null => case Bool(_) =>
    case Number(mantissa, exponent) => if mantissa < 0 { SizeIsOneLine(-mantissa, exponent); } else { SizeIsOneLine(mantissa, exponent); }
    case String(text) => EscapedIsOneLine(text, 0);
    case Array(items) => if items != [] { WriteIsOneLine(items[0]); ItemsAreOneLine(items[1..]); }
    case Object(fields) => if fields != [] { FieldIsOneLine(fields[0]); FieldsAreOneLine(fields[1..]); }
  }

  lemma FieldIsOneLine(field: (string, Json))
    ensures IsOneLine(WriteField(field))
    decreases field, 2
  { EscapedIsOneLine(field.0, 0); WriteIsOneLine(field.1); }

  lemma ItemsAreOneLine(items: seq<Json>)
    ensures IsOneLine(WriteMoreItems(items))
    decreases items, 0
  { if items != [] { WriteIsOneLine(items[0]); ItemsAreOneLine(items[1..]); } }

  lemma FieldsAreOneLine(fields: seq<(string, Json)>)
    ensures IsOneLine(WriteMoreFields(fields))
    decreases fields, 0
  { if fields != [] { FieldIsOneLine(fields[0]); FieldsAreOneLine(fields[1..]); } }

  lemma EscapedIsOneLine(text: string, k: nat)
    requires k <= |text|
    ensures IsOneLine(EscapeFrom(text, k))
    decreases |text| - k
  {
    reveal EscapeFrom();
    var next := Text.SkipWhile(text, k, IsPlain);
    if next < |text| {
      if text[next] < ' ' { DigitsAreOneLine(Format.FixedIn(text[next] as nat, 4, 16), 16); }
      EscapedIsOneLine(text, next + 1);
    }
  }

  lemma DigitsAreOneLine(s: string, radix: Parse_.Radix)
    requires forall c <- s :: Parse_.IsDigitIn(c, radix)
    ensures IsOneLine(s)
  { forall c <- s ensures c >= ' ' { assert Parse_.IsDigitIn(c, radix); } }

  lemma SizeIsOneLine(size: nat, exponent: int)
    ensures IsOneLine(WriteSize(size, exponent))
  {
    DigitsAreOneLine(Format.Nat(size), 10);
    if -20 <= exponent < 0 {
      var p := Parse_.Power(10, -exponent);
      Format.QuotientBounds(size, p);
      DigitsAreOneLine(Format.Nat(size / p), 10); DigitsAreOneLine(Format.Fixed(size % p, -exponent), 10);
    }
    if exponent < 0 { DigitsAreOneLine(Format.Nat(-exponent), 10); } else { DigitsAreOneLine(Format.Nat(exponent), 10); }
  }

  // ---------------------------------------------------------------- lemmas: codecs

  // Text that a correct codec wrote is read back as the same value.
  lemma DecodeEncode<T(!new)>(codec: Codec<T>, x: T)
    requires Correct(codec) && Fits(codec.encode(x))
    ensures Decode(codec, Encode(codec, x)) == Success(x)
  {
    ParseWrite(codec.encode(x));
  }

  lemma BasicCodecsAreCorrect()
    ensures Correct(Bools()) && Correct(Ints()) && Correct(Nats()) && Correct(Strings())
  {}

  lemma DecimalsAreCorrect(places: nat)
    ensures Correct(Decimals(places))
  {}

  // However many zeros a number is written with, Simplest gives the same value.
  lemma SimplestOfZeros(mantissa: int, exponent: int, zeros: nat)
    ensures Simplest(Number(mantissa * Parse_.Power(10, zeros), exponent - zeros)) == Simplest(Number(mantissa, exponent))
  {
    if zeros > 0 {
      SimplestOfZeros(mantissa, exponent, zeros - 1);
      var p := Parse_.Power(10, zeros - 1);
      TenTimes(mantissa, p);
      SimplestOfZero(mantissa * p, exponent - (zeros - 1));
    }
  }

  // One zero more.
  lemma SimplestOfZero(mantissa: int, exponent: int)
    ensures SimplestNumber(mantissa * 10, exponent - 1) == SimplestNumber(mantissa, exponent)
  {
    if mantissa != 0 {
      var ten := mantissa * 10;
      assert ten != 0 && ten % 10 == 0 && ten / 10 == mantissa;
    }
  }

  lemma TenTimes(mantissa: int, p: nat)
    requires p > 0
    ensures mantissa * (10 * p) == (mantissa * p) * 10
    ensures mantissa != 0 ==> mantissa * p != 0
  {}

  lemma DecodeItemsOfEncode<T(!new)>(codec: Codec<T>, xs: seq<T>, i: nat)
    requires Correct(codec) && i <= |xs|
    ensures DecodeItems(EncodeItems(xs, codec.encode).items, codec.decode, i, xs[..i]) == Success(xs)
    decreases |xs| - i
  {
    if i == |xs| {
      assert xs[..i] == xs;
    } else {
      var items := EncodeItems(xs, codec.encode).items;
      assert codec.decode(items[i]) == Success(xs[i]);
      assert xs[..i] + [xs[i]] == xs[..i + 1];
      DecodeItemsOfEncode(codec, xs, i + 1);
    }
  }

  lemma ListOfIsCorrect<T(!new)>(codec: Codec<T>)
    requires Correct(codec)
    ensures Correct(ListOf(codec))
  {
    forall xs: seq<T>
      ensures ListOf(codec).decode(ListOf(codec).encode(xs)) == Success(xs)
    {
      DecodeItemsOfEncode(codec, xs, 0);
      assert xs[..0] == [];
    }
  }

  lemma OptionOfIsCorrect<T(!new)>(codec: Codec<T>)
    requires Correct(codec) && forall x: T :: !codec.encode(x).Null?
    ensures Correct(OptionOf(codec))
  {}
}
