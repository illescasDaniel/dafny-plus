// Plus.Http.Ranges: what a request gets of something that has a size, such as a file (RFC 9110): all of it, a part
// (Range, section 14), or nothing, because it has it already (If-None-Match, 13.1.2). Pure; Plus.Http.Transfer.ServeFile
// sends files by this.
//
//   var download := Ranges.Prepare(request, head, size, modified);
//   // answer with download.head, then send the bytes from download.from on, download.length of them
module Plus.Http.Ranges {
  import opened Std.Wrappers
  import opened Message
  import Date
  import Format
  import Parse
  import Text

  datatype Selection =
    | Whole
    | Part(first: nat, last: nat)    // both are sent
    | Beyond                         // it is shorter: 416
    | Unchanged                      // the client has it already: 304

  const Unit := "bytes="

  // What the header Range asks of something with `size` bytes. What is not understood is ignored, as the standard says,
  // and so is a list of several parts: who asks for one gets the whole.
  function Wanted(header: string, size: nat): (r: Selection)
    ensures r.Part? ==> r.first <= r.last < size
    ensures !r.Unchanged?
  {
    if |header| < |Unit| || Text.ToLowerAscii(header[..|Unit|]) != Unit || ',' in header then Whole
    else
      var ends := Text.Split(header[|Unit|..], '-');
      if |ends| != 2 then Whole
      else
        var from, to := Text.Trim(ends[0]), Text.Trim(ends[1]);
        match (Parse.Nat(from), Parse.Nat(to))
        case (Success(first), Success(last)) =>
          if last < first then Whole else if first >= size then Beyond else Part(first, if last < size then last else size - 1)
        case (Success(first), Failure(_)) =>
          if to != "" then Whole else if first >= size then Beyond else Part(first, size - 1)
        case (Failure(_), Success(count)) =>      // the last so many bytes
          if from != "" then Whole
          else if count == 0 then Beyond
          else if size == 0 then Whole
          else Part(if count < size then size - count else 0, size - 1)
        case _ => Whole
  }

  // The tag without the mark of a weak one.
  function Opaque(tag: string): string {
    if |tag| >= 2 && tag[..2] == "W/" then tag[2..] else tag
  }

  // Does the header If-None-Match name this version? "*" names every one. Weak and strong tags count the same here. A
  // version without a tag ("") is named by "*" alone.
  predicate NamesTag(header: string, tag: string) {
    if |tag| == 0 then Text.Trim(header) == "*" else
    Text.Trim(header) == "*"
    || exists one <- Text.Split(header, ',') :: Opaque(Text.Trim(one)) == Opaque(tag)
  } by method {
    if Text.Trim(header) == "*" { return true; }
    if |tag| == 0 { return false; }
    var all := Text.Split(header, ',');
    for i := 0 to |all|
      invariant forall one <- all[..i] :: Opaque(Text.Trim(one)) != Opaque(tag)
    {
      if Opaque(Text.Trim(all[i])) == Opaque(tag) { return true; }
    }
    assert all[..|all|] == all;
    return false;
  }

  // Is this still the version that the header If-Range names (13.1.5)? A weak tag never is. A date is when it is exactly
  // the Last-Modified.
  predicate IsStill(validator: string, tag: string, lastModified: string) {
    (tag != "" && validator == tag && !(|tag| >= 2 && tag[..2] == "W/")) || (lastModified != "" && validator == lastModified)
  }

  // What of the version with this tag and date the request gets. Only GET has parts; only GET and HEAD can have it already.
  function Choose(request: Request, tag: string, lastModified: string, size: nat): (r: Selection)
    ensures r.Part? ==> r.first <= r.last < size
    ensures r.Unchanged? ==> request.verb in [GET, HEAD] && request.Header("If-None-Match").Some?
    ensures r.Part? || r.Beyond? ==> request.verb == GET && request.Header("Range").Some?
    // With If-Range and another version, the whole.
    ensures r.Part? || r.Beyond? ==>
              request.Header("If-Range").None? || IsStill(request.Header("If-Range").value, tag, lastModified)
  {
    if request.verb in [GET, HEAD] && request.Header("If-None-Match").Some? && NamesTag(request.Header("If-None-Match").value, tag)
    then Unchanged
    else if request.verb != GET || request.Header("Range").None? then Whole
    else if request.Header("If-Range").Some? && !IsStill(request.Header("If-Range").value, tag, lastModified) then Whole
    else Wanted(request.Header("Range").value, size)
  }

