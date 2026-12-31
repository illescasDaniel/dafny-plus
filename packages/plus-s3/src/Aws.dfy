// Plus.Aws: the signature that Amazon's services, and all that speak like S3, want with a request (Signature Version 4). Pure.
//
//   Aws.Headers(request, scope, keys, now)          // the headers to send, with the signature in them
//   Aws.Query(request, scope, keys, now, 600)       // the query of a link that others can use for ten minutes
//
// Proved: what is signed says exactly which request it is for, so the signature of one is not the signature of another (SignsOneRequest).
module Plus.Aws {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Date
  import Format
  import Hash
  import Hex
  import Sort
  import Text
  import Url
  import Utf8

  // `session` is for keys that end after some hours. `secret` is one: do not print keys or write them to a log.
  datatype Keys = Keys(id: string, secret: string, session: Option<string> := None)

  // Which service is asked, and where: Scope("eu-west-1", "s3").
  datatype Scope = Scope(region: string, service: string)

  // The path in its parts, and nothing encoded yet. The headers are those that are signed, with `host`: each name once, in lower case, and values without spaces at their ends or two in a row.
  // `body` is the SHA-256 of the body in hexadecimal digits,
  // or Unsigned.
  datatype Request = Request(verb: string, path: seq<string>, query: seq<(string, string)>, headers: seq<(string, string)>, body: string)
  {
    function InOrder(): (r: Request) { this.(query := Sort.Sorted(query, EncodedAtMost), headers := Sort.Sorted(headers, NameAtMost)) }
  }

  const Unsigned := "UNSIGNED-PAYLOAD"
  const Algorithm := "AWS4-HMAC-SHA256"

  // ---------------------------------------------------------------- what is signed

  // The request as text, always in the same way: the order of parameters and headers does not matter.
  function Canonical(request: Request): string { Text.Join(Lines(request.InOrder()), "\n") }

  function Lines(request: Request): (lines: seq<string>)
    ensures |lines| == 6 + |request.headers|
  {
    [request.verb, Url.FormatPath(request.path), Url.FormatQuery(request.query)]
    + HeaderLines(request.headers)
    + ["", Names(request.headers), request.body]
  }

  function HeaderLines(headers: seq<(string, string)>): seq<string> { seq(|headers|, i requires 0 <= i < |headers| => headers[i].0 + ":" + headers[i].1) }

  function Names(headers: seq<(string, string)>): string { Text.Join(NamesOf(headers), ";") }

  function NamesOf(headers: seq<(string, string)>): seq<string> { seq(|headers|, i requires 0 <= i < |headers| => headers[i].0) }

  // By the bytes of what is sent, as the standard wants.
  predicate EncodedAtMost(a: (string, string), b: (string, string)) {
    var x, y := Url.PercentEncode(a.0), Url.PercentEncode(b.0);
    if x == y then TextAtMost(Url.PercentEncode(a.1), Url.PercentEncode(b.1)) else TextAtMost(x, y)
  }

  predicate NameAtMost(a: (string, string), b: (string, string)) { TextAtMost(a.0, b.0) }

  predicate {:tailrecursion} TextAtMost(a: string, b: string, i: nat := 0)
    requires i <= |a| && i <= |b|
    decreases |a| - i
  { if i == |a| then true else if i == |b| then false else if a[i] != b[i] then a[i] < b[i] else TextAtMost(a, b, i + 1) }

  // ---------------------------------------------------------------- signing

  // "20261231T093000Z"
  function Time(milliseconds: int): string {
    var t := Date.OfUnixMilliseconds(milliseconds);
    Day(milliseconds) + "T" + Date.Digits(t.hour, 2) + Date.Digits(t.minute, 2) + Date.Digits(t.second, 2) + "Z"
  }

  function Day(milliseconds: int): string {
    var date := Date.OfUnixMilliseconds(milliseconds).date;
    Date.Digits(date.year, 4) + Date.Digits(date.month, 2) + Date.Digits(date.day, 2)
  }

  function Place(scope: Scope, now: int): string { Day(now) + "/" + scope.region + "/" + scope.service + "/aws4_request" }

  function Signature(request: Request, scope: Scope, keys: Keys, now: int): string {
    // All services but S3 see the path as it is on its way, and encode it once more.
    var seen := if scope.service == "s3" then request else request.(path := Url.EncodeAll(request.path));
    var text := Algorithm + "\n" + Time(now) + "\n" + Place(scope, now) + "\n" + Hex.OfBytes(Hash.Sha256(Utf8.Encode(Canonical(seen))));
    Hex.OfBytes(Hash.HmacSha256(KeyFor(scope, keys, now), Utf8.Encode(text)))
  }

