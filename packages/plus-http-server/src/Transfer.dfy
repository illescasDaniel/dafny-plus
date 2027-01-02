// Plus.Http.Transfer: files that are larger than memory, through Server.Streaming.
//
// An upload, from a form with files:
//
//   var form :- FormReader.Open(request, stream);
//   part := form.NextPart();                    // Success(Some(Forms.Part)), without its body
//   saved := form.SaveTo("uploads/" + id, most);  // or form.Read(), piece by piece
//
// A download: r := ServeFile(stream, request, "report.pdf", EmptyResponse(200).WithHeader("Content-Type", "application/pdf"));
module Plus.Http.Transfer {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Files
  import Format
  import Random
  import Forms
  import Path
  import Ranges
  import Server
  import Text
  import Url

  datatype Error =
    // The body is not a form, or not well made.
    | NotRead(formError: Forms.Error)
    // The rest of the body did not come.
    | NotReceived(serverError: Server.Error)
    // The file has more bytes than SaveTo allows.
    | TooLarge(limit: nat)
    | NotSaved(fileError: Files.Error)

  // What to answer. The reasons that are for the server's log are not told.
  function Refusal(error: Error): Response {
    match error
    case NotRead(NotAForm) => TextResponse(415, "Send this as multipart/form-data\n")
    case NotRead(TooManyFields) => TextResponse(413, "Too many fields or files in one form\n")
    case NotRead(_) => BadRequestResponse("the form cannot be read")
    case NotReceived(why) => Server.Refusal(why)
    case TooLarge(limit) => TextResponse(413, "At most " + Format.Nat(limit) + " bytes\n")
    case NotSaved(_) => TextResponse(500, "Internal Server Error\n")
  }

  // ---------------------------------------------------------------- uploads

  // The form in the body of a request, read once from its beginning to its end. In memory there is never more than a
  // piece of it.
  class FormReader {
    const stream: Server.Stream
    const mark: seq<uint8>            // what stands before every part
    const mostParts: nat              // NextPart refuses a form with more, as NotRead(TooManyFields)
    var buffer: seq<uint8>            // what was received and not given out yet
    var inPart: bool                  // the buffer begins in the body of a part
    var ended: bool
    var parts: nat

    ghost predicate Valid()
      reads this
    { |mark| >= 4 }

    constructor (stream: Server.Stream, boundary: string, mostParts: nat := Forms.MostFields)
      ensures Valid() && fresh(this) && this.mostParts == mostParts
    {
      this.stream := stream;
      this.mostParts := mostParts;
      mark := Forms.Mark(boundary);
      buffer := Forms.LineEnd;        // so that the first mark is like the others
      inPart := true;                 // whatever comes before it is skipped, like a part
      ended := false;
      parts := 0;
    }

    // A form with more than `mostParts` parts is refused by the NextPart that meets the first one too many; what was
    // saved before stays. Raise it for uploads of very many files: the time and the memory for a part do not grow
    // with their number.
    static method Open(request: Request, stream: Server.Stream, mostParts: nat := Forms.MostFields)
      returns (r: Result<FormReader, Error>)
      ensures r.Success? ==> r.value.Valid() && fresh(r.value) && r.value.mostParts == mostParts
    {
      match Forms.Boundary(request.Header("Content-Type").GetOr("")) {
        case None => return Failure(NotRead(Forms.NotAForm));
        case Some(boundary) =>
          var reader := new FormReader(stream, boundary, mostParts);
          return Success(reader);
      }
    }

    // Receives some more. The body has to go on here, so an end is an error.
    method More() returns (r: Result<(), Error>)
      requires Valid()
      modifies this
      ensures Valid() && inPart == old(inPart) && ended == old(ended) && parts == old(parts)
      ensures old(buffer) <= buffer && (r.Success? ==> |buffer| > |old(buffer)|)
    {
      var piece := stream.Read();
      if piece.Failure? { return Failure(NotReceived(piece.error)); }
      if piece.value == [] { return Failure(NotRead(Forms.Malformed)); }
      buffer := buffer + piece.value;
      return Success(());
    }

