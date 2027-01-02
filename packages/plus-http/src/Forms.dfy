// Plus.Http.Forms: bodies of web forms, with files (multipart/form-data, RFC 7578) and without
// (application/x-www-form-urlencoded). Pure; the part that cuts a body into pieces is verified.
//
//   match FieldsOf(request)
//   case Success(parts) => ... FileOf(parts, "photo") ... TextOf(parts, "title") ...
//
// A file is as large as Server.Config.maxBodyBytes allows, and in memory. For larger ones, see Plus.Http.Transfer.FormReader.
module Plus.Http.Forms {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Text
  import Url
  import Utf8

  // A field of a form. `fileName` is there when it is a file: what the user calls it, not a path to be trusted.
  datatype Part = Part(name: string, fileName: Option<string>, contentType: string, body: seq<uint8>)
  {
    predicate IsFile() { fileName.Some? }
    function BodyText(): Result<string, Utf8.Error> { Utf8.Decode(body) }
  }

  datatype Error =
    // The Content-Type is not one of a form.
    | NotAForm
    // The body does not end where a form does, or has something between its parts.
    | Malformed
    // A part has headers that cannot be understood, or no name.
    | WrongHeader
    // More than MostFields; those with nothing in them count too.
    | TooManyFields

  // ---------------------------------------------------------------- finding bytes

  predicate At(s: seq<uint8>, i: nat, pattern: seq<uint8>) {
    i + |pattern| <= |s| && s[i..i + |pattern|] == pattern
  } by method {
    if i + |pattern| > |s| { return false; }
    for k := 0 to |pattern|
      invariant s[i..i + k] == pattern[..k]
    {
      if s[i + k] != pattern[k] {
        assert s[i..i + |pattern|][k] != pattern[k];
        return false;
      }
      assert s[i..i + k + 1] == s[i..i + k] + [s[i + k]];
    }
    assert pattern[..|pattern|] == pattern;
    return true;
  }

  // The first place at or after `start` where `pattern` is.
  function Find(s: seq<uint8>, pattern: seq<uint8>, start: nat): (r: Option<nat>)
    requires start <= |s| && |pattern| > 0
    ensures r.Some? ==> start <= r.value && At(s, r.value, pattern) && forall k | start <= k < r.value :: !At(s, k, pattern)
    ensures r.None? ==> forall k | start <= k :: !At(s, k, pattern)
    decreases |s| - start
  {
    if At(s, start, pattern) then Some(start)
    else if start == |s| then None
    else Find(s, pattern, start + 1)
  } by method {
    ghost var result := Find(s, pattern, start);
    var first := pattern[0];
    var i := start;
    if 2048 <= |s| - start && 4 <= |pattern| <= 2048 && |s| <= 0xffff_ffff {
      // Boyer, Moore and Horspool: look at the byte where the pattern would end, and go on by as much as that byte
      // allows. For a byte that is not in the pattern, that is all of its length, so most bytes are never looked at.
      var size, n := |pattern| as uint32, |s| as uint32;
      var step := new uint32[256](_ => size);
      for j: uint32 := 0 to size - 1
        invariant forall b | 0 <= b < 256 :: 1 <= step[b] <= size
        invariant forall p | 0 <= p < j as int :: step[pattern[p] as int] as int <= size as int - 1 - p
      {
        step[pattern[j] as int] := size - 1 - j;
      }
      var last := pattern[size - 1];
      var k := start as uint32;
      while k <= n - size
        invariant start <= k as int <= |s|
        invariant Find(s, pattern, k as int) == result
        invariant forall b | 0 <= b < 256 :: 1 <= step[b] <= size
        invariant forall p | 0 <= p < size as int - 1 :: step[pattern[p] as int] as int <= size as int - 1 - p
        decreases |s| - k as int
      {
        var b := s[k + size - 1];
        if b == last && At(s, k as int, pattern) { return Some(k as int); }
        var by_ := step[b as int];
        forall d: nat {:trigger At(s, k as int + d, pattern)} | d < by_ as int
          ensures !At(s, k as int + d, pattern)
        {
          if At(s, k as int + d, pattern) {
            // The byte at the end would be one of the pattern, `d` places before its end.
            var p := size as int - 1 - d;
            assert s[k as int + d..k as int + d + |pattern|][p] == pattern[p];
            assert b == pattern[p];
          }
        }
        FindSkips(s, pattern, k as int, k as int + by_ as int);
        k := k + by_;
      }
      return None;
    }
    if |s| <= 0xffff_ffff {   // the same with numbers of the machine, for bodies of many megabytes
      var k, n := start as uint32, |s| as uint32;
      while k < n
        invariant start <= k as int <= |s| && n as int == |s|
        invariant Find(s, pattern, k as int) == result
        decreases |s| - k as int
      {
        if s[k] == first && At(s, k as int, pattern) { return Some(k as int); }
        assert At(s, k as int, pattern) ==> s[k] == s[k as int..k as int + |pattern|][0] == first;
        k := k + 1;
      }
      i := k as int;
    }
    while i < |s|
      invariant start <= i <= |s|
      invariant Find(s, pattern, i) == result
      decreases |s| - i
    {
      if s[i] == first && At(s, i, pattern) { return Some(i); }
      assert At(s, i, pattern) ==> s[i] == s[i..i + |pattern|][0] == first;
      i := i + 1;
    }
    return None;
  }