  // One for each day, place and service.
  function KeyFor(scope: Scope, keys: Keys, now: int): seq<uint8> {
    var day := Hash.HmacSha256(Utf8.Encode("AWS4" + keys.secret), Utf8.Encode(Day(now)));
    var region := Hash.HmacSha256(day, Utf8.Encode(scope.region));
    Hash.HmacSha256(Hash.HmacSha256(region, Utf8.Encode(scope.service)), Utf8.Encode("aws4_request"))
  }

  // The headers of the request with what they need: the time, the session, and `authorization`.
  function Headers(request: Request, scope: Scope, keys: Keys, now: int): seq<(string, string)> {
    var signed := request.(headers := request.headers + [("x-amz-content-sha256", request.body), ("x-amz-date", Time(now))]
      + if keys.session.Some? then [("x-amz-security-token", keys.session.value)] else []);
    signed.headers + [("authorization", Algorithm + " Credential=" + keys.id + "/" + Place(scope, now) + ",SignedHeaders=" + Names(signed.InOrder().headers)
      + ",Signature=" + Signature(signed, scope, keys, now))]
  }

  // The query with the signature in it. Who has the link can do this one request until `seconds` have gone by.
  function Query(request: Request, scope: Scope, keys: Keys, now: int, seconds: nat): seq<(string, string)> {
    var more := [("X-Amz-Algorithm", Algorithm), ("X-Amz-Credential", keys.id + "/" + Place(scope, now)), ("X-Amz-Date", Time(now)), ("X-Amz-Expires", Format.Nat(seconds)),
      ("X-Amz-SignedHeaders", Names(request.InOrder().headers))] + if keys.session.Some? then [("X-Amz-Security-Token", keys.session.value)] else [];
    var signed := request.(query := request.query + more, body := Unsigned);
    signed.query + [("X-Amz-Signature", Signature(signed, scope, keys, now))]
  }

  // ---------------------------------------------------------------- what is proved

  // What a request has to be for the theorem: its headers are headers, and it has a path. Requests of Plus.S3 are.
  ghost predicate IsGood(request: Request) {
    && '\n' !in request.verb && '\n' !in request.body && request.path != []
    && forall h <- request.headers :: '\n' !in h.0 && ':' !in h.0 && '\n' !in h.1
  }

  // Two requests with the same text to sign are the same request, but for the order of the parameters and headers. So nobody can use a signature, or a link, for another verb, another
  // object, other parameters or another body.
  lemma SignsOneRequest(a: Request, b: Request)
    requires IsGood(a) && IsGood(b) && Canonical(a) == Canonical(b)
    ensures a.InOrder() == b.InOrder()
  {
    var x, y := a.InOrder(), b.InOrder();
    SortedIsGood(a);
    SortedIsGood(b);
    LinesAreLines(x);
    LinesAreLines(y);
    assert "\n" == ['\n'];
    Text.SplitJoin(Lines(x), '\n');
    Text.SplitJoin(Lines(y), '\n');
    assert Lines(x) == Lines(y);
    var n := |x.headers|;
    assert n == |y.headers|;
    assert Lines(x)[0] == x.verb && Lines(y)[0] == y.verb;
    assert Lines(x)[1] == Url.FormatPath(x.path) && Lines(y)[1] == Url.FormatPath(y.path);
    assert Lines(x)[2] == Url.FormatQuery(x.query) && Lines(y)[2] == Url.FormatQuery(y.query);
    assert Lines(x)[n + 5] == x.body && Lines(y)[n + 5] == y.body;
    PathIsRead(x.path);
    PathIsRead(y.path);
    Url.ParseQueryFormatQuery(x.query);
    Url.ParseQueryFormatQuery(y.query);
    forall i | 0 <= i < n ensures x.headers[i] == y.headers[i] {
      assert Lines(x)[3 + i] == x.headers[i].0 + ":" + x.headers[i].1;
      assert Lines(y)[3 + i] == y.headers[i].0 + ":" + y.headers[i].1;
      assert x.headers[i] in x.headers && y.headers[i] in y.headers;
      Url.CutAt(x.headers[i].0, ':', x.headers[i].1);
      Url.CutAt(y.headers[i].0, ':', y.headers[i].1);
      assert ":" == [':'];
    }
    assert x.headers == y.headers;
    assert Url.EncodeAll(x.path) == ([""] + Url.EncodeAll(x.path))[1..] == ([""] + Url.EncodeAll(y.path))[1..] == Url.EncodeAll(y.path);
    assert x.path == y.path;
    assert x.query == y.query;
  }