    // The next bytes of the body of the part; empty at its end.
    method Read() returns (r: Result<seq<uint8>, Error>)
      requires Valid()
      modifies this
      ensures Valid() && ended == old(ended) && parts == old(parts)
      ensures r.Success? && r.value == [] ==> !inPart
      ensures r.Success? && r.value != [] ==> old(inPart)
      decreases *
    {
      if !inPart { return Success([]); }
      while true
        invariant Valid() && inPart && ended == old(ended) && parts == old(parts)
        decreases *
      {
        var (piece, rest, atEnd) := Cut(buffer, mark);
        buffer := rest;
        if atEnd { inPart := false; }
        if atEnd || piece != [] {
          // The end of the part is told by the next call when there is something before it.
          return Success(piece);
        }
        var _ :- More();
      }
    }

    // The next field: its name, and the name and the type of its file, with an empty body. None after the last one. What
    // is left of the field before is skipped.
    method NextPart() returns (r: Result<Option<Forms.Part>, Error>)
      requires Valid()
      modifies this
      ensures Valid()
      ensures r.Success? && r.value.Some? ==> inPart
      decreases *
    {
      if ended { return Success(None); }
      while inPart
        invariant Valid()
        decreases *
      {
        var _ :- Read();
      }
      while |buffer| < 2
        invariant Valid()
        decreases *
      {
        var _ :- More();
      }
      if Forms.At(buffer, 0, Forms.TwoDashes) {
        ended := true;
        return Success(None);
      }
      while Forms.AfterBlanks(buffer, 0) + 2 > |buffer|
        invariant Valid()
        decreases *
      {
        if |buffer| > Forms.MostHeadBytes { return Failure(NotRead(Forms.Malformed)); }
        var _ :- More();
      }
      buffer := buffer[Forms.AfterBlanks(buffer, 0)..];
      if !Forms.At(buffer, 0, Forms.LineEnd) { return Failure(NotRead(Forms.Malformed)); }
      var end := Forms.Find(buffer, Forms.BlankLine, 0);
      while end.None?
        invariant Valid()
        invariant end.Some? ==> end.value + 4 <= |buffer|
        decreases *
      {
        if |buffer| > Forms.MostHeadBytes + 4 { return Failure(NotRead(Forms.WrongHeader)); }
        var _ :- More();
        end := Forms.Find(buffer, Forms.BlankLine, 0);
      }
      var head := if end.value < 2 then [] else buffer[2..end.value];
      var part := Forms.ReadHead(head);
      if part.Failure? { return Failure(NotRead(part.error)); }
      if parts >= mostParts { return Failure(NotRead(Forms.TooManyFields)); }
      parts := parts + 1;
      buffer := buffer[end.value + 4..];
      inPart := true;
      return Success(Some(part.value));
    }

    // The rest of the part as a whole, for the small fields of a form.
    method ReadAll(limit: nat) returns (r: Result<seq<uint8>, Error>)
      requires Valid()
      modifies this
      ensures Valid()
      ensures r.Success? ==> |r.value| <= limit
      decreases *
    {
      var all: seq<uint8> := [];
      while true
        invariant Valid() && |all| <= limit
        decreases *
      {
        var piece :- Read();
        if piece == [] { return Success(all); }
        if |all| + |piece| > limit { return Failure(TooLarge(limit)); }
        all := all + piece;
      }
    }

    // Writes the rest of the part to a file, and says how many bytes that were. The path is yours to choose: never the
    // file name of the part. The file is there when all of it is: until then it is in the same folder, as ".part" and a random name.
    // When something goes wrong, that one is deleted, and what was at `path` before stays.
    method SaveTo(path: string, limit: nat) returns (r: Result<nat, Error>)
      requires Valid()
      modifies this
      ensures Valid()
      ensures r.Success? ==> r.value <= limit
      decreases *
    {
      var token := Random.Uuid();
      var unfinished := Path.Join(Path.Parent(path).GetOr(""), ".part" + token);   // as long as `path` may be, this fits
      var file := Files.OpenWrite(unfinished);
      if file.Failure? { return Failure(NotSaved(file.error)); }
      r := Copy(file.value, limit);
      var closed := file.value.Close();
      if r.Success? && closed.Failure? { r := Failure(NotSaved(closed.error)); }
      if r.Success? {
        var moved := Files.Move(unfinished, path);
        if moved.Failure? { r := Failure(NotSaved(moved.error)); }
      }
      if r.Failure? { var _ := Files.Delete(unfinished); }
    }