  // Where to look again when more bytes come: before that, there is no pattern, whatever follows.
  lemma FindInMore(s: seq<uint8>, more: seq<uint8>, pattern: seq<uint8>, start: nat)
    requires start <= |s| && |pattern| > 0 && Find(s, pattern, start).None?
    ensures var found := Find(s + more, pattern, start); found.Some? ==> found.value + |pattern| > |s|
    ensures Find(s, pattern, start).None? && start + |pattern| <= |s| + 1
            ==> Find(s + more, pattern, start) == Find(s + more, pattern, |s| + 1 - |pattern|)
  {
    var all := s + more;
    forall k | start <= k && k + |pattern| <= |s| ensures !At(all, k, pattern) {
      assert all[k..k + |pattern|] == s[k..k + |pattern|];
      assert !At(s, k, pattern);
    }
    if start + |pattern| <= |s| + 1 { FindSkips(all, pattern, start, |s| + 1 - |pattern|); }
  }

  lemma FindSkips(s: seq<uint8>, pattern: seq<uint8>, from: nat, until: nat)
    requires |pattern| > 0 && from <= until && until <= |s|
    requires forall k | from <= k < until :: !At(s, k, pattern)
    ensures Find(s, pattern, from) == Find(s, pattern, until)
    decreases until - from
  {
    if from < until {
      assert !At(s, from, pattern);
      FindSkips(s, pattern, from + 1, until);
    }
  }

  // ---------------------------------------------------------------- pieces

  const LineEnd: seq<uint8> := [13, 10]
  const TwoDashes: seq<uint8> := [45, 45]
  const BlankLine: seq<uint8> := [13, 10, 13, 10]

  // The headers of a part, without the empty line after them, and what follows it.
  datatype Piece = Piece(head: seq<uint8>, body: seq<uint8>)

  // What stands between two parts: the end of a line, two dashes and the boundary.
  function Mark(boundary: string): (mark: seq<uint8>)
    ensures |mark| >= 4 && mark[..2] == LineEnd
  {
    LineEnd + TwoDashes + Utf8.Encode(boundary)
  }

  lemma AddedInFront(done: seq<Piece>, piece: Piece, rest: seq<Piece>)
    ensures done + ([piece] + rest) == done + [piece] + rest
  {}

  // Behind a mark there may be spaces and tabs (RFC 2046, 5.1.1).
  function AfterBlanks(s: seq<uint8>, start: nat): (end: nat)
    requires start <= |s|
    ensures start <= end <= |s|
    ensures start < |s| && s[start] != 32 && s[start] != 9 ==> end == start
    decreases |s| - start
  {
    if start < |s| && (s[start] == 32 || s[start] == 9) then AfterBlanks(s, start + 1) else start
  }