  // The answer for something with `size` bytes: the status and headers, and which bytes are the body.
  datatype Download = Download(head: Response, from: nat, length: nat)

  const WeekDays := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
  const Months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  // "Sun, 06 Nov 1994 08:49:37 GMT", the form of dates in HTTP. The milliseconds are left out.
  function HttpDate(unixMilliseconds: int): string {
    var t := Date.OfUnixMilliseconds(unixMilliseconds);
    WeekDays[Date.DayOfWeek(t.date)] + ", " + Date.Digits(t.date.day, 2) + " " + Months[t.date.month - 1] + " "
    + Date.Digits(t.date.year, 4) + " " + Date.Digits(t.hour, 2) + ":" + Date.Digits(t.minute, 2) + ":" + Date.Digits(t.second, 2) + " GMT"
  }

  // A tag for a version that is known by its size and its time.
  function TagOf(size: nat, unixMilliseconds: int): string {
    "\"" + Format.Int(unixMilliseconds) + "-" + Format.Nat(size) + "\""
  }

  // Without what only says something about a body.
  function WithoutBody(head: Response, status: nat): (r: Response)
    ensures r.status == status
  {
    Response(status, RemoveHeader(RemoveHeader(head.headers, "Content-Type"), "Content-Disposition"), [])
  }

  // `head` with what a download needs: Content-Length, Accept-Ranges, ETag and Last-Modified, and for a part its status
  // and Content-Range. An ETag or Last-Modified that `head` has is the one that counts; without them they are made of
  // `size` and `unixMilliseconds`, when the latter is known. Only a 200 is answered conditionally: a `head` with another
  // status gets everything, with the Content-Length.
  function Prepare(request: Request, head: Response, size: nat, unixMilliseconds: Option<int>): (d: Download)
    ensures d.from + d.length <= size
    ensures head.status != 200 ==> d == Download(Response(head.status, SetHeader(head.headers, "Content-Length", Format.Nat(size)), []), 0, size)
    ensures d.head.status == 206 && head.status == 200 ==> request.verb == GET && d.length > 0
  {
    if head.status != 200 then Download(head.(body := []).WithHeader("Content-Length", Format.Nat(size)), 0, size)
    else
      var lastModified := head.Header("Last-Modified").GetOr(if unixMilliseconds.Some? then HttpDate(unixMilliseconds.value) else "");
      var tag := head.Header("ETag").GetOr(if unixMilliseconds.Some? then TagOf(size, unixMilliseconds.value) else "");
      var known := head.(body := []).WithHeader("Accept-Ranges", "bytes");
      var tagged := if tag == "" then known else known.WithHeader("ETag", tag);
      var dated := if lastModified == "" then tagged else tagged.WithHeader("Last-Modified", lastModified);
      match Choose(request, tag, lastModified, size)
      case Whole => Download(dated.WithHeader("Content-Length", Format.Nat(size)), 0, size)
      case Part(first, last) =>
        var length := last + 1 - first;
        var ranged := dated.(status := 206).WithHeader("Content-Range", "bytes " + Format.Nat(first) + "-" + Format.Nat(last) + "/" + Format.Nat(size));
        Download(ranged.WithHeader("Content-Length", Format.Nat(length)), first, length)
      case Beyond =>
        var refused := WithoutBody(dated, 416).WithHeader("Content-Range", "bytes */" + Format.Nat(size));
        Download(refused.WithHeader("Content-Length", "0"), 0, 0)
      case Unchanged => Download(WithoutBody(dated, 304), 0, 0)
  }
}