    method Copy(file: Files.Writer, limit: nat) returns (r: Result<nat, Error>)
      requires Valid()
      modifies this
      ensures Valid()
      ensures r.Success? ==> r.value <= limit
      decreases *
    {
      var size: nat := 0;
      while true
        invariant Valid() && size <= limit
        decreases *
      {
        var piece :- Read();
        if piece == [] { return Success(size); }
        size := size + |piece|;
        if size > limit { return Failure(TooLarge(limit)); }
        var written := file.WriteBytes(piece);
        if written.Failure? { return Failure(NotSaved(written.error)); }
      }
    }
  }

  // What of the buffer belongs to the part, what is left, and whether the part ends between the two (with a mark,
  // which is in neither).
  function Cut(buffer: seq<uint8>, mark: seq<uint8>): (r: (seq<uint8>, seq<uint8>, bool))
    requires |mark| > 0
    ensures r.2 ==> buffer == r.0 + mark + r.1
    ensures !r.2 ==> buffer == r.0 + r.1
  {
    match Forms.Find(buffer, mark, 0)
    case Some(i) => (buffer[..i], buffer[i + |mark|..], true)
    case None =>
      if |buffer| < |mark| then ([], buffer, false)
      else (buffer[..|buffer| + 1 - |mark|], buffer[|buffer| + 1 - |mark|..], false)
  }

  // However the bytes of a body arrive, they are cut at the same place as if all of them were there: at the first mark.
  lemma CutIsRight(buffer: seq<uint8>, more: seq<uint8>, mark: seq<uint8>)
    requires |mark| > 0
    ensures var (piece, rest, atEnd) := Cut(buffer, mark);
            var whole := Forms.Find(buffer + more, mark, 0);
            if atEnd then whole == Some(|piece|)
            else whole == match Forms.Find(rest + more, mark, 0) case Some(i) => Some(|piece| + i) case None => None
  {
    hide Forms.Find;
    match Forms.Find(buffer, mark, 0)
    case Some(end) => EndIsRight(buffer, more, mark, end);
    case None =>
      if |buffer| < |mark| {
        assert Cut(buffer, mark) == ([], buffer, false);
      } else {
        var at := |buffer| + 1 - |mark|;
        assert Cut(buffer, mark) == (buffer[..at], buffer[at..], false);
        MiddleIsRight(buffer, more, mark, at);
      }
  }

  lemma MiddleIsRight(buffer: seq<uint8>, more: seq<uint8>, mark: seq<uint8>, at: nat)
    requires |mark| > 0 && |mark| <= |buffer| && at == |buffer| + 1 - |mark|
    requires Forms.Find(buffer, mark, 0) == None
    ensures Forms.Find(buffer + more, mark, 0)
            == match Forms.Find(buffer[at..] + more, mark, 0) case Some(i) => Some(at + i) case None => None
  {
    hide Forms.Find;
    Forms.FindInMore(buffer, more, mark, 0);
    assert buffer + more == buffer[..at] + (buffer[at..] + more);
    Moved(buffer[..at], buffer[at..] + more, mark, 0);
  }

  // A mark stays where it is when more bytes come.
  lemma EndIsRight(buffer: seq<uint8>, more: seq<uint8>, mark: seq<uint8>, end: nat)
    requires |mark| > 0 && Forms.Find(buffer, mark, 0) == Some(end)
    ensures Forms.Find(buffer + more, mark, 0) == Some(end)
  {
    assert [] + buffer + more == buffer + more;
    Forms.FindShift([], buffer, more, mark, end);
  }