  // The part from `start`, which is just after a mark, and the place after the next mark. `s` is the body with the end of a line in front.
  function PieceAt(s: seq<uint8>, mark: seq<uint8>, start: nat): (r: Option<(Piece, nat)>)
    requires |mark| > 0 && start <= |s|
    ensures r.Some? ==> start < r.value.1 <= |s|
  {
    var start := AfterBlanks(s, start);
    if !At(s, start, LineEnd) then None
    else
      // From the end of the mark's own line, for parts without any header.
      var end :- Find(s, BlankLine, start);
      var next :- Find(s, mark, end + 4);
      Some((Piece(if end < start + 2 then [] else s[start + 2..end], s[end + 4..next]), next + |mark|))
  }

  // All parts from there on.
  function PiecesFrom(s: seq<uint8>, mark: seq<uint8>, start: nat): Result<seq<Piece>, Error>
    requires |mark| > 0 && start <= |s|
    decreases |s| - start
  {
    if At(s, start, TwoDashes) then Success([])
    else
      match PieceAt(s, mark, start)
      case None => Failure(Malformed)
      case Some((piece, next)) =>
        var rest :- PiecesFrom(s, mark, next);
        Success([piece] + rest)
  } by method {
    hide PieceAt, At;
    ghost var result := PiecesFrom(s, mark, start);
    var done: seq<Piece> := [];
    var at := start;
    assert result.Success? ==> [] + result.value == result.value;
    while true
      invariant start <= at <= |s|
      invariant PiecesFrom(s, mark, at).Success? ==> result == Success(done + PiecesFrom(s, mark, at).value)
      invariant PiecesFrom(s, mark, at).Failure? ==> result == PiecesFrom(s, mark, at)
      decreases |s| - at
    {
      if At(s, at, TwoDashes) {
        assert done + [] == done;
        return Success(done);
      }
      var part := PieceAt(s, mark, at);
      if part.None? { return Failure(Malformed); }
      ghost var tail := PiecesFrom(s, mark, part.value.1);
      if tail.Success? { AddedInFront(done, part.value.0, tail.value); }
      done := done + [part.value.0];
      at := part.value.1;
    }
  }

  // The parts of a body. What comes before the first mark and after the last one is for nobody.
  function Pieces(body: seq<uint8>, boundary: string): Result<seq<Piece>, Error> {
    var s, mark := LineEnd + body, Mark(boundary);
    match Find(s, mark, 0)
    case None => Failure(Malformed)
    case Some(first) => PiecesFrom(s, mark, first + |mark|)
  } by method {
    var mark := Mark(boundary);
    if At(body, 0, mark[2..]) {   // as every browser and program sends it: no need for a copy of the body
      ghost var s := LineEnd + body;
      assert s[..|mark|] == LineEnd + body[..|mark| - 2] == mark;
      assert At(s, 0, mark) && Find(s, mark, 0) == Some(0);
      PiecesInFront(LineEnd, body, mark, |mark| - 2);
      return PiecesFrom(body, mark, |mark| - 2);
    }
    var s := LineEnd + body;
    var found := Find(s, mark, 0);
    return if found.None? then Failure(Malformed) else PiecesFrom(s, mark, found.value + |mark|);
  }

  // With something else before it, everything is where it was, only later.
  lemma AtInFront(front: seq<uint8>, s: seq<uint8>, i: nat, pattern: seq<uint8>)
    ensures At(front + s, |front| + i, pattern) == At(s, i, pattern)
  {
    if i + |pattern| <= |s| {
      assert (front + s)[|front| + i..|front| + i + |pattern|] == s[i..i + |pattern|];
    }
  }

  lemma FindInFront(front: seq<uint8>, s: seq<uint8>, pattern: seq<uint8>, start: nat)
    requires start <= |s| && |pattern| > 0
    ensures Find(front + s, pattern, |front| + start)
         == (match Find(s, pattern, start) case None => None case Some(i) => Some(|front| + i))
    decreases |s| - start
  {
    AtInFront(front, s, start, pattern);
    if !At(s, start, pattern) && start < |s| { FindInFront(front, s, pattern, start + 1); }
  }

