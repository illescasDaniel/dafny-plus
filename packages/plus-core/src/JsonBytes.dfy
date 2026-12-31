// Plus.JsonBytes: JSON as the UTF-8 bytes that go into a file or an answer and come out of a request, without making the text
// first. Pure and verified: what is written and read here is what Plus.Json writes and reads, with Plus.Utf8 in between.
module Plus.JsonBytes {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import opened J = Json
  import Parse_ = Parse
  import Text
  import Utf8

  // The same as Utf8.Encode(Json.Write(json)).
  function Write(json: J.Json): (bytes: seq<uint8>) {
    Utf8.Encode(J.Write(json))
  } by method {
    var out := new Buffer<uint8>(512);
    PutValue(out, json);
    bytes := out.Contents();
  }

  // And a line break after it.
  function WriteLine(json: J.Json): (bytes: seq<uint8>) {
    Utf8.Encode(J.Write(json) + "\n")
  } by method {
    var out := new Buffer<uint8>(512);
    PutValue(out, json);
    PutText(out, "\n");
    Encoded(J.Write(json), "\n");
    bytes := out.Contents();
  }

  // ---------------------------------------------------------------- as loops
  // As the methods Put... of Json, whose names they have. `Puts` is what all of them promise.

  twostate predicate Puts(out: Buffer<uint8>, text: string)
    reads out, out.last
  {
    out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Utf8.Encode(text)
  }

  lemma Encoded(a: string, b: string)
    ensures Utf8.Encode(a + b) == Utf8.Encode(a) + Utf8.Encode(b)
  {
    if a == "" {
      assert a + b == b;
    } else {
      assert (a + b)[1..] == a[1..] + b;
      Encoded(a[1..], b);
    }
  }