  lemma Moved(before: seq<uint8>, s: seq<uint8>, mark: seq<uint8>, start: nat)
    requires |mark| > 0 && start <= |s|
    ensures Forms.Find(before + s, mark, |before| + start)
            == match Forms.Find(s, mark, start) case Some(i) => Some(|before| + i) case None => None
    decreases |s| - start
  {
    var all := before + s;
    if start + |mark| <= |s| {
      assert all[|before| + start..|before| + start + |mark|] == s[start..start + |mark|];
    }
    if start < |s| { Moved(before, s, mark, start + 1); }
  }

  // ---------------------------------------------------------------- downloads

  // Sends a file with the status and the headers of `head`. Fails with NotSaved when the file cannot be opened or read:
  // when nothing was sent yet, the handler can still answer, for example 404. A file that shrinks or cannot be read to
  // its end breaks the connection, so return a response then too: see StreamHandler.
  method SendFile(stream: Server.Stream, path: string, head: Response) returns (r: Result<(), Error>)
    decreases *
  {
    var file := Files.OpenBytes(path);
    if file.Failure? { return Failure(NotSaved(file.error)); }
    r := SendWhole(stream, file.value, head, path);
    var _ := file.value.Close();
  }

  method SendAll(stream: Server.Stream, file: Files.ByteReader, head: Response) returns (r: Result<(), Error>)
    decreases *
  {
    r := SendWhole(stream, file, head, "");
  }

  method SendWhole(stream: Server.Stream, file: Files.ByteReader, head: Response, path: string) returns (r: Result<(), Error>)
    decreases *
  {
    var size := Files.Length(file);
    r := Send(stream, file, path, head.WithHeader("Content-Length", Format.Nat(size)).(body := []), 0, size);
  }

  // SendFile for a request: sends what it asks for (see Plus.Http.Ranges). A `Range` gets a part with 206 (or 416), so that
  // a download that broke off can go on and a video can start in the middle; `If-None-Match` with the tag of this version gets a
  // 304; HEAD gets the headers. ETag and Last-Modified are made of the size and the time of the file, unless `head` has its own.
  // Failures are those of SendFile.
  method ServeFile(stream: Server.Stream, request: Request, path: string, head: Response) returns (r: Result<(), Error>)
    decreases *
  {
    var file := Files.OpenBytes(path);
    if file.Failure? { return Failure(NotSaved(file.error)); }
    var size := Files.Length(file.value);
    var known, milliseconds := Server.ModifiedOf(file.value);
    var download := Ranges.Prepare(request, head, size, if known then Some(milliseconds) else None);
    r := Send(stream, file.value, path, download.head, download.from, download.length);
    var _ := file.value.Close();
  }

  // `head`, whose Content-Length says `length`, and then those bytes of the file; none for a HEAD request.
  method Send(stream: Server.Stream, file: Files.ByteReader, path: string, head: Response, from: nat, length: nat)
    returns (r: Result<(), Error>)
    decreases *
  {
    var started := stream.Start(head);
    if started.Failure? { return Failure(NotReceived(started.error)); }
    var isHead := stream.IsHead();
    if isHead || length == 0 { return Success(()); }
    var unread, sent := stream.SendFrom(file, from, length);
    if unread != "" {
      return Failure(NotSaved(Files.Other(path, unread)));
    }
    if sent.Failure? { return Failure(NotReceived(sent.error)); }
    return Success(());
  }

  // The header of a download that a browser saves under this name, instead of showing it.
  function Attachment(fileName: string): (string, string) {
    var name := Text.Printable(fileName);
    ("Content-Disposition", "attachment; filename=" +
      if forall c <- name :: c < '\U{80}' then Forms.InQuotes(name)
      // Old clients read the first one, the others the second (RFC 6266).
      else Forms.InQuotes(seq(|name|, i requires 0 <= i < |name| => if name[i] < '\U{80}' then name[i] else '_'))
           + "; filename*=UTF-8''" + Url.PercentEncode(name))
  }
}