  lemma BlanksInFront(front: seq<uint8>, s: seq<uint8>, start: nat)
    requires start <= |s|
    ensures AfterBlanks(front + s, |front| + start) == |front| + AfterBlanks(s, start)
    decreases |s| - start
  {
    if start < |s| {
      assert (front + s)[|front| + start] == s[start];
      if s[start] == 32 || s[start] == 9 { BlanksInFront(front, s, start + 1); }
    }
  }

  lemma PieceInFront(front: seq<uint8>, s: seq<uint8>, mark: seq<uint8>, start: nat)
    requires |mark| > 0 && start <= |s|
    ensures PieceAt(front + s, mark, |front| + start)
         == (match PieceAt(s, mark, start) case None => None case Some((piece, next)) => Some((piece, |front| + next)))
  {
    hide Find, AfterBlanks;
    var n, i := |front|, AfterBlanks(s, start);
    BlanksInFront(front, s, start);
    AtInFront(front, s, i, LineEnd);
    if At(s, i, LineEnd) {
      var blank := Find(s, BlankLine, i);
      FindInFront(front, s, BlankLine, i);
      if blank.Some? {
        var end := blank.value;
        var next := Find(s, mark, end + 4);
        FindInFront(front, s, mark, end + 4);
        if next.Some? {
          SliceInFront(front, s, end + 4, next.value);
          if end >= i + 2 { SliceInFront(front, s, i + 2, end); }
        }
      }
    }
  }

  lemma SliceInFront(front: seq<uint8>, s: seq<uint8>, i: nat, j: nat)
    requires i <= j <= |s|
    ensures (front + s)[|front| + i..|front| + j] == s[i..j]
  {}

  lemma PiecesInFront(front: seq<uint8>, s: seq<uint8>, mark: seq<uint8>, start: nat)
    requires |mark| > 0 && start <= |s|
    ensures PiecesFrom(front + s, mark, |front| + start) == PiecesFrom(s, mark, start)
    decreases |s| - start
  {
    hide At, PieceAt;
    AtInFront(front, s, start, TwoDashes);
    PieceInFront(front, s, mark, start);
    var part := PieceAt(s, mark, start);
    if !At(s, start, TwoDashes) && part.Some? { PiecesInFront(front, s, mark, part.value.1); }
  }

  // The opposite: a body with these parts.
  function Joined(pieces: seq<Piece>, boundary: string): seq<uint8> {
    TwoDashes + Utf8.Encode(boundary) + Rest(pieces, Mark(boundary))
  }

  // What follows a mark.
  function Rest(pieces: seq<Piece>, mark: seq<uint8>): seq<uint8> {
    if |pieces| == 0 then TwoDashes + LineEnd
    else LineEnd + pieces[0].head + BlankLine + pieces[0].body + mark + Rest(pieces[1..], mark)
  } by method {
    var i, all := |pieces|, TwoDashes + LineEnd;
    assert pieces[i..] == [];
    while i > 0
      invariant 0 <= i <= |pieces|
      invariant all == Rest(pieces[i..], mark)
    {
      i := i - 1;
      assert pieces[i..][1..] == pieces[i + 1..];
      all := LineEnd + pieces[i].head + BlankLine + pieces[i].body + mark + all;
    }
    assert pieces[0..] == pieces;
    return all;
  }

  // ---------------------------------------------------------------- headers

  // The value of a parameter of a header: Parameter("form-data; name=\"a b\"; x=1", "name") == Some("a b").
  function Parameter(header: string, name: string): Option<string> {
    match Text.IndexOf(header, ';')
    case None => None
    case Some(i) => ParameterFrom(header, i, name)
  }

