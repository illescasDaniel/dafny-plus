// Plus.JsonBytes: JSON as the UTF-8 bytes that go into a file or an answer, without making the text first.
module Plus.JsonBytes {
  import opened Std.BoundedInts
  import opened Buffers
  import opened J = Json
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
}