  // Of short texts.
  method PutText(out: Buffer<uint8>, text: string)
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, text)
  {
    var n := Size(text);
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own() - old(out.Own())) && out.all == old(out.all) + Utf8.Encode(text[..i])
    {
      Utf8.PutChar(out, text[i]);
      assert text[..i + 1] == text[..i] + [text[i]];
      Encoded(text[..i], [text[i]]);
    }
    assert text[..n] == text;
  }

  // One character of ASCII.
  method PutSign(out: Buffer<uint8>, c: char)
    requires out.Valid() && c < '\U{80}'
    modifies out.Own()
    ensures Puts(out, [c])
  {
    out.Put(c as uint8);
  }

  // The characters from `from` on that are a byte each and stand for themselves, or the first of them if there is no room for all.
  method PutPlain(out: Buffer<uint8>, text: string, n: uint32, from: uint32) returns (end: uint32)
    requires out.Valid() && from < n && n as nat == |text| <= Most
    modifies out.Own()
    ensures from <= end <= n && Puts(out, text[from..end]) && forall k | from <= k < end :: IsPlain(text[k])
  {
    if out.used == out.room { out.Move(); }
    var last := if n - from <= out.room - out.used then n else from + (out.room - out.used);
    ghost var before := out.last[..out.used];
    end := CopyPlain(text, from, last, out.last, out.used);
    ghost var more := Utf8.Encode(text[from..end]);
    assert out.front + (before + more) == out.front + before + more;
    out.used := out.used + (end - from);
    out.all := out.all + more;
  }

  // The characters from `from` on that are a byte each and stand for themselves, up to `last`, into there[start..].
  method CopyPlain(text: string, from: uint32, last: uint32, there: array<uint8>, start: uint32) returns (at: uint32)
    requires from <= last && last as nat <= |text| <= Most && start as int + (last - from) as int <= there.Length <= Largest as int
    modifies there
    ensures from <= at <= last && (forall k | from <= k < at :: IsPlain(text[k]))
    ensures |Utf8.Encode(text[from..at])| == (at - from) as int && there[..start + (at - from)] == old(there[..start]) + Utf8.Encode(text[from..at])
  {
    at := from;
    ghost var before := there[..start];
    while at < last && IsPlain(text[at]) && text[at] < '\U{80}'
      invariant from <= at <= last && forall k | from <= k < at :: IsPlain(text[k])
      invariant |Utf8.Encode(text[from..at])| == (at - from) as int
      invariant there[..start + (at - from)] == before + Utf8.Encode(text[from..at])
    {
      there[start + (at - from)] := text[at] as uint8;
      assert there[..start + (at - from) + 1] == there[..start + (at - from)] + [text[at] as uint8];
      OneMore(text, from as nat, at as nat);
      Encoded(text[from..at], [text[at]]);
      at := at + 1;
    }
  }

  lemma PlainSteps(text: string, i: nat, end: nat)
    requires i <= end <= |text| && forall k | i <= k < end :: IsPlain(text[k])
    ensures EscapeFrom(text, i) == text[i..end] + EscapeFrom(text, end)
    decreases end - i
  {
    if i < end {
      EscapeStep(text, i);
      PlainSteps(text, i + 1, end);
      assert text[i..end] == [text[i]] + text[i + 1..end];
    }
  }

  // `x` is written after `all`, and `y` is still to come.
  lemma Written(all: seq<uint8>, x: string, y: string)
    ensures all + Utf8.Encode(x + y) == all + Utf8.Encode(x) + Utf8.Encode(y)
  {
    Encoded(x, y);
  }

  method PutString(out: Buffer<uint8>, text: string)
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, WriteString(text))
  {
    hide Utf8.Encode, EscapeChar, IsPlain;
    PutSign(out, '"');
    var n := Size(text);
    ghost var whole := out.all + Utf8.Encode(EscapeFrom(text, 0));
    var i: uint32 := 0;
    while i < n
      invariant i <= n && out.Valid() && fresh(out.Own() - old(out.Own()))
      invariant whole == out.all + Utf8.Encode(EscapeFrom(text, i as nat))
      decreases n - i
    {
      ghost var before := out.all;
      var end := PutPlain(out, text, n, i);
      PlainSteps(text, i as nat, end as nat);
      Written(before, text[i..end], EscapeFrom(text, end as nat));
      i := end;
      if i < n {   // something unusual, or there was no more room
        EscapeStep(text, i as nat);
        before := out.all;
        if IsPlain(text[i]) {
          Written(before, [text[i]], EscapeFrom(text, i as nat + 1));
          assert Utf8.Encode([text[i]]) == Utf8.EncodeChar(text[i]) by { reveal Utf8.Encode; }
          Utf8.PutChar(out, text[i]);
        } else {
          Written(before, EscapeChar(text[i]), EscapeFrom(text, i as nat + 1));
          PutText(out, EscapeChar(text[i]));
        }
        i := i + 1;
      }
    }
    assert EscapeFrom(text, n as nat) == "" by { reveal EscapeFrom; }
    assert out.all == whole == old(out.all) + (Utf8.Encode("\"") + Utf8.Encode(EscapeFrom(text, 0)));
    PutSign(out, '"');
    Encoded("\"", EscapeFrom(text, 0));
    Encoded("\"" + EscapeFrom(text, 0), "\"");
    assert out.all == old(out.all) + (Utf8.Encode("\"" + EscapeFrom(text, 0)) + Utf8.Encode("\""));
  }

  method PutValue(out: Buffer<uint8>, json: J.Json)
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, J.Write(json))
    decreases json, 1
  {
    match json
    case Null => PutText(out, "null");
    case Bool(value) => PutText(out, if value then "true" else "false");
    case Number(mantissa, exponent) => PutText(out, WriteNumber(mantissa, exponent));
    case String(text) => PutString(out, text);
    case Array(items) => PutArray(out, items);
    case Object(fields) => PutObject(out, fields);
  }

  method {:isolate_assertions} PutArray(out: Buffer<uint8>, items: seq<J.Json>)
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, J.Write(Array(items)))
    decreases items, 0
  {
    PutSign(out, '[');
    var n := Size(items);
    ghost var first, more := "", "";
    if n > 0 {
      PutValue(out, items[0]);
      first, more := J.Write(items[0]), WriteMoreItems(items[1..]);
      ghost var whole := out.all + Utf8.Encode(more);
      for i: uint32 := 1 to n
        invariant out.Valid() && fresh(out.Own() - old(out.Own()))
        invariant whole == out.all + Utf8.Encode(WriteMoreItems(items[i..]))
      {
        assert items[i..][1..] == items[i + 1..];
        Encoded(",", J.Write(items[i]));
        Encoded("," + J.Write(items[i]), WriteMoreItems(items[i + 1..]));
        PutSign(out, ',');
        PutValue(out, items[i]);
      }
      assert items[n..] == [];
    }
    assert out.all == old(out.all) + Utf8.Encode("[") + Utf8.Encode(first) + Utf8.Encode(more);
    PutSign(out, ']');
    Around("[", first, more, "]");
    assert J.Write(Array(items)) == "[" + (first + (more + "]"));
    assert out.all == old(out.all) + (Utf8.Encode("[") + Utf8.Encode(first) + Utf8.Encode(more) + Utf8.Encode("]"));
  }

  method {:isolate_assertions} PutObject(out: Buffer<uint8>, fields: seq<(string, J.Json)>)
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, J.Write(Object(fields)))
    decreases fields, 0
  {
    PutSign(out, '{');
    var n := Size(fields);
    ghost var first, more := "", "";
    if n > 0 {
      PutField(out, fields[0]);
      first, more := WriteField(fields[0]), WriteMoreFields(fields[1..]);
      ghost var whole := out.all + Utf8.Encode(more);
      for i: uint32 := 1 to n
        invariant out.Valid() && fresh(out.Own() - old(out.Own()))
        invariant whole == out.all + Utf8.Encode(WriteMoreFields(fields[i..]))
      {
        assert fields[i..][1..] == fields[i + 1..];
        Encoded(",", WriteField(fields[i]));
        Encoded("," + WriteField(fields[i]), WriteMoreFields(fields[i + 1..]));
        PutSign(out, ',');
        PutField(out, fields[i]);
      }
      assert fields[n..] == [];
    }
    assert out.all == old(out.all) + Utf8.Encode("{") + Utf8.Encode(first) + Utf8.Encode(more);
    PutSign(out, '}');
    Around("{", first, more, "}");
    assert J.Write(Object(fields)) == "{" + (first + (more + "}"));
    assert out.all == old(out.all) + (Utf8.Encode("{") + Utf8.Encode(first) + Utf8.Encode(more) + Utf8.Encode("}"));
  }

  lemma Around(a: string, b: string, c: string, d: string)
    ensures Utf8.Encode(a + (b + (c + d))) == Utf8.Encode(a) + Utf8.Encode(b) + Utf8.Encode(c) + Utf8.Encode(d)
  {
    Encoded(c, d);
    Encoded(b, c + d);
    Encoded(a, b + (c + d));
  }

  method PutField(out: Buffer<uint8>, field: (string, J.Json))
    requires out.Valid()
    modifies out.Own()
    ensures Puts(out, WriteField(field))
    decreases field, 2
  {
    PutString(out, field.0);
    PutSign(out, ':');
    PutValue(out, field.1);
    Encoded(":", J.Write(field.1));
    Encoded(WriteString(field.0), ":" + J.Write(field.1));
  }

  // ---------------------------------------------------------------- reading

  datatype Error = NotText(error: Utf8.Error) | NotJson(reason: J.Error)

  // The same as Json.Parse of the text that the bytes are.
  function Parse(bytes: seq<uint8>): Result<J.Json, Error> {
    ParseText(bytes)
  } by method {
    var n := Size(bytes);
    var isText := Utf8.IsText(bytes);
    if isText {
      ghost var text := Utf8.Decode(bytes).value;
      Utf8.AlignedAtStart(bytes, text);
      var start := AfterSpace(bytes, n, 0, text, 0);
      var ok, json, end, after, value := ReadValue(bytes, n, start, MaxDepth as uint32, true, text, start as nat);
      if ok {
        var last := AfterSpace(bytes, n, end, text, after);
        Utf8.Peek(bytes, last as nat, text, after + (last - end) as nat);
        if last == n { return Success(json); }
      }
    }
    return ParseText(bytes);   // which error it is
  }

  // By way of the text.
  function ParseText(bytes: seq<uint8>): Result<J.Json, Error> {
    match Utf8.Decode(bytes)
    case Failure(error) => Failure(NotText(error))
    case Success(text) =>
      match J.Parse(text)
      case Failure(error) => Failure(NotJson(error))
      case Success(json) => Success(json)
  }

  // ---------------------------------------------------------------- reading, as loops
  // As the methods Read... of Json, whose names they have, on bytes: byte `i` is where character `k` of the text begins, and what
  // they return is what the function of Json returns for the text. `ok` is false for an error.

  // What all of them know: there are `n` bytes, and they are `text`.
  ghost predicate Reading(bytes: seq<uint8>, n: uint32, text: string) {
    n as nat == |bytes| <= Most && Utf8.Decode(bytes) == Success(text)
  }

  const Quote: uint8 := 0x22
  const Backslash: uint8 := 0x5C
  const Minus: uint8 := 0x2D
  const Point: uint8 := 0x2E
  const Zero: uint8 := 0x30
  const Comma: uint8 := 0x2C
  const Colon: uint8 := 0x3A

  predicate IsSpaceByte(b: uint8) {
    b == 0x20 || b == 0x0A || b == 0x0D || b == 0x09
  }

  predicate IsDigitByte(b: uint8) {
    0x30 <= b <= 0x39
  }

  method AfterSpace(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures i <= end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures k + (end - i) as nat == SkipSpace(text, k)
  {
    end := i;
    while end < n && IsSpaceByte(bytes[end])
      invariant i <= end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
      invariant forall m | k <= m < k + (end - i) as nat :: IsSpace(text[m])
    {
      Utf8.Peek(bytes, end as nat, text, k + (end - i) as nat);
      end := end + 1;
    }
    Utf8.Peek(bytes, end as nat, text, k + (end - i) as nat);
    Text.SkipWhileIs(text, k, k + (end - i) as nat, IsSpace);
  }

  // Where the characters end that stand for themselves in a string, and how many they are.
  method PlainEnd(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (end: uint32, count: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures i <= end <= n && count <= end - i && Utf8.Aligned(bytes, end as nat, text, k + count as nat)
    ensures forall m | k <= m < k + count as nat :: IsPlain(text[m])
    ensures end < n ==> bytes[end] < 0x80 && !IsPlain(bytes[end] as char)
  {
    var at, long := i, 0;   // `long`: the bytes that are not the first of their character
    while at < n
      invariant i <= at <= n && long <= at - i && Utf8.Aligned(bytes, at as nat, text, k + (at - i - long) as nat)
      invariant forall m | k <= m < k + (at - i - long) as nat :: IsPlain(text[m])
      decreases n - at
    {
      var b := bytes[at];
      Utf8.Peek(bytes, at as nat, text, k + (at - i - long) as nat);
      if b < 0x80 {
        if b == Quote || b == Backslash || b < 0x20 { break; }
        at := at + 1;
      } else {
        Utf8.AlignedStep(bytes, at as nat, text, k + (at - i - long) as nat);
        if 0xC2 <= b < 0xE0 && n - at >= 2 && Utf8.IsContinuation(bytes[at + 1]) {
          at, long := at + 2, long + 1;   // two bytes: the accented letters of most languages of Europe
        } else {
          var c, length := Utf8.DecodeLong(bytes, at, n);
          at, long := at + length, long + length - 1;
        }
      }
    }
    return at, at - i - long;
  }

  // The `count` characters that begin at byte `i`.
  method Characters(bytes: seq<uint8>, n: uint32, i: uint32, count: uint32, ghost text: string, ghost k: nat) returns (s: string)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && k + count as nat <= |text|
    ensures s == text[k..k + count as nat]
  {
    if count == 0 { return ""; }
    var a := new char[count];
    var at := i;
    for m: uint32 := 0 to count
      invariant i <= at <= n && Utf8.Aligned(bytes, at as nat, text, k + m as nat) && a[..m] == text[k..k + m as nat]
    {
      ghost var before := a[..m];
      Utf8.Peek(bytes, at as nat, text, k + m as nat);
      var b := bytes[at];
      var c, length := b as char, 1;
      if b >= 0x80 {
        Utf8.AlignedStep(bytes, at as nat, text, k + m as nat);
        if 0xC2 <= b < 0xE0 && n - at >= 2 && Utf8.IsContinuation(bytes[at + 1]) {
          var u := (b as uint32 - 0xC0) * 0x40 + (bytes[at + 1] as uint32 - 0x80);
          assert u as int == (b as int - 0xC0) * 0x40 + (bytes[at + 1] as int - 0x80);
          assert Utf8.DecodeAt(bytes, at as nat) == Some((u as char, 2));
          c, length := u as char, 2;
        } else {
          c, length := Utf8.DecodeLong(bytes, at, n);
        }
      }
      a[m] := c;
      assert a[..m + 1] == before + [c];
      assert text[k..k + m as nat + 1] == text[k..k + m as nat] + [c] by { assert text[k + m as nat] == c; }
      at := at + length;
    }
    assert a[..] == a[..count];
    return a[..];
  }

  // The rest of a string: `i` is after its first quote. The text is made only when `build`; `name` is what it is.
  method ReadString(bytes: seq<uint8>, n: uint32, i: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, value: string, end: uint32, ghost after: nat, ghost name: string)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> StringFrom(text, k, "") == Success((name, after)) && (build ==> value == name)
  {
    value, after, name := "", k, "";
    var count;
    end, count := PlainEnd(bytes, n, i, text, k);
    if end == n { return false, "", end, k, ""; }
    ghost var last: nat := k + count as nat;
    Utf8.Peek(bytes, end as nat, text, last);
    Text.SkipWhileIs(text, k, last, IsPlain);
    if bytes[end] == Quote {
      StringFromEnd(text, k, "", last);
      assert "" + text[k..last] == text[k..last];
      if build { value := Characters(bytes, n, i, count, text, k); }
      return true, value, end + 1, last + 1, text[k..last];
    }
    if bytes[end] != Backslash { return false, "", end, k, ""; }
    ok, value, end, after := ReadEscapedString(bytes, n, i, text, k);
    name := value;
  }

  // Any string, piece by piece: what is plain, and then an escape.
  method {:isolate_assertions} ReadEscapedString(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat)
    returns (ok: bool, value: string, end: uint32, ghost after: nat)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> StringFrom(text, k, "") == Success((value, after))
  {
    var out := new Buffer<char>();
    var from := i;
    ghost var first: nat := k;
    value, end, after := "", i, k;
    while true
      invariant i <= from <= n && Utf8.Aligned(bytes, from as nat, text, first) && out.Valid() && fresh(out.Own())
      invariant StringFrom(text, k, "") == StringFrom(text, first, out.all)
      decreases n - from
    {
      ghost var done := out.all;
      end, after := from, first;
      while end < n
        invariant from <= end <= n && Utf8.Aligned(bytes, end as nat, text, after) && out.Valid() && fresh(out.Own())
        invariant first <= after <= |text| && (forall m | first <= m < after :: IsPlain(text[m])) && out.all == done + text[first..after]
        decreases n - end
      {
        var b := bytes[end];
        var c, length := b as char, 1;
        Utf8.Peek(bytes, end as nat, text, after);
        if b < 0x80 {
          if b == Quote || b == Backslash || b < 0x20 { break; }
        } else {
          c, length := Utf8.DecodeLong(bytes, end, n);
          Utf8.AlignedStep(bytes, end as nat, text, after);
        }
        OneMore(text, first, after);
        out.Put(c);
        end, after := end + length, after + 1;
      }
      if end == n { return false, "", end, k; }
      Utf8.Peek(bytes, end as nat, text, after);
      Text.SkipWhileIs(text, first, after, IsPlain);
      if bytes[end] == Quote {
        StringFromEnd(text, first, done, after);
        value := out.Contents();
        return true, value, end + 1, after + 1;
      }
      if bytes[end] != Backslash { return false, "", end, k; }
      var c, next;
      ok, c, next := ReadEscape(bytes, n, end, text, after);
      if !ok { return false, "", end, k; }
      StringFromStep(text, first, done, after, c, after + (next - end) as nat);
      out.Put(c);
      from, first := next, after + (next - end) as nat;
    }
  }

  // The escape whose '\' is at `i`.
  method ReadEscape(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (ok: bool, c: char, end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n && bytes[i] == Backslash
    ensures ok ==> i + 1 < end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures ok ==> EscapeAt(text, k) == Success((c, k + (end - i) as nat))
  {
    Utf8.Peek(bytes, i as nat, text, k);
    if i + 1 == n { return false, ' ', i; }
    Utf8.Peek(bytes, i as nat + 1, text, k + 1);
    var b := bytes[i + 1];
    if b == 0x75 {
      ok, c, end := ReadUnicodeEscape(bytes, n, i, text, k);
      return;
    }
    c := if b == Quote then '"' else if b == Backslash then '\\' else if b == 0x2F then '/' else if b == 0x6E then '\n'
         else if b == 0x72 then '\r' else if b == 0x74 then '\t' else if b == 0x62 then '\U{8}' else if b == 0x66 then '\U{C}' else ' ';
    return c != ' ', c, i + 2;
  }

  // The value of a hexadecimal digit; 16 for other bytes.
  function HexValue(b: uint8): (value: uint32)
    ensures value <= 16
    ensures value < 16 ==> b < 0x80 && Parse_.DigitOf(b as char) == Some(value as nat)
  {
    if 0x30 <= b <= 0x39 then (b - 0x30) as uint32
    else if 0x61 <= b <= 0x66 then (b - 0x57) as uint32
    else if 0x41 <= b <= 0x46 then (b - 0x37) as uint32
    else 16
  }

  // The value of the four hexadecimal digits at `i`.
  method Hex(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (ok: bool, value: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures ok ==> i as nat + 4 <= n as nat && Utf8.Aligned(bytes, i as nat + 4, text, k + 4)
    ensures ok ==> HexAt(text, k) == Some(value as nat) && value < 0x1_0000
  {
    if n - i < 4 { return false, 0; }
    var a, b, c, d := HexValue(bytes[i]), HexValue(bytes[i + 1]), HexValue(bytes[i + 2]), HexValue(bytes[i + 3]);
    if a == 16 || b == 16 || c == 16 || d == 16 { return false, 0; }
    Utf8.Peek(bytes, i as nat, text, k);
    Utf8.Peek(bytes, i as nat + 1, text, k + 1);
    Utf8.Peek(bytes, i as nat + 2, text, k + 2);
    Utf8.Peek(bytes, i as nat + 3, text, k + 3);
    assert forall m | k <= m < k + 4 :: Parse_.IsDigitIn(text[m], 16) by {
      forall m | k <= m < k + 4 ensures Parse_.IsDigitIn(text[m], 16) {
        assert m == k || m == k + 1 || m == k + 2 || m == k + 3;
      }
    }
    return true, ((a * 16 + b) * 16 + c) * 16 + d;
  }

  // The escape \uXXXX at `i`, or two of them for a character beyond U+FFFF.
  method ReadUnicodeEscape(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (ok: bool, c: char, end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    requires i as nat + 1 < n as nat && bytes[i] == Backslash && bytes[i + 1] == 0x75
    ensures ok ==> i + 1 < end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures ok ==> k + 1 < |text| && UnicodeEscapeAt(text, k) == Success((c, k + (end - i) as nat))
  {
    Utf8.Peek(bytes, i as nat, text, k);
    Utf8.Peek(bytes, i as nat + 1, text, k + 1);
    var unit;
    ok, unit := Hex(bytes, n, i + 2, text, k + 2);
    if !ok { return false, ' ', i; }
    if unit < 0xD800 || 0xE000 <= unit { return true, unit as char, i + 6; }
    if unit >= 0xDC00 || n - i < 12 || bytes[i + 6] != Backslash || bytes[i + 7] != 0x75 { return false, ' ', i; }
    Utf8.Peek(bytes, i as nat + 6, text, k + 6);
    Utf8.Peek(bytes, i as nat + 7, text, k + 7);
    var low;
    ok, low := Hex(bytes, n, i + 8, text, k + 8);
    if !ok || !(0xDC00 <= low < 0xE000) { return false, ' ', i; }
    return true, (0x1_0000 + (unit - 0xD800) * 0x400 + (low - 0xDC00)) as char, i + 12;
  }

  // The digits from `i` on, after a number `before` that is in `small`.
  method {:isolate_assertions} ReadDigits(
    bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat, ghost before: string, start: uint64)
    returns (small: uint64, end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    requires (forall c <- before :: Parse_.IsDigitIn(c, 10)) && start as nat == Parse_.ValueIn(before, 10)
    ensures i <= end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures forall c <- before + text[k..k + (end - i) as nat] :: Parse_.IsDigitIn(c, 10)
    ensures small as nat == Parse_.ValueIn(before + text[k..k + (end - i) as nat], 10)
  {
    hide Parse_.ValueIn, Parse_.IsDigitIn;
    var value, at := start, i;
    assert before + text[k..k] == before;
    while at < n && IsDigitByte(bytes[at]) && value <= 100_000_000_000_000_000
      invariant i <= at <= n && Utf8.Aligned(bytes, at as nat, text, k + (at - i) as nat)
      invariant forall c <- before + text[k..k + (at - i) as nat] :: Parse_.IsDigitIn(c, 10)
      invariant value as nat == Parse_.ValueIn(before + text[k..k + (at - i) as nat], 10)
    {
      ghost var m := k + (at - i) as nat;
      Utf8.Peek(bytes, at as nat, text, m);
      OneMore(text, k, m);
      assert before + text[k..m + 1] == before + text[k..m] + [text[m]];
      OneMoreDigit(before + text[k..m], text[m]);
      value, at := value * 10 + (bytes[at] - 0x30) as uint64, at + 1;
    }
    return value, at;
  }

  // Most numbers: 12, -3, 12.50, as their digits without the point and the number of digits after it. Not ok for the others.
  method {:isolate_assertions} ReadUsual(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat)
    returns (ok: bool, negative: bool, size: uint64, places: uint32, end: uint32, ghost after: nat)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after) && k < |text|
    ensures ok ==> NumberAt(text, k) == Success((Number(if negative then -(size as int) else size as int, -(places as int)), after))
  {
    hide NumberAt, Parse_.ValueIn, Parse_.IsDigitIn;
    assert Parse_.ValueIn("", 10) == 0 by { reveal Parse_.ValueIn; }
    Utf8.Peek(bytes, i as nat, text, k);
    negative := bytes[i] == Minus;
    var first := if negative then i + 1 else i;
    ghost var start: nat := if negative then k + 1 else k;
    var point;
    size, point := ReadDigits(bytes, n, first, text, start, "", 0);
    ghost var mark: nat := start + (point - first) as nat;
    assert "" + text[start..mark] == text[start..mark] == text[start..mark] + "";
    places, end, after := 0, point, mark;
    Utf8.Peek(bytes, point as nat, text, mark);
    if point < n && bytes[point] == Point {
      size, end := ReadDigits(bytes, n, point + 1, text, mark + 1, text[start..mark], size);
      places := end - point - 1;
      after := mark + 1 + places as nat;
    }
    Utf8.Peek(bytes, end as nat, text, after);
    Utf8.Peek(bytes, first as nat, text, start);
    ok := point > first && (point == first + 1 || bytes[first] != Zero) && end != point + 1 && end - first <= MaxDigits as uint32
      && (end == n || !(IsDigitByte(bytes[end]) || bytes[end] == Point || bytes[end] == 0x65 || bytes[end] == 0x45));
    if ok {
      ghost var digits := if point < end then text[mark + 1..after] else "";
      UsualNumber(text, k, start, mark, after, digits);
    }
  }

  // A number. It is made only when `build`; `value` is what it is.
  method ReadNumber(bytes: seq<uint8>, n: uint32, i: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, json: Json, end: uint32, ghost after: nat, ghost value: Json)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> k < |text| && NumberAt(text, k) == Success((value, after)) && (build ==> json == value)
  {
    var negative, size, places;
    ok, negative, size, places, end, after := ReadUsual(bytes, n, i, text, k);
    if ok {
      value := Number(if negative then -(size as int) else size as int, -(places as int));
      json := if build then Number(if negative then -(size as int) else size as int, -(places as int)) else Null;
      return;
    }
    ok, json, end, after := ReadLongNumber(bytes, n, i, text, k);
    value := json;
  }

  // As many digits as there are, but not more than MaxDigits + 1, and their value.
  method {:isolate_assertions} ReadManyDigits(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat)
    returns (value: nat, end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures i <= end <= n && (end - i) as nat <= MaxDigits + 1 && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures forall c <- text[k..k + (end - i) as nat] :: Parse_.IsDigitIn(c, 10)
    ensures value == Parse_.ValueIn(text[k..k + (end - i) as nat], 10)
    ensures (end - i) as nat <= MaxDigits && end < n ==> !IsDigitByte(bytes[end])
  {
    hide Parse_.ValueIn, Parse_.IsDigitIn;
    assert Parse_.ValueIn("", 10) == 0 by { reveal Parse_.ValueIn; }
    value, end := 0, i;
    assert text[k..k] == "";
    while end < n && IsDigitByte(bytes[end]) && end - i <= 1000
      invariant i <= end <= n && (end - i) as nat <= MaxDigits + 1 && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
      invariant forall c <- text[k..k + (end - i) as nat] :: Parse_.IsDigitIn(c, 10)
      invariant value == Parse_.ValueIn(text[k..k + (end - i) as nat], 10)
    {
      ghost var m := k + (end - i) as nat;
      Utf8.Peek(bytes, end as nat, text, m);
      OneMore(text, k, m);
      OneMoreDigit(text[k..m], text[m]);
      value, end := value * 10 + (bytes[end] - 0x30) as nat, end + 1;
    }
  }

  // Any number: with an exponent, or with more digits than a machine integer has.
  method {:isolate_assertions} ReadLongNumber(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat)
    returns (ok: bool, json: Json, end: uint32, ghost after: nat)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> k < |text| && NumberAt(text, k) == Success((json, after))
  {
    hide Parse_.ValueIn, Parse_.IsDigitIn;
    json, end, after := Null, i, k;
    Utf8.Peek(bytes, i as nat, text, k);
    var negative := bytes[i] == Minus;
    var first := if negative then i + 1 else i;
    ghost var start: nat := if negative then k + 1 else k;
    var size, point := ReadManyDigits(bytes, n, first, text, start);
    ghost var mark: nat := start + (point - first) as nat;
    if point == first || point - first > 1000 { return false, Null, i, k; }
    Utf8.Peek(bytes, first as nat, text, start);
    Utf8.Peek(bytes, point as nat, text, mark);
    if point > first + 1 && bytes[first] == Zero { return false, Null, i, k; }
    ghost var whole, fraction := text[start..mark], "";
    DigitsAre(text, start, mark);
    var places: uint32 := 0;
    end, after := point, mark;
    if point < n && bytes[point] == Point {
      var part;
      part, end := ReadManyDigits(bytes, n, point + 1, text, mark + 1);
      places := end - point - 1;
      if places == 0 || places > 1000 - (point - first) { return false, Null, i, k; }
      after := mark + 1 + places as nat;
      Utf8.Peek(bytes, end as nat, text, after);
      fraction := text[mark + 1..after];
      DigitsAre(text, mark + 1, after);
      Parse_.ValueOfConcat(whole, fraction, 10);
      size := size * Parse_.Power(10, places as nat) + part;
    }
    assert FractionAt(text, mark) == Success((fraction, after));
    assert whole + "" == whole;
    assert size == Parse_.ValueIn(whole + fraction, 10);
    ghost var beforeExponent: nat := after;
    var exponent: int := 0;
    Utf8.Peek(bytes, end as nat, text, after);
    if end < n && (bytes[end] == 0x65 || bytes[end] == 0x45) {
      var letter := end;
      Utf8.Peek(bytes, letter as nat + 1, text, after + 1);
      var signed := letter + 1 < n && (bytes[letter + 1] == Minus || bytes[letter + 1] == 0x2B);
      var from := if signed then letter + 2 else letter + 1;
      ghost var digitsAt: nat := if signed then after + 2 else after + 1;
      var digits;
      digits, end := ReadManyDigits(bytes, n, from, text, digitsAt);
      if end == from || end - from > 1000 { return false, Null, i, k; }
      after := digitsAt + (end - from) as nat;
      Utf8.Peek(bytes, end as nat, text, after);
      DigitsAre(text, digitsAt, after);
      exponent := if bytes[letter + 1] == Minus then -(digits as int) else digits;
    }
    assert ExponentAt(text, beforeExponent) == Success((exponent, after));
    SizeAtParts(text, start, whole, mark, fraction, beforeExponent, exponent, after);
    return true, Number(if negative then -(size as int) else size, exponent - places as int), end, after;
  }

  // true, false or null.
  method ReadWord(bytes: seq<uint8>, n: uint32, i: uint32, ghost text: string, ghost k: nat) returns (ok: bool, json: Json, end: uint32)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n
    requires bytes[i] == 0x74 || bytes[i] == 0x66 || bytes[i] == 0x6E
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, k + (end - i) as nat)
    ensures ok ==> forall depth: nat :: ValueAt(text, k, depth) == Success((json, k + (end - i) as nat))
  {
    var b := bytes[i];
    if n - i < 4 { return false, Null, i; }
    Utf8.Peek(bytes, i as nat, text, k);
    if b == 0x66 {
      if n - i < 5 || bytes[i + 1] != 0x61 || bytes[i + 2] != 0x6C || bytes[i + 3] != 0x73 || bytes[i + 4] != 0x65 { return false, Null, i; }
      Utf8.Peek(bytes, i as nat + 1, text, k + 1);
      Utf8.Peek(bytes, i as nat + 2, text, k + 2);
      Utf8.Peek(bytes, i as nat + 3, text, k + 3);
      Utf8.Peek(bytes, i as nat + 4, text, k + 4);
      assert text[k..k + 5] == "false";
      return true, Bool(false), i + 5;
    }
    var second, third, fourth := if b == 0x74 then 0x72 else 0x75, if b == 0x74 then 0x75 else 0x6C, if b == 0x74 then 0x65 else 0x6C;
    if bytes[i + 1] != second || bytes[i + 2] != third || bytes[i + 3] != fourth { return false, Null, i; }
    Utf8.Peek(bytes, i as nat + 1, text, k + 1);
    Utf8.Peek(bytes, i as nat + 2, text, k + 2);
    Utf8.Peek(bytes, i as nat + 3, text, k + 3);
    assert text[k..k + 4] == if b == 0x74 then "true" else "null";
    return true, if b == 0x74 then Bool(true) else Null, i + 4;
  }

  // What the loops over arrays and objects say about the text, step by step.

  lemma StringIs(s: string, i: nat, depth: nat, text: string, end: nat)
    requires i < |s| && s[i] == '"' && StringFrom(s, i + 1, "") == Success((text, end))
    ensures ValueAt(s, i, depth) == Success((String(text), end))
  {}

  lemma NumberIs(s: string, i: nat, depth: nat, json: Json, end: nat)
    requires i < |s| && (s[i] == '-' || Parse_.IsDigit(s[i])) && NumberAt(s, i) == Success((json, end))
    ensures ValueAt(s, i, depth) == Success((json, end))
  {}

  lemma EmptyArrayIs(s: string, i: nat, depth: nat, close: nat)
    requires i < close < |s| && s[i] == '[' && depth > 0 && SkipSpace(s, i + 1) == close && s[close] == ']'
    ensures ValueAt(s, i, depth) == Success((Array([]), close + 1))
  {}

  // An array: its first item, and what ItemsFrom makes of the rest.
  lemma ArrayIs(s: string, i: nat, depth: nat, first: nat, item: Json, end: nat, items: seq<Json>, last: nat)
    requires i < first <= |s| && s[i] == '[' && depth > 0 && SkipSpace(s, i + 1) == first && (first < |s| ==> s[first] != ']')
    requires ValueAt(s, first, depth - 1) == Success((item, end)) && ItemsFrom(s, end, depth - 1, [item]) == Success((items, last))
    ensures ValueAt(s, i, depth) == Success((Array(items), last))
  {}

  // One more item: a comma at `comma`, and its value at `start`.
  lemma NextItemIs(s: string, i: nat, depth: nat, done: seq<Json>, comma: nat, start: nat, item: Json, end: nat)
    requires i <= comma < start <= |s| && SkipSpace(s, i) == comma && s[comma] == ',' && SkipSpace(s, comma + 1) == start
    requires ValueAt(s, start, depth) == Success((item, end))
    ensures ItemsFrom(s, i, depth, done) == ItemsFrom(s, end, depth, done + [item])
  {
    assert NextItem(s, i, depth) == Success((Some(item), end));
  }

  lemma LastItemIs(s: string, i: nat, depth: nat, done: seq<Json>, close: nat)
    requires i <= close < |s| && SkipSpace(s, i) == close && s[close] == ']'
    ensures ItemsFrom(s, i, depth, done) == Success((done, close + 1))
  {
    assert NextItem(s, i, depth) == Success((None, close + 1));
  }

  lemma EmptyObjectIs(s: string, i: nat, depth: nat, close: nat)
    requires i < close < |s| && s[i] == '{' && depth > 0 && SkipSpace(s, i + 1) == close && s[close] == '}'
    ensures ValueAt(s, i, depth) == Success((Object([]), close + 1))
  {}

  lemma ObjectIs(s: string, i: nat, depth: nat, first: nat, field: (string, Json), end: nat, fields: seq<(string, Json)>, last: nat)
    requires i < first <= |s| && s[i] == '{' && depth > 0 && SkipSpace(s, i + 1) == first && (first < |s| ==> s[first] != '}')
    requires FieldAt(s, first, depth - 1) == Success((field, end)) && FieldsFrom(s, end, depth - 1, [field]) == Success((fields, last))
    ensures ValueAt(s, i, depth) == Success((Object(fields), last))
  {}

  lemma NextFieldIs(s: string, i: nat, depth: nat, done: seq<(string, Json)>, comma: nat, start: nat, field: (string, Json), end: nat)
    requires i <= comma < start <= |s| && SkipSpace(s, i) == comma && s[comma] == ',' && SkipSpace(s, comma + 1) == start
    requires FieldAt(s, start, depth) == Success((field, end))
    ensures FieldsFrom(s, i, depth, done) == FieldsFrom(s, end, depth, done + [field])
  {
    assert NextField(s, i, depth) == Success((Some(field), end));
  }

  lemma LastFieldIs(s: string, i: nat, depth: nat, done: seq<(string, Json)>, close: nat)
    requires i <= close < |s| && SkipSpace(s, i) == close && s[close] == '}'
    ensures FieldsFrom(s, i, depth, done) == Success((done, close + 1))
  {
    assert NextField(s, i, depth) == Success((None, close + 1));
  }

  // A field: its name from `i` on, a colon at `colon`, and its value at `start`.
  lemma FieldIs(s: string, i: nat, depth: nat, name: string, nameEnd: nat, colon: nat, start: nat, value: Json, end: nat)
    requires i < |s| && s[i] == '"' && StringFrom(s, i + 1, "") == Success((name, nameEnd))
    requires nameEnd <= colon < start <= |s| && SkipSpace(s, nameEnd) == colon && s[colon] == ':' && SkipSpace(s, colon + 1) == start
    requires ValueAt(s, start, depth) == Success((value, end))
    ensures FieldAt(s, i, depth) == Success(((name, value), end))
  {}

  // A value that can still contain `depth` levels of arrays and objects. It is made only when `build`; `value` is what it is.
  method ReadValue(bytes: seq<uint8>, n: uint32, i: uint32, depth: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, json: Json, end: uint32, ghost after: nat, ghost value: Json)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> ValueAt(text, k, depth as nat) == Success((value, after)) && (build ==> json == value)
    decreases n - i, 1
  {
    hide ValueAt;
    json, end, after, value := Null, i, k, Null;
    if i == n { return false, Null, i, k, Null; }
    Utf8.Peek(bytes, i as nat, text, k);
    var b := bytes[i];
    if b == Quote {
      var s;
      ghost var name;
      ok, s, end, after, name := ReadString(bytes, n, i + 1, build, text, k + 1);
      if ok { StringIs(text, k, depth as nat, name, after); }
      return ok, if build then String(s) else Null, end, after, String(name);
    }
    if b == 0x7B { ok, json, end, after, value := ReadObject(bytes, n, i, depth, build, text, k); return; }
    if b == 0x5B { ok, json, end, after, value := ReadArray(bytes, n, i, depth, build, text, k); return; }
    if b == Minus || IsDigitByte(b) {
      ok, json, end, after, value := ReadNumber(bytes, n, i, build, text, k);
      if ok { NumberIs(text, k, depth as nat, value, after); }
      return;
    }
    if b == 0x74 || b == 0x66 || b == 0x6E {
      ok, json, end := ReadWord(bytes, n, i, text, k);
      if !ok { return false, Null, i, k, Null; }
      return true, json, end, k + (end - i) as nat, json;
    }
    return false, Null, i, k, Null;
  }

  method ReadArray(bytes: seq<uint8>, n: uint32, i: uint32, depth: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, json: Json, end: uint32, ghost after: nat, ghost value: Json)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n && bytes[i] == 0x5B
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> ValueAt(text, k, depth as nat) == Success((value, after)) && (build ==> json == value)
    decreases n - i, 0
  {
    hide ValueAt, ItemsFrom, SkipSpace;
    json, end, after, value := Null, i, k, Null;
    Utf8.Peek(bytes, i as nat, text, k);
    if depth == 0 { return false, Null, i, k, Null; }
    var start := AfterSpace(bytes, n, i + 1, text, k + 1);
    ghost var first: nat := k + 1 + (start - i - 1) as nat;
    Utf8.Peek(bytes, start as nat, text, first);
    if start < n && bytes[start] == 0x5D {
      EmptyArrayIs(text, k, depth as nat, first);
      return true, Array([]), start + 1, first + 1, Array([]);
    }
    var item;
    ghost var one;
    ok, item, end, after, one := ReadValue(bytes, n, start, depth - 1, build, text, first);
    if !ok { return false, Null, i, k, Null; }
    var items: Buffer?<Json> := null;
    if build {
      items := new Buffer<Json>(4);
      items.Put(item);
    }
    ghost var done, firstEnd := [one], after;
    ghost var whole := ItemsFrom(text, firstEnd, depth as nat - 1, [one]);
    while true
      invariant i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
      invariant build ==> items != null && items.Valid() && fresh(items.Own()) && items.all == done
      invariant |done| > 0 && ValueAt(text, first, depth as nat - 1) == Success((done[0], firstEnd))
      invariant whole == ItemsFrom(text, firstEnd, depth as nat - 1, [done[0]]) == ItemsFrom(text, after, depth as nat - 1, done)
      decreases n - end
    {
      ghost var from: nat := after;
      var comma := AfterSpace(bytes, n, end, text, from);
      ghost var mark: nat := from + (comma - end) as nat;
      Utf8.Peek(bytes, comma as nat, text, mark);
      if comma == n { return false, Null, i, k, Null; }
      if bytes[comma] == 0x5D {
        LastItemIs(text, from, depth as nat - 1, done, mark);
        ArrayIs(text, k, depth as nat, first, done[0], firstEnd, done, mark + 1);
        if build {
          var all := items.Contents();
          json := Array(all);
        }
        return true, json, comma + 1, mark + 1, Array(done);
      }
      if bytes[comma] != Comma { return false, Null, i, k, Null; }
      start := AfterSpace(bytes, n, comma + 1, text, mark + 1);
      ghost var next: nat := mark + 1 + (start - comma - 1) as nat;
      ok, item, end, after, one := ReadValue(bytes, n, start, depth - 1, build, text, next);
      if !ok { return false, Null, i, k, Null; }
      NextItemIs(text, from, depth as nat - 1, done, mark, next, one, after);
      if build { items.Put(item); }
      done := done + [one];
    }
  }

  method ReadObject(bytes: seq<uint8>, n: uint32, i: uint32, depth: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, json: Json, end: uint32, ghost after: nat, ghost value: Json)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && i < n && bytes[i] == 0x7B
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> ValueAt(text, k, depth as nat) == Success((value, after)) && (build ==> json == value)
    decreases n - i, 0
  {
    hide ValueAt, FieldsFrom, FieldAt, SkipSpace;
    json, end, after, value := Null, i, k, Null;
    Utf8.Peek(bytes, i as nat, text, k);
    if depth == 0 { return false, Null, i, k, Null; }
    var start := AfterSpace(bytes, n, i + 1, text, k + 1);
    ghost var first: nat := k + 1 + (start - i - 1) as nat;
    Utf8.Peek(bytes, start as nat, text, first);
    if start < n && bytes[start] == 0x7D {
      EmptyObjectIs(text, k, depth as nat, first);
      return true, Object([]), start + 1, first + 1, Object([]);
    }
    var name, item;
    ghost var one;
    ok, name, item, end, after, one := ReadField(bytes, n, start, depth - 1, build, text, first);
    if !ok { return false, Null, i, k, Null; }
    var fields: Buffer?<(string, Json)> := null;
    if build {
      fields := new Buffer<(string, Json)>(4);
      fields.Put((name, item));
    }
    ghost var done, firstEnd := [one], after;
    ghost var whole := FieldsFrom(text, firstEnd, depth as nat - 1, [one]);
    while true
      invariant i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
      invariant build ==> fields != null && fields.Valid() && fresh(fields.Own()) && fields.all == done
      invariant |done| > 0 && FieldAt(text, first, depth as nat - 1) == Success((done[0], firstEnd))
      invariant whole == FieldsFrom(text, firstEnd, depth as nat - 1, [done[0]]) == FieldsFrom(text, after, depth as nat - 1, done)
      decreases n - end
    {
      ghost var from: nat := after;
      var comma := AfterSpace(bytes, n, end, text, from);
      ghost var mark: nat := from + (comma - end) as nat;
      Utf8.Peek(bytes, comma as nat, text, mark);
      if comma == n { return false, Null, i, k, Null; }
      if bytes[comma] == 0x7D {
        LastFieldIs(text, from, depth as nat - 1, done, mark);
        ObjectIs(text, k, depth as nat, first, done[0], firstEnd, done, mark + 1);
        if build {
          var all := fields.Contents();
          json := Object(all);
        }
        return true, json, comma + 1, mark + 1, Object(done);
      }
      if bytes[comma] != Comma { return false, Null, i, k, Null; }
      start := AfterSpace(bytes, n, comma + 1, text, mark + 1);
      ghost var next: nat := mark + 1 + (start - comma - 1) as nat;
      ok, name, item, end, after, one := ReadField(bytes, n, start, depth - 1, build, text, next);
      if !ok { return false, Null, i, k, Null; }
      NextFieldIs(text, from, depth as nat - 1, done, mark, next, one, after);
      if build { fields.Put((name, item)); }
      done := done + [one];
    }
  }

  method ReadField(bytes: seq<uint8>, n: uint32, i: uint32, depth: uint32, build: bool, ghost text: string, ghost k: nat)
    returns (ok: bool, name: string, json: Json, end: uint32, ghost after: nat, ghost field: (string, Json))
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures ok ==> i < end <= n && Utf8.Aligned(bytes, end as nat, text, after)
    ensures ok ==> FieldAt(text, k, depth as nat) == Success((field, after)) && (build ==> (name, json) == field)
    decreases n - i, 2
  {
    hide ValueAt, FieldAt, SkipSpace;
    name, json, end, after, field := "", Null, i, k, ("", Null);
    Utf8.Peek(bytes, i as nat, text, k);
    if i == n || bytes[i] != Quote { return false, "", Null, i, k, field; }
    ghost var key, value, nameEnd;
    ok, name, end, nameEnd, key := ReadString(bytes, n, i + 1, build, text, k + 1);
    if !ok { return false, "", Null, i, k, field; }
    var colon := AfterSpace(bytes, n, end, text, nameEnd);
    ghost var mark: nat := nameEnd + (colon - end) as nat;
    Utf8.Peek(bytes, colon as nat, text, mark);
    if colon == n || bytes[colon] != Colon { return false, "", Null, i, k, field; }
    var start := AfterSpace(bytes, n, colon + 1, text, mark + 1);
    ghost var first: nat := mark + 1 + (start - colon - 1) as nat;
    ok, json, end, after, value := ReadValue(bytes, n, start, depth, build, text, first);
    if ok { FieldIs(text, k, depth as nat, key, nameEnd, mark, first, value, after); }
    field := (key, value);
  }

  // ---------------------------------------------------------------- values at a place
  // For Plus.Schema, which reads a value of a type from the bytes, without the tree in between.

  // Bytes that are a text, and how many they are.
  datatype Input = Input(bytes: seq<uint8>, n: uint32)

  type Source = s: Input | s.n as nat == |s.bytes| <= Most && Utf8.Decode(s.bytes).Success? witness Input([], 0)

  ghost function TextOf(s: Source): string {
    Utf8.Decode(s.bytes).value
  }

  // The value that begins at byte `i`, and the byte after it: what Json.ValueAt says for the text, at the characters of these bytes.
  ghost function Value(s: Source, i: uint32, depth: uint32): Option<(Json, uint32)> {
    var text := TextOf(s);
    match Utf8.CharAt(s.bytes, i as nat, text)
    case None => None
    case Some(k) =>
      match ValueAt(text, k, depth as nat)
      case Failure(_) => None
      case Success((json, after)) =>
        var end := Utf8.ByteAt(s.bytes, text, after);
        if end.Some? && end.value <= s.n as nat then Some((json, end.value as uint32)) else None
  }

  lemma ValueIs(s: Source, i: uint32, depth: uint32, k: nat, json: Json, after: nat, end: uint32)
    requires Utf8.Aligned(s.bytes, i as nat, TextOf(s), k) && ValueAt(TextOf(s), k, depth as nat) == Success((json, after))
    requires end <= s.n && Utf8.Aligned(s.bytes, end as nat, TextOf(s), after)
    ensures Value(s, i, depth) == Some((json, end))
  {
    Utf8.AlignedIs(s.bytes, i as nat, TextOf(s), k);
    Utf8.AlignedIs(s.bytes, end as nat, TextOf(s), after);
  }

  // The bytes with which a value can begin.
  predicate StartsValue(b: uint8) {
    b == Quote || b == 0x7B || b == 0x5B || b == Minus || IsDigitByte(b) || b == 0x74 || b == 0x66 || b == 0x6E
  }

  lemma NotAValue(s: Source, i: uint32, depth: uint32)
    requires i >= s.n || !StartsValue(s.bytes[i])
    ensures Value(s, i, depth) == None
  {
    var text := TextOf(s);
    var at := Utf8.CharAt(s.bytes, i as nat, text);
    if at.Some? {
      Utf8.Peek(s.bytes, i as nat, text, at.value);
    }
  }

  // What Value says in characters, for the character `k` at which byte `i` is.
  lemma ValueAtOf(s: Source, i: uint32, depth: uint32, k: nat) returns (after: nat)
    requires Utf8.Aligned(s.bytes, i as nat, TextOf(s), k) && Value(s, i, depth).Some?
    ensures ValueAt(TextOf(s), k, depth as nat) == Success((Value(s, i, depth).value.0, after))
    ensures i < Value(s, i, depth).value.1 <= s.n && Utf8.Aligned(s.bytes, Value(s, i, depth).value.1 as nat, TextOf(s), after)
  {
    Utf8.AlignedIs(s.bytes, i as nat, TextOf(s), k);
    after := ValueAt(TextOf(s), k, depth as nat).value.1;
    var end := Utf8.AlignedLater(s.bytes, i as nat, TextOf(s), k, after);
    Utf8.AlignedOnce(s.bytes, end, Value(s, i, depth).value.1 as nat, TextOf(s), after, after);
    Utf8.AlignedOnce(s.bytes, i as nat, end, TextOf(s), k, after);
  }

  // Only the word is null.
  lemma NotNull(s: Source, i: uint32, depth: uint32)
    requires i >= s.n || s.bytes[i] != 0x6E
    ensures Value(s, i, depth).Some? ==> !Value(s, i, depth).value.0.Null?
  {
    var text := TextOf(s);
    var at := Utf8.CharAt(s.bytes, i as nat, text);
    if at.Some? {
      Utf8.Peek(s.bytes, i as nat, text, at.value);
    }
  }

  // The value at `i` as a tree.
  function Tree(s: Source, i: uint32, depth: uint32): Option<(Json, uint32)> {
    Value(s, i, depth)
  } by method {
    if i >= s.n || !StartsValue(s.bytes[i]) {
      NotAValue(s, i, depth);
      return None;
    }
    ghost var text := TextOf(s);
    ghost var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
    var ok, json, end, after, value := ReadValue(s.bytes, s.n, i, depth, true, text, k);
    if ok {
      ValueIs(s, i, depth, k, json, after, end);
      return Some((json, end));
    }
    return SlowTree(s, i, depth);
  }

  // The same by way of the text, for what the loops did not read: slowly, and so that it is known and not guessed that there is
  // no value.
  function SlowTree(s: Source, i: uint32, depth: uint32): Option<(Json, uint32)>
    requires i < s.n && s.bytes[i] < 0x80
  {
    Value(s, i, depth)
  } by method {
    var text := Utf8.Decode(s.bytes).value;
    var rest := Utf8.Decode(s.bytes[i..]);
    ghost var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
    Utf8.DecodeFromRest(s.bytes, i as nat, 0);
    Utf8.AlignedIs(s.bytes, i as nat, text, k);
    var at: nat := |text| - |rest.value|;
    assert at == k;
    match ValueAt(text, at, depth as nat) {
      case Failure(_) => return None;
      case Success((json, after)) =>
        ghost var j := Utf8.AlignedLater(s.bytes, i as nat, text, k, after);
        Utf8.AlignedIs(s.bytes, j, text, after);
        Utf8.LengthOfDecoded(s.bytes, j);
        var left := Size(Utf8.Encode(text[after..]));
        return Some((json, s.n - left));
    }
  }

  // What reading at a place gives: a value and the byte after it, or nothing.
  datatype Scanned<T> = No | Yes(value: T, end: uint32)

  // A function that reads a value of a type at byte `i`, with `depth` levels of arrays and objects left.
  type Scanner<T> = (Source, uint32, uint32) -> Scanned<T>

  // What such a function has to return for a type that `read` reads from a tree: what `read` makes of the value at `i`.
  ghost function Spec<T, E>(read: Json -> Result<T, E>, s: Source, i: uint32, depth: uint32): Scanned<T> {
    match Value(s, i, depth)
    case None => No
    case Some((json, end)) =>
      match read(json)
      case Success(value) => Yes(value, end)
      case Failure(_) => No
  }

  // The scanner that every `read` has: make the tree at `i`, and read that.
  function ScanTree<T, E>(read: Json -> Result<T, E>, s: Source, i: uint32, depth: uint32): Scanned<T> {
    Spec(read, s, i, depth)
  } by method {
    match Tree(s, i, depth) {
      case None => return No;
      case Some((json, end)) =>
        match read(json) {
          case Success(value) => return Yes(value, end);
          case Failure(_) => return No;
        }
    }
  }

  // ---------------------------------------------------------------- simple values at a place

  // The number at `i`, when it is written as most are: see ReadUsual.
  method ReadDecimal(s: Source, i: uint32, depth: uint32) returns (ok: bool, negative: bool, size: uint64, places: uint32, end: uint32)
    ensures ok ==> Value(s, i, depth) == Some((Number(if negative then -(size as int) else size as int, -(places as int)), end))
  {
    var bytes, n := s.bytes, s.n;
    if i >= n || !(bytes[i] == Minus || IsDigitByte(bytes[i])) { return false, false, 0, 0, i; }
    ghost var text := TextOf(s);
    ghost var k := Utf8.AsciiIsAligned(bytes, i as nat, text);
    ghost var after;
    Utf8.Peek(bytes, i as nat, text, k);
    ok, negative, size, places, end, after := ReadUsual(bytes, n, i, text, k);
    if ok {
      ghost var json := Number(if negative then -(size as int) else size as int, -(places as int));
      NumberIs(text, k, depth as nat, json, after);
      ValueIs(s, i, depth, k, json, after, end);
    }
  }

  // The string at `i`.
  function ScanString(s: Source, i: uint32, depth: uint32): Scanned<string> {
    match Value(s, i, depth)
    case Some((String(text), end)) => Yes(text, end)
    case _ => No
  } by method {
    if i < s.n && s.bytes[i] == Quote {
      ghost var text := TextOf(s);
      ghost var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
      Utf8.Peek(s.bytes, i as nat, text, k);
      var ok, value, end, after, name := ReadString(s.bytes, s.n, i + 1, true, text, k + 1);
      if ok {
        StringIs(text, k, depth as nat, name, after);
        ValueIs(s, i, depth, k, String(name), after, end);
        return Yes(value, end);
      }
    }
    match Tree(s, i, depth) {
      case Some((String(text), end)) => return Yes(text, end);
      case _ => return No;
    }
  }

  // true or false at `i`.
  function ScanBool(s: Source, i: uint32, depth: uint32): Scanned<bool> {
    match Value(s, i, depth)
    case Some((Bool(value), end)) => Yes(value, end)
    case _ => No
  } by method {
    if i < s.n && (s.bytes[i] == 0x74 || s.bytes[i] == 0x66) {
      ghost var text := TextOf(s);
      ghost var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
      var ok, json, end := ReadWord(s.bytes, s.n, i, text, k);
      if ok && json.Bool? {
        ValueIs(s, i, depth, k, json, k + (end - i) as nat, end);
        return Yes(json.value, end);
      }
    }
    match Tree(s, i, depth) {
      case Some((Bool(value), end)) => return Yes(value, end);
      case _ => return No;
    }
  }

  // ---------------------------------------------------------------- fields at a place
  // For the scanner of an object that takes its fields in the order of its schema. A scanner is a function, so these are
  // functions of the bytes alone; the lemmas say what they mean for the text.

  // Where white space ends.
  function SpaceEnd(bytes: seq<uint8>, n: uint32, i: uint32): (end: uint32)
    requires n as nat == |bytes|
    ensures i <= end && (i <= n ==> end <= n)
    decreases n as int - i as int
  {
    if i < n && IsSpaceByte(bytes[i]) then SpaceEnd(bytes, n, i + 1) else i
  } by method {
    end := i;
    while end < n && IsSpaceByte(bytes[end])
      invariant i <= end && (i <= n ==> end <= n) && SpaceEnd(bytes, n, i) == SpaceEnd(bytes, n, end)
    {
      end := end + 1;
    }
  }

  lemma SpaceEndIs(bytes: seq<uint8>, n: uint32, i: uint32, text: string, k: nat)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k)
    ensures SkipSpace(text, k) == k + (SpaceEnd(bytes, n, i) - i) as nat
    ensures Utf8.Aligned(bytes, SpaceEnd(bytes, n, i) as nat, text, SkipSpace(text, k))
    decreases n - i
  {
    Utf8.Peek(bytes, i as nat, text, k);
    if i < n && IsSpaceByte(bytes[i]) {
      SpaceEndIs(bytes, n, i + 1, text, k + 1);
    }
  }

  // The bytes that a name is compared by: ASCII that stands for itself in a string.
  predicate IsNameByte(b: uint8) {
    0x20 <= b < 0x80 && b != Quote && b != Backslash
  }

  // Whether the string that goes on at `i` is `name`, written in such bytes. A name with other characters is never found
  // so, and its object is read in another way.
  predicate NameAt(bytes: seq<uint8>, n: uint32, i: uint32, name: string, length: uint32)
    requires n as nat == |bytes| && length as nat == |name|
  {
    && i as nat + length as nat < n as nat
    && bytes[i as nat + length as nat] == Quote
    && forall m: nat | m < length as nat :: NameByteAt(bytes, i as nat + m, name[m])
  } by method {
    if i >= n || n - i <= length || bytes[i + length] != Quote { return false; }
    for m: uint32 := 0 to length
      invariant forall j: nat | j < m as nat :: NameByteAt(bytes, i as nat + j, name[j])
    {
      var b := bytes[i + m];
      if !(0x20 <= b < 0x80 && b != Quote && b != Backslash) || b as char != name[m] {
        assert !NameByteAt(bytes, i as nat + m as nat, name[m]);
        return false;
      }
      assert NameByteAt(bytes, i as nat + m as nat, name[m]);
    }
    return true;
  }

  predicate NameByteAt(bytes: seq<uint8>, at: nat, c: char)
    requires at < |bytes|
  {
    IsNameByte(bytes[at]) && bytes[at] as char == c
  }

  lemma NameAtIs(bytes: seq<uint8>, n: uint32, i: uint32, name: string, length: uint32, text: string, k: nat)
    requires Reading(bytes, n, text) && Utf8.Aligned(bytes, i as nat, text, k) && length as nat == |name|
    requires NameAt(bytes, n, i, name, length)
    ensures StringFrom(text, k, "") == Success((name, k + |name| + 1))
    ensures Utf8.Aligned(bytes, i as nat + |name| + 1, text, k + |name| + 1)
  {
    var m: nat := 0;
    while m < |name|
      invariant m <= |name| && Utf8.Aligned(bytes, i as nat + m, text, k + m) && text[k..k + m] == name[..m]
      invariant forall j | k <= j < k + m :: IsPlain(text[j])
    {
      Utf8.Peek(bytes, i as nat + m, text, k + m);
      assert NameByteAt(bytes, i as nat + m, name[m]);
      OneMore(text, k, k + m);
      assert name[..m + 1] == name[..m] + [name[m]];
      m := m + 1;
    }
    Utf8.Peek(bytes, i as nat + m, text, k + m);
    assert name[..m] == name;
    Text.SkipWhileIs(text, k, k + |name|, IsPlain);
    StringFromEnd(text, k, "", k + |name|);
    assert "" + text[k..k + |name|] == name;
  }

  // Where the value of the next field of an object begins, when that field is `name`; 0 when it is another one, or there
  // is none. `c` is the byte after the '{' at `open`, or after the value of a field.
  function FieldValueAt(bytes: seq<uint8>, n: uint32, open: uint32, c: uint32, name: string, length: uint32): (v: uint32)
    requires n as nat == |bytes| && length as nat == |name|
  {
    var p := SpaceEnd(bytes, n, c);
    var start :=
      if open < c && c - 1 == open then p
      else if p < n && bytes[p] == Comma then SpaceEnd(bytes, n, p + 1)
      else n;
    if start < n && bytes[start] == Quote && NameAt(bytes, n, start + 1, name, length) then
      var colon := SpaceEnd(bytes, n, start + 1 + length + 1);
      if colon < n && bytes[colon] == Colon then SpaceEnd(bytes, n, colon + 1) else 0
    else 0
  } by method {
    // The same, but SpaceEnd is called only where there is white space: most JSON for programs has none.
    var p := c;
    if p < n && IsSpaceByte(bytes[p]) { p := SpaceEnd(bytes, n, p); }
    var start := p;
    if !(open < c && c - 1 == open) {
      if p < n && bytes[p] == Comma {
        start := p + 1;
        if start < n && IsSpaceByte(bytes[start]) { start := SpaceEnd(bytes, n, start); }
      } else {
        start := n;
      }
    }
    if !(start < n && bytes[start] == Quote) { return 0; }
    var named := NameAt(bytes, n, start + 1, name, length);
    if !named { return 0; }
    var colon := start + 1 + length + 1;
    if colon < n && IsSpaceByte(bytes[colon]) { colon := SpaceEnd(bytes, n, colon); }
    if !(colon < n && bytes[colon] == Colon) { return 0; }
    v := colon + 1;
    if v < n && IsSpaceByte(bytes[v]) { v := SpaceEnd(bytes, n, v); }
  }

  // What it found: the field begins at character `start`, after a comma at `comma` unless it is the first one, and it
  // is the field (name, value) for the value that is at the place found.
  lemma FieldValueIs(s: Source, open: uint32, c: uint32, name: string, length: uint32, depth: uint32, k: nat)
    returns (comma: nat, start: nat, after: nat)
    requires length as nat == |name| && Utf8.Aligned(s.bytes, c as nat, TextOf(s), k)
    requires FieldValueAt(s.bytes, s.n, open, c, name, length) != 0
    requires Value(s, FieldValueAt(s.bytes, s.n, open, c, name, length), depth).Some?
    ensures k <= start < after <= |TextOf(s)|
    ensures FieldAt(TextOf(s), start, depth as nat)
         == Success(((name, Value(s, FieldValueAt(s.bytes, s.n, open, c, name, length), depth).value.0), after))
    ensures c < Value(s, FieldValueAt(s.bytes, s.n, open, c, name, length), depth).value.1
    ensures Utf8.Aligned(s.bytes, Value(s, FieldValueAt(s.bytes, s.n, open, c, name, length), depth).value.1 as nat, TextOf(s), after)
    ensures open < c && c - 1 == open ==> start == SkipSpace(TextOf(s), k)
    ensures !(open < c && c - 1 == open) ==>
              k <= comma < start && comma == SkipSpace(TextOf(s), k) && TextOf(s)[comma] == ',' && start == SkipSpace(TextOf(s), comma + 1)
  {
    var bytes, n, text := s.bytes, s.n, TextOf(s);
    var p := SpaceEnd(bytes, n, c);
    SpaceEndIs(bytes, n, c, text, k);
    comma := SkipSpace(text, k);
    var from := p;
    if open < c && c - 1 == open {
      start := comma;
    } else {
      Utf8.Peek(bytes, p as nat, text, comma);
      from := SpaceEnd(bytes, n, p + 1);
      SpaceEndIs(bytes, n, p + 1, text, comma + 1);
      start := SkipSpace(text, comma + 1);
    }
    Utf8.Peek(bytes, from as nat, text, start);
    NameAtIs(bytes, n, from + 1, name, length, text, start + 1);
    var nameEnd: nat := start + 1 + |name| + 1;
    var colon := SpaceEnd(bytes, n, from + 1 + length + 1);
    SpaceEndIs(bytes, n, from + 1 + length + 1, text, nameEnd);
    var mark := SkipSpace(text, nameEnd);
    Utf8.Peek(bytes, colon as nat, text, mark);
    var v := SpaceEnd(bytes, n, colon + 1);
    SpaceEndIs(bytes, n, colon + 1, text, mark + 1);
    var first := SkipSpace(text, mark + 1);
    after := ValueAtOf(s, v, depth, first);
    FieldIs(text, start, depth as nat, name, nameEnd, mark, first, Value(s, v, depth).value.0, after);
  }

  // ---------------------------------------------------------------- fields that a schema does not know
  // An object can have fields that its schema has no property for, and they count for nothing. These functions find where
  // they end, so that the scanner of an object can pass over them.

  // Where the value at `i` ends; 0 when there is none.
  function ValueEnd(s: Source, i: uint32, depth: uint32): uint32 {
    match Value(s, i, depth)
    case Some((_, end)) => end
    case None => 0
  } by method {
    if i < s.n && StartsValue(s.bytes[i]) {
      ghost var text := TextOf(s);
      ghost var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
      var ok, json, end, after, value := ReadValue(s.bytes, s.n, i, depth, false, text, k);
      if ok {
        ValueIs(s, i, depth, k, value, after, end);
        return end;
      }
    }
    match Tree(s, i, depth) {
      case Some((_, end)) => return end;
      case None => return 0;
    }
  }

  // The names of the properties of an object, each with its length.
  type Names = names: seq<(string, uint32)> | forall j | 0 <= j < |names| :: names[j].1 as nat == |names[j].0|

  predicate IsKnown(name: string, names: Names) {
    exists j | 0 <= j < |names| :: names[j].0 == name
  } by method {
    for j := 0 to |names|
      invariant forall m | 0 <= m < j :: names[m].0 != name
    {
      if names[j].0 == name { return true; }
    }
    return false;
  }

  // Where the next field of an object begins: `c` is the byte after the '{' at `open`, or after the value of a field,
  // and then a comma comes first. The length of the bytes when no field can follow.
  function FieldStart(bytes: seq<uint8>, n: uint32, open: uint32, c: uint32): uint32
    requires n as nat == |bytes|
  {
    var p := SpaceEnd(bytes, n, c);
    if open < c && c - 1 == open then p
    else if p < n && bytes[p] == Comma then SpaceEnd(bytes, n, p + 1)
    else n
  }

  // The byte after the next field of an object, when its name is none of `names`. 0 when it is one of them, or when no
  // field follows. 1 when it is none of them and is no field in JSON: nothing can be read after it.
  function UnknownEnd(s: Source, names: Names, open: uint32, c: uint32, depth: uint32): uint32 {
    var start := FieldStart(s.bytes, s.n, open, c);
    if start < s.n && s.bytes[start] == Quote then
      match ScanString(s, start, depth)
      case No => 1
      case Yes(name, nameEnd) =>
        if IsKnown(name, names) then 0
        else
          var colon := SpaceEnd(s.bytes, s.n, nameEnd);
          if colon < s.n && s.bytes[colon] == Colon then
            var end := ValueEnd(s, SpaceEnd(s.bytes, s.n, colon + 1), depth);
            if end == 0 then 1 else end
          else 1
    else 0
  } by method {
    var start := FieldStart(s.bytes, s.n, open, c);
    if !(start < s.n && s.bytes[start] == Quote) { return 0; }
    // Most often it is a field of the schema, and that is seen without making its name.
    for j := 0 to |names| {
      var known := NameAt(s.bytes, s.n, start + 1, names[j].0, names[j].1);
      if known {
        NameAtIsString(s, start, names[j].0, names[j].1, depth);
        assert IsKnown(names[j].0, names);
        return 0;
      }
    }
    match ScanString(s, start, depth) {
      case No => return 1;
      case Yes(name, nameEnd) =>
        var known := IsKnown(name, names);
        if known { return 0; }
        var colon := SpaceEnd(s.bytes, s.n, nameEnd);
        if !(colon < s.n && s.bytes[colon] == Colon) { return 1; }
        var value := SpaceEnd(s.bytes, s.n, colon + 1);
        var end := ValueEnd(s, value, depth);
        return if end == 0 then 1 else end;
    }
  }

  // A name that NameAt found is the string there.
  lemma NameAtIsString(s: Source, i: uint32, name: string, length: uint32, depth: uint32)
    requires i < s.n && s.bytes[i] == Quote && length as nat == |name| && NameAt(s.bytes, s.n, i + 1, name, length)
    ensures ScanString(s, i, depth) == Yes(name, i + 1 + length + 1)
  {
    var text := TextOf(s);
    var k := Utf8.AsciiIsAligned(s.bytes, i as nat, text);
    Utf8.Peek(s.bytes, i as nat, text, k);
    NameAtIs(s.bytes, s.n, i + 1, name, length, text, k + 1);
    StringIs(text, k, depth as nat, name, k + 1 + |name| + 1);
    ValueIs(s, i, depth, k, String(name), k + 1 + |name| + 1, i + 1 + length + 1);
  }

  // The other way round of StringIs.
  lemma StringWas(s: string, i: nat, depth: nat, text: string, end: nat)
    requires i < |s| && s[i] == '"' && ValueAt(s, i, depth) == Success((String(text), end))
    ensures StringFrom(s, i + 1, "") == Success((text, end))
  {}

  // What it found: a field (name, value) that begins at character `start`, after a comma at `comma` unless it is the first.
  lemma UnknownEndIs(s: Source, names: Names, open: uint32, c: uint32, depth: uint32, k: nat)
    returns (comma: nat, start: nat, after: nat, field: (string, Json))
    requires Utf8.Aligned(s.bytes, c as nat, TextOf(s), k) && UnknownEnd(s, names, open, c, depth) > 1
    ensures k <= start < after <= |TextOf(s)| && !IsKnown(field.0, names)
    ensures FieldAt(TextOf(s), start, depth as nat) == Success((field, after))
    ensures c < UnknownEnd(s, names, open, c, depth) <= s.n
    ensures Utf8.Aligned(s.bytes, UnknownEnd(s, names, open, c, depth) as nat, TextOf(s), after)
    ensures open < c && c - 1 == open ==> start == SkipSpace(TextOf(s), k)
    ensures !(open < c && c - 1 == open) ==>
              k <= comma < start && comma == SkipSpace(TextOf(s), k) && TextOf(s)[comma] == ',' && start == SkipSpace(TextOf(s), comma + 1)
  {
    hide ValueAt, FieldAt, SkipSpace, StringFrom, Value, NameAt, SpaceEnd;
    var bytes, n, text := s.bytes, s.n, TextOf(s);
    var p := SpaceEnd(bytes, n, c);
    SpaceEndIs(bytes, n, c, text, k);
    comma := SkipSpace(text, k);
    var from := p;
    if open < c && c - 1 == open {
      start := comma;
    } else {
      Utf8.Peek(bytes, p as nat, text, comma);
      from := SpaceEnd(bytes, n, p + 1);
      SpaceEndIs(bytes, n, p + 1, text, comma + 1);
      start := SkipSpace(text, comma + 1);
    }
    assert from == FieldStart(bytes, n, open, c);
    Utf8.Peek(bytes, from as nat, text, start);
    var name, nameEndAt := ScanString(s, from, depth).value, ScanString(s, from, depth).end;
    assert Value(s, from, depth) == Some((String(name), nameEndAt));
    var nameEnd := ValueAtOf(s, from, depth, start);
    StringWas(text, start, depth as nat, name, nameEnd);
    var colon := SpaceEnd(bytes, n, nameEndAt);
    SpaceEndIs(bytes, n, nameEndAt, text, nameEnd);
    var mark := SkipSpace(text, nameEnd);
    Utf8.Peek(bytes, colon as nat, text, mark);
    var v := SpaceEnd(bytes, n, colon + 1);
    SpaceEndIs(bytes, n, colon + 1, text, mark + 1);
    var first := SkipSpace(text, mark + 1);
    after := ValueAtOf(s, v, depth, first);
    field := (name, Value(s, v, depth).value.0);
    FieldIs(text, start, depth as nat, name, nameEnd, mark, first, field.1, after);
  }

  // The byte after the fields that follow `c` and have none of `names`: `c` when the next field is one of them, or the
  // object ends. 0 when one of them is no field in JSON. Then the object is no JSON either, and whoever asks need not go on.
  function UnknownsEnd(s: Source, names: Names, open: uint32, c: uint32, depth: uint32): (end: uint32)
    ensures end == 0 || c <= end
    decreases s.n as int - c as int
  {
    var next := UnknownEnd(s, names, open, c, depth);
    if next == 1 then 0
    else if c < next <= s.n then UnknownsEnd(s, names, open, next, depth)
    else c
  } by method {
    end := c;
    while true
      invariant c <= end && UnknownsEnd(s, names, open, c, depth) == UnknownsEnd(s, names, open, end, depth)
      decreases s.n as int - end as int
    {
      var next := UnknownEnd(s, names, open, end, depth);
      if next == 1 { return 0; }
      if !(end < next <= s.n) { return end; }
      end := next;
    }
  }
}