  // From the ';' at `i`.
  function ParameterFrom(header: string, i: nat, name: string): Option<string>
    requires i < |header| && header[i] == ';'
    decreases |header| - i
  {
    var start := Text.SkipWhile(header, i + 1, Text.IsWhitespace);
    var equals := Text.SkipWhile(header, start, (c: char) => c != '=' && c != ';');
    if equals == |header| then None
    else if header[equals] == ';' then ParameterFrom(header, equals, name)
    else
      var here := Text.Trim(header[start..equals]);
      var (value, end) := ParameterValue(header, equals + 1);
      if Text.EqualsIgnoreAsciiCase(here, name) then Some(value)
      else
        var next := Text.SkipWhile(header, end, (c: char) => c != ';');
        if next == |header| then None else ParameterFrom(header, next, name)
  }

  // The value at `i`, and where it ends.
  function ParameterValue(header: string, i: nat): (r: (string, nat))
    requires i <= |header|
    ensures i <= r.1 <= |header|
  {
    var start := Text.SkipWhile(header, i, Text.IsWhitespace);
    if start < |header| && header[start] == '"' then QuotedValue(header, start + 1)
    else
      var end := Text.SkipWhile(header, start, (c: char) => c != ';');
      (Text.Trim(header[start..end]), end)
  }

  // Up to the closing quote. Browsers write a \ as it is, also at the end of a name (C:\new\); other programs write \" for ".
  // So \" is a quote, unless it can only be the end: nothing follows it, or "; ".
  function QuotedValue(header: string, i: nat): (r: (string, nat))
    requires i <= |header|
    ensures i <= r.1 <= |header|
    decreases |header| - i
  {
    if i == |header| then ("", i)
    else if header[i] == '"' then ("", i + 1)
    else if header[i] == '\\' && i + 2 < |header| && header[i + 1] == '"' && !("; " <= header[i + 2..]) then
      var (rest, end) := QuotedValue(header, i + 2);
      (['"'] + rest, end)
    else
      var (rest, end) := QuotedValue(header, i + 1);
      ([header[i]] + rest, end)
  }

  // "a b" with quotes, for a header. A name with a line break or another control character has '?' there.
  function InQuotes(text: string): string { "\"" + Escaped(Text.Printable(text)) + "\"" }

  // The same as browsers write it in a form: %22 for a quote, and everything else as it is.
  function InFormQuotes(text: string): string {
    "\"" + Text.Replace(Text.Printable(Text.Replace(Text.Replace(text, "\r", "%0D"), "\n", "%0A")), "\"", "%22") + "\""
  }

  // ... and back. Nobody writes %25, so a name that has a %22 of its own cannot be told apart.
  function FromForm(text: string): string {
    if !Text.Contains(text, "%") then text
    else Text.Replace(Text.Replace(Text.Replace(text, "%0D", "\r"), "%0A", "\n"), "%22", "\"")
  }

  function Escaped(text: string): string { Text.Replace(Text.Replace(text, "\\", "\\\\"), "\"", "\\\"") }

  // "Name: value". An empty line has no header.
  function HeaderOf(line: string): Option<Headers> {
    if line == "" then Some([])
    else
      var i :- Text.IndexOf(line, ':');
      Some([(Text.Trim(line[..i]), Text.Trim(line[i + 1..]))])
  }

  // The headers of the lines from number i on, after those that are done.
  function {:tailrecursion} HeadersOf(lines: seq<string>, i: nat := 0, done: Headers := []): Option<Headers>
    requires i <= |lines|
    decreases |lines| - i
  {
    if i == |lines| then Some(done)
    else
      match HeaderOf(lines[i])
      case None => None
      case Some(header) => HeadersOf(lines, i + 1, done + header)
  }

  // More than this is no honest form.
  const MostHeadBytes := 8192

  // What the headers of a part say: its name, the name of the file and the type.
  function ReadHead(head: seq<uint8>): Result<Part, Error> {
    if |head| > MostHeadBytes then Failure(WrongHeader)
    else
      match Utf8.Decode(head)
      case Failure(_) => Failure(WrongHeader)
      case Success(text) =>
        match HeadersOf(Text.Lines(text))
        case None => Failure(WrongHeader)
        case Some(headers) =>
          var disposition := HeaderValue(headers, "Content-Disposition").GetOr("");
          match Parameter(disposition, "name")
          case None => Failure(WrongHeader)
          case Some(name) =>
            Success(Part(FromForm(name), match Parameter(disposition, "filename") case Some(file) => Some(FromForm(file)) case None => None,
                         HeaderValue(headers, "Content-Type").GetOr("text/plain"), []))
  }