  lemma SortedIsGood(a: Request)
    requires IsGood(a)
    ensures IsGood(a.InOrder())
  {
    Sort.SortedIsPermutation(a.headers, NameAtMost);
    forall h <- a.InOrder().headers ensures h in a.headers { assert h in multiset(a.InOrder().headers); }
  }

  // None of them has an end of a line in it.
  lemma LinesAreLines(x: Request)
    requires IsGood(x)
    ensures forall line <- Lines(x) :: '\n' !in line
  {
    forall part <- Url.EncodeAll(x.path) ensures '\n' !in part { var i :| 0 <= i < |x.path| && part == Url.PercentEncode(x.path[i]); EncodedIsOneLine(Utf8.Encode(x.path[i])); }
    JoinedIsOneLine([""] + Url.EncodeAll(x.path), "/");
    PathText(x.path);
    forall part <- Url.FormatParameters(x.query) ensures '\n' !in part {
      var i :| 0 <= i < |x.query| && part == Url.PercentEncode(x.query[i].0) + "=" + Url.PercentEncode(x.query[i].1);
      EncodedIsOneLine(Utf8.Encode(x.query[i].0));
      EncodedIsOneLine(Utf8.Encode(x.query[i].1));
    }
    JoinedIsOneLine(Url.FormatParameters(x.query), "&");
    var names := NamesOf(x.headers);
    forall name <- names ensures '\n' !in name { var i :| 0 <= i < |x.headers| && name == x.headers[i].0; assert x.headers[i] in x.headers; }
    JoinedIsOneLine(names, ";");
    forall line <- HeaderLines(x.headers) ensures '\n' !in line { var i :| 0 <= i < |x.headers| && line == x.headers[i].0 + ":" + x.headers[i].1; assert x.headers[i] in x.headers; }
    forall line <- Lines(x) ensures '\n' !in line {
      var i :| 0 <= i < |Lines(x)| && line == Lines(x)[i];
      if 3 <= i < 3 + |x.headers| { assert line == HeaderLines(x.headers)[i - 3]; assert line in HeaderLines(x.headers); }
      else if i == 0 { assert line == x.verb; }
      else if i == 1 { assert line == Url.FormatPath(x.path); }
      else if i == 2 { assert line == Url.FormatQuery(x.query); }
      else if i == 3 + |x.headers| { assert line == ""; }
      else if i == 4 + |x.headers| { assert line == Names(x.headers); }
      else { assert line == x.body; }
    }
  }

  lemma PathText(path: seq<string>)
    requires path != []
    ensures Url.FormatPath(path) == Text.Join([""] + Url.EncodeAll(path), "/")
  { assert ([""] + Url.EncodeAll(path))[1..] == Url.EncodeAll(path); }

  lemma JoinedIsOneLine(parts: seq<string>, separator: string)
    requires '\n' !in separator && forall part <- parts :: '\n' !in part
    ensures '\n' !in Text.Join(parts, separator)
  { if |parts| > 1 { JoinedIsOneLine(parts[1..], separator); } }

  lemma EncodedIsOneLine(bytes: seq<uint8>)
    ensures '\n' !in Url.EncodeBytes(bytes)
  { if bytes != [] { EncodedIsOneLine(bytes[1..]); } }

  // The parts of a path can be read from it, also empty ones.
  lemma PathIsRead(path: seq<string>)
    requires path != []
    ensures Text.Split(Url.FormatPath(path), '/') == [""] + Url.EncodeAll(path)
    ensures Url.DecodeAll(Url.EncodeAll(path)) == Success(path)
  {
    var parts := Url.EncodeAll(path);
    forall part <- parts ensures '/' !in part { var i :| 0 <= i < |path| && part == Url.PercentEncode(path[i]); Url.EncodedBytesArePlain(Utf8.Encode(path[i])); }
    assert "/" == ['/'];
    PathText(path);
    Text.SplitJoin([""] + parts, '/');
    Url.DecodeEncodeAll(path);
  }
}