  // The parts of the pieces from number i on, after those that are done.
  function {:tailrecursion} ReadPieces(pieces: seq<Piece>, i: nat := 0, done: seq<Part> := []): Result<seq<Part>, Error>
    requires i <= |pieces|
    decreases |pieces| - i
  {
    if i == |pieces| then Success(done)
    else
      match ReadHead(pieces[i].head)
      case Failure(error) => Failure(error)
      case Success(part) => ReadPieces(pieces, i + 1, done + [part.(body := pieces[i].body)])
  }

  // ---------------------------------------------------------------- whole forms

  // "multipart/form-data; boundary=x" has the media type "multipart/form-data".
  function MediaType(contentType: string): string {
    Text.ToLowerAscii(Text.Trim(Text.Split(contentType, ';')[0]))
  }

  // The boundary of a multipart body: 1 to 70 characters.
  function Boundary(contentType: string): Option<string> {
    if MediaType(contentType) != "multipart/form-data" then None
    else
      match Parameter(contentType, "boundary")
      case Some(boundary) => if 1 <= |boundary| <= 70 then Some(boundary) else None
      case None => None
  }

  // Nobody fills in more, and looking for a field among very many takes time.
  const MostFields := 1000

  // The fields of a form in the order they were sent. A name can repeat.
  function Read(contentType: string, body: seq<uint8>): Result<seq<Part>, Error> {
    if MediaType(contentType) == "application/x-www-form-urlencoded" then
      match Utf8.Decode(body)
      case Failure(_) => Failure(Malformed)
      case Success(text) =>
        if Text.Count(text, '&') > MostFields then Failure(TooManyFields) else
        match Url.ParseQuery(text)
        case Failure(_) => Failure(Malformed)
        case Success(fields) =>
          if |fields| > MostFields then Failure(TooManyFields)
          else Success(seq(|fields|, i requires 0 <= i < |fields| => TextPart(fields[i].0, fields[i].1)))
    else
      match Boundary(contentType)
      case None => Failure(NotAForm)
      case Some(boundary) =>
        match Pieces(body, boundary)
        case Failure(error) => Failure(error)
        case Success(pieces) => if |pieces| > MostFields then Failure(TooManyFields) else ReadPieces(pieces)
  }

  function FieldsOf(request: Request): Result<seq<Part>, Error> {
    Read(request.Header("Content-Type").GetOr(""), request.body)
  }

  function PartsNamed(parts: seq<Part>, name: string): seq<Part> {
    if |parts| == 0 then [] else (if parts[0].name == name then [parts[0]] else []) + PartsNamed(parts[1..], name)
  }

  // The text of the first field with this name that is no file.
  function TextOf(parts: seq<Part>, name: string): Option<string> {
    if |parts| == 0 then None
    else if parts[0].name == name && !parts[0].IsFile() then parts[0].BodyText().ToOption()
    else TextOf(parts[1..], name)
  }

  // The first file with this name. Browsers send an empty one without a file name when none was chosen: that is None.
  function FileOf(parts: seq<Part>, name: string): (r: Option<Part>)
    ensures r.Some? ==> r.value in parts && r.value.IsFile() && r.value.name == name
  {
    if |parts| == 0 then None
    else if parts[0].name == name && parts[0].IsFile() && !(parts[0].fileName == Some("") && parts[0].body == [])
    then Some(parts[0])
    else FileOf(parts[1..], name)
  }

  // All the files with this name.
  function FilesOf(parts: seq<Part>, name: string): seq<Part> {
    if |parts| == 0 then []
    else
      (if parts[0].name == name && parts[0].IsFile() && !(parts[0].fileName == Some("") && parts[0].body == [])
       then [parts[0]] else []) + FilesOf(parts[1..], name)
  }

  // ---------------------------------------------------------------- for clients

  function TextPart(name: string, text: string): Part { Part(name, None, "text/plain", Utf8.Encode(text)) }

  function FilePart(name: string, fileName: string, contentType: string, body: seq<uint8>): Part {
    Part(name, Some(fileName), contentType, body)
  }

  function ToPiece(part: Part): Piece {
    Piece(Utf8.Encode("Content-Disposition: form-data; name=" + InFormQuotes(part.name)
                      + (if part.fileName.Some?
                         then "; filename=" + InFormQuotes(part.fileName.value) + "\r\nContent-Type: " + Text.Printable(part.contentType)
                         else "")), part.body)
  }

  function ContentTypeOf(boundary: string): string { "multipart/form-data; boundary=" + boundary }

  // The body for a request with ContentTypeOf(boundary). The boundary is a text that is in none of the parts, such as
  // a Plus.Random.Uuid: a new one each time, that nobody else knows.
  function Write(parts: seq<Part>, boundary: string): seq<uint8> {
    Joined(seq(|parts|, i requires 0 <= i < |parts| => ToPiece(parts[i])), boundary)
  }

  // ---------------------------------------------------------------- lemmas

  // The mark is where it was written, and nowhere before.
  ghost predicate Separates(mark: seq<uint8>, body: seq<uint8>)
    requires |mark| > 0
  {
    Find(body + mark, mark, 0) == Some(|body|)
  }

  ghost predicate Separable(piece: Piece, mark: seq<uint8>)
    requires |mark| > 0
  {
    && Find(LineEnd + piece.head + BlankLine, BlankLine, 0) == Some(2 + |piece.head|)
    && Separates(mark, piece.body)
  }

  lemma AtShift(a: seq<uint8>, s: seq<uint8>, b: seq<uint8>, i: nat, pattern: seq<uint8>)
    requires i + |pattern| <= |s|
    ensures At(a + s + b, |a| + i, pattern) == At(s, i, pattern)
  {
    assert (a + s + b)[|a| + i..|a| + i + |pattern|] == s[i..i + |pattern|];
  }

  // Finding does not depend on what is around the place where it is found.
  lemma FindShift(a: seq<uint8>, s: seq<uint8>, b: seq<uint8>, pattern: seq<uint8>, found: nat)
    requires |pattern| > 0 && Find(s, pattern, 0) == Some(found)
    ensures Find(a + s + b, pattern, |a|) == Some(|a| + found)
  {
    var all := a + s + b;
    AtShift(a, s, b, found, pattern);
    forall k | |a| <= k < |a| + found ensures !At(all, k, pattern) {
      AtShift(a, s, b, k - |a|, pattern);
    }
    var r := Find(all, pattern, |a|);
    assert r.Some?;
    assert r.value <= |a| + found;
  }

  // Cutting a joined body gives back its pieces, whatever bytes they have, as long as the mark is in none of them.
  lemma PiecesOfJoined(pieces: seq<Piece>, boundary: string)
    requires forall piece <- pieces :: Separable(piece, Mark(boundary))
    ensures Pieces(Joined(pieces, boundary), boundary) == Success(pieces)
  {
    var mark := Mark(boundary);
    var s, rest := LineEnd + Joined(pieces, boundary), Rest(pieces, mark);
    assert s == mark + rest;
    assert At(s, 0, mark);
    PiecesOfRest(mark, pieces, mark);
  }

  lemma PiecesOfRest(before: seq<uint8>, pieces: seq<Piece>, mark: seq<uint8>)
    requires |mark| >= 4
    requires forall piece <- pieces :: Separable(piece, mark)
    ensures PiecesFrom(before + Rest(pieces, mark), mark, |before|) == Success(pieces)
    decreases |pieces|
  {
    hide PiecesFrom, Find, Separable;
    if |pieces| == 0 {
      NoMorePieces(before, mark);
    } else {
      var piece, rest := pieces[0], Rest(pieces[1..], mark);
      assert piece in pieces && Separable(piece, mark);
      var upTo := before + (LineEnd + piece.head + BlankLine) + (piece.body + mark);
      assert before + Rest(pieces, mark) == upTo + rest by { RestSplit(before, pieces, mark); }
      PieceIsNext(before, piece, mark, rest);
      PiecesOfRest(upTo, pieces[1..], mark);
      assert pieces == [piece] + pieces[1..];
    }
  }

  lemma NoMorePieces(before: seq<uint8>, mark: seq<uint8>)
    requires |mark| >= 4
    ensures PiecesFrom(before + Rest([], mark), mark, |before|) == Success([])
  {
    var s, start := before + Rest([], mark), |before|;
    assert s[start..start + 2] == TwoDashes;
  }

  lemma RestSplit(before: seq<uint8>, pieces: seq<Piece>, mark: seq<uint8>)
    requires |pieces| > 0
    ensures before + Rest(pieces, mark)
            == before + (LineEnd + pieces[0].head + BlankLine) + (pieces[0].body + mark) + Rest(pieces[1..], mark)
  {}

  lemma PieceIsNext(before: seq<uint8>, piece: Piece, mark: seq<uint8>, rest: seq<uint8>)
    requires |mark| >= 4 && Separable(piece, mark)
    ensures var upTo := before + (LineEnd + piece.head + BlankLine) + (piece.body + mark);
            PiecesFrom(upTo + rest, mark, |before|)
            == match PiecesFrom(upTo + rest, mark, |upTo|)
               case Success(more) => Success([piece] + more)
               case Failure(error) => Failure(error)
  {
    hide PiecesFrom, Find;
    var top, bottom := LineEnd + piece.head + BlankLine, piece.body + mark;
    var start, upTo := |before|, before + top;
    var s := upTo + bottom + rest;
    var end := start + 2 + |piece.head|;
    var next := end + 4 + |piece.body|;
    assert Find(s, BlankLine, start) == Some(end) by {
      assert s == before + top + (bottom + rest);
      FindShift(before, top, bottom + rest, BlankLine, 2 + |piece.head|);
    }
    assert Find(s, mark, end + 4) == Some(next) by {
      FindShift(upTo, bottom, rest, mark, |piece.body|);
    }
    PlacesOf(before, piece, mark, rest);
    PiecesStep(s, mark, start, end, next);
  }

  lemma PlacesOf(before: seq<uint8>, piece: Piece, mark: seq<uint8>, rest: seq<uint8>)
    ensures var s := before + (LineEnd + piece.head + BlankLine) + (piece.body + mark) + rest;
            var end := |before| + 2 + |piece.head|;
            && s[|before|..|before| + 2] == LineEnd && s[|before| + 2..end] == piece.head
            && s[end + 4..end + 4 + |piece.body|] == piece.body
  {
    var s := before + (LineEnd + piece.head + BlankLine) + (piece.body + mark) + rest;
    assert s == before + LineEnd + piece.head + BlankLine + piece.body + mark + rest;
  }

  lemma PiecesStep(s: seq<uint8>, mark: seq<uint8>, start: nat, end: nat, next: nat)
    requires |mark| > 0 && start + 2 <= end && end + 4 <= next && next + |mark| <= |s|
    requires s[start..start + 2] == LineEnd
    requires Find(s, BlankLine, start) == Some(end) && Find(s, mark, end + 4) == Some(next)
    ensures PiecesFrom(s, mark, start)
            == match PiecesFrom(s, mark, next + |mark|)
               case Success(more) => Success([Piece(s[start + 2..end], s[end + 4..next])] + more)
               case Failure(error) => Failure(error)
  {
    assert At(s, start, LineEnd);
    assert !At(s, start, TwoDashes) by { assert s[start..start + 2][0] == 13 && TwoDashes[0] == 45; }
    assert PieceAt(s, mark, start) == Some((Piece(s[start + 2..end], s[end + 4..next]), next + |mark|));
  }
}
