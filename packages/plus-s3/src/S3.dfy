// Plus.S3: files in a bucket, at Amazon S3 and all that speak like it: MinIO, Cloudflare R2, Backblaze B2, Google Cloud Storage, Hetzner, Garage.
//
//   var photos := S3.Bucket("photos", Aws.Keys(id, secret), "eu-west-1");
//   var _ :- photos.Put("ana/1.png", bytes, "image/png");
//   var bytes :- photos.Get("ana/1.png");                       // None when it is not there
//   var link := photos.Link("ana/1.png", now, seconds := 600);  // for a browser
//
// Every method can be called from several threads. What is safe to do again is tried again when the network or the service fails.
module Plus.S3 {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Aws
  import Client = Http.Client
  import Clock
  import Date
  import Files
  import Format
  import Hash
  import Hex
  import Http.Message
  import Parse
  import Path
  import Random
  import Retry
  import Text
  import Url
  import Utf8
  import Xml

  datatype Error =
    // No answer. Whether something was done is not known.
    | NoConnection(error: Client.Error)
    // What the service says, such as "AccessDenied" and "NoSuchBucket".
    | Refused(status: nat, code: string, message: string)
    // A name that no object can have here: see IsKey.
    | BadKey(key: string)
    // A header with a line break or with letters that are not ASCII.
    | BadHeader(name: string)
    // The address of the service is no address, or the name of the bucket is no name.
    | BadBucket(name: string)
    // More than was asked for.
    | TooLarge(most: nat)
    // The answer is none of S3.
    | NoS3
    // Of the file on this computer.
    | NoFile(problem: Files.Error)

  function Describe(error: Error): string {
    match error
    case NoConnection(e) => (match e
      case InvalidUrl(_) => "the address of the service is not possible"
      case ConnectionFailed(why) => "no connection: " + why
      case TlsFailed(why) => "no safe connection: " + why
      case Timeout => "no answer in time"
      case TooLarge(_) => "the answer is too long"
      case Other(why) => why)
    case Refused(status, code, message) => "the service says " + Format.Nat(status) + " " + (if code == "" && message == "" then "and not why" else Text.Printable(code) + ": " + Text.Printable(message))
    case BadKey(key) => "no object can have this name: " + Text.Printable(key)
    case BadHeader(name) => "this header cannot be sent: " + Text.Printable(name)
    case BadBucket(name) => "no bucket can have this name, or the address is not possible: " + Text.Printable(name)
    case TooLarge(most) => "the object is larger than " + Format.Nat(most) + " bytes"
    case NoS3 => "the answer is none of S3"
    case NoFile(e) => Files.Describe(e)
  }

  // `modified` in milliseconds since 1970. `tag` changes with the content.
  datatype Object = Object(key: string, size: nat, modified: int, tag: string)

  // Up to 1000 objects, and where the next ones begin, if there are more. `folders` are what the names have before the next "/", when they are asked for.
  datatype Page = Page(objects: seq<Object>, folders: seq<string>, next: Option<string>)

  // What can be the name of an object: at most 1024 bytes, any characters. Not "." and ".." as a part between two "/": on the way to the service these would be taken away, and it would be
  // another object.
  predicate IsKey(key: string) { key != "" && |Utf8.Encode(key)| <= 1024 && forall part <- Text.Split(key, '/') :: part != "." && part != ".." }

  predicate IsBucketName(name: string) {
    && 3 <= |name| <= 63 && (forall c <- name :: 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-' || c == '.')
    && name[0] !in "-." && name[|name| - 1] !in "-." && !Text.Contains(name, "..")
  }

  // `endpoint` is for services that are not Amazon's: "http://localhost:9000", "https://ACCOUNT.r2.cloudflarestorage.com".
  datatype Bucket = Bucket(name: string, keys: Aws.Keys, region: string := "us-east-1", endpoint: Option<string> := None, timeoutMilliseconds: nat := 60_000)
  {
    // ------------------------------------------------------------ one object

    // The whole object, if it has no more than `most` bytes. None: there is none with this name.
    method Get(key: string, most: nat := 100_000_000) returns (r: Result<Option<seq<uint8>>, Error>)
      decreases *
    {
      var object_ :- Begin(key);
      if object_.None? { return Success(None); }
      var all := object_.value.ReadAll(most);
      match all
      case Success(bytes) => return Success(Some(bytes));
      case Failure(error) => return Failure(if error.TooLarge? then TooLarge(most) else NoConnection(error));
    }

    // Writes the object to a file. The file is only there when all of it has come. False: there is no object with this name. With more than `most` bytes it is
    // a failure.
    method Download(key: string, path: string, most: nat := MostObject) returns (r: Result<bool, Error>)
      decreases *
    {
      var object_ :- Begin(key);
      if object_.None? { return Success(false); }
      // In the same folder. Its name says nothing of the file: there may be no room for more letters.
      var name := Random.Uuid();
      var part := Path.Join(Path.Parent(path).GetOr(""), name + ".part");
      var file := Files.OpenWrite(part);
      if file.Failure? { object_.value.Close(); return Failure(NoFile(file.error)); }
      var error: Option<Error> := None;
      var size := 0;
      while error.None?
        decreases *
      {
        var piece := object_.value.Read();
        if piece.Failure? { error := Some(NoConnection(piece.error)); break; }
        if piece.value == [] { break; }
        size := size + |piece.value|;
        if size > most { error := Some(TooLarge(most)); break; }
        var written := file.value.WriteBytes(piece.value);
        if written.Failure? { error := Some(NoFile(written.error)); }
      }
      object_.value.Close();
      var closed := file.value.Close();
      if error.None? && closed.Failure? { error := Some(NoFile(closed.error)); }
      if error.None? {
        var moved := Files.Move(part, path);
        if moved.Success? { return Success(true); }
        error := Some(NoFile(moved.error));
      }
      var _ := Files.Delete(part);
      return Failure(error.value);
    }

    method Put(key: string, bytes: seq<uint8>, contentType: string := Bytes, headers: seq<(string, string)> := []) returns (r: Result<(), Error>) {
      var answer :- Ask(Message.PUT, key, [], [("content-type", contentType)] + headers, bytes);
      return if answer.IsSuccess() then Success(()) else Failure(Refusal(answer));
    }

    // Only if there is none with this name yet. False if there is one.
    method PutNew(key: string, bytes: seq<uint8>, contentType: string := Bytes, headers: seq<(string, string)> := []) returns (r: Result<bool, Error>) {
      // Not again after a failure: that would find what the first time has written.
      var answer :- Ask(Message.PUT, key, [], [("content-type", contentType), ("if-none-match", "*")] + headers, bytes, 1);
      if answer.status == 412 { return Success(false); }
      return if answer.IsSuccess() then Success(true) else Failure(Refusal(answer));
    }

    // A file, piece by piece. Its hash is signed, so when it changes in the meantime, or on its way, the service refuses it. S3 takes at most 5 GB at once.
    method Upload(key: string, path: string, contentType: string := Bytes, headers: seq<(string, string)> := []) returns (r: Result<(), Error>)
      decreases *
    {
      var hash := Hash.Sha256OfFile(path);
      if hash.Failure? { return Failure(NoFile(hash.error)); }
      var file := Files.OpenBytes(path);
      if file.Failure? { return Failure(NoFile(file.error)); }
      var size := Files.Length(file.value);
      var now := Clock.UnixMilliseconds();
      var asked := Signed("PUT", key, [], [("content-type", contentType)] + headers, Hex.OfBytes(hash.value), now);
      if asked.Failure? { var _ := file.value.Close(); return Failure(asked.error); }
      var begun := Client.Begin(Message.PUT, asked.value.0, asked.value.1 + [("content-length", Format.Nat(size))], How());
      if begun.Failure? { var _ := file.value.Close(); return Failure(NoConnection(begun.error)); }
      while true
        decreases *
      {
        var piece := file.value.Read(1_048_576);
        if piece.Failure? { begun.value.Cancel(); var _ := file.value.Close(); return Failure(NoFile(piece.error)); }
        if piece.value == [] { break; }
        // A service that does not want it says why in its answer.
        var sent := begun.value.Write(piece.value);
        if sent.Failure? { break; }
      }
      var _ := file.value.Close();
      var end := begun.value.Finish();
      if end.Failure? { return Failure(NoConnection(end.error)); }
      var answer :- Rest(end.value);
      return if answer.IsSuccess() then Success(()) else Failure(Refusal(answer));
    }

    // It is no failure when there was none.
    method Delete(key: string) returns (r: Result<(), Error>) {
      var answer :- Ask(Message.DELETE, key);
      return if answer.IsSuccess() || IsMissing(answer) then Success(()) else Failure(Refusal(answer));
    }

    // Without the content. The answer has no words, so None is also what comes when there is no such bucket.
    method About(key: string) returns (r: Result<Option<Object>, Error>) {
      var answer :- Ask(Message.HEAD, key);
      // An answer to HEAD has no body, so this is all that it says.
      if answer.status == 404 { return Success(None); }
      if !answer.IsSuccess() { return Failure(Refusal(answer)); }
      var size, modified := Parse.Nat(answer.Header("Content-Length").GetOr("")), OfHttpDate(answer.Header("Last-Modified").GetOr(""));
      if size.Failure? || modified.None? { return Failure(NoS3); }
      return Success(Some(Object(key, size.value, modified.value, Unquoted(answer.Header("ETag").GetOr("")))));
    }

    // From here, or from another bucket of the same service that these keys can read. False: there is no such object.
    method Copy(from: string, to: string, fromBucket: string := name) returns (r: Result<bool, Error>) {
      if !IsKey(from) { return Failure(BadKey(from)); }
      if !IsBucketName(fromBucket) { return Failure(BadBucket(fromBucket)); }
      var answer :- Ask(Message.PUT, to, [], [("x-amz-copy-source", Url.FormatPath([fromBucket] + Text.Split(from, '/')))]);
      if IsMissing(answer) { return Success(false); }
      // It may have begun with 200 and failed later.
      return if answer.IsSuccess() && CodeOf(answer).None? then Success(true) else Failure(Refusal(answer));
    }

    // ------------------------------------------------------------ many

    // The objects whose names begin with `prefix`, in the order of their names; `from` is the `next` of the page before. With inFolders := true, what is behind another "/" is not in it,
    // but as one of the folders.
    method List(prefix: string := "", from: Option<string> := None, inFolders: bool := false, most: nat := 1000) returns (r: Result<Page, Error>) {
      var answer :- AskPath(Message.GET, [], [("list-type", "2"), ("encoding-type", "url"), ("prefix", prefix), ("max-keys", Format.Nat(most))]
        + (if inFolders then [("delimiter", "/")] else []) + if from.Some? then [("continuation-token", from.value)] else []);
      if !answer.IsSuccess() { return Failure(Refusal(answer)); }
      var page := PageOf(Utf8.DecodeAll(answer.body));
      return if page.Some? then Success(page.value) else Failure(NoS3);
    }

    // Makes the bucket. It is no failure when these keys have made it before.
    method Create() returns (r: Result<(), Error>) {
      var where := if region == "us-east-1" then ""
        else ("<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><LocationConstraint>" + region + "</LocationConstraint></CreateBucketConfiguration>");
      if !IsWord(region) { return Failure(BadBucket(region)); }
      var answer :- AskPath(Message.PUT, [], [], [], Utf8.Encode(where));
      return if answer.IsSuccess() || CodeOf(answer) == Some("BucketAlreadyOwnedByYou") then Success(()) else Failure(Refusal(answer));
    }

    // ------------------------------------------------------------ links

    // For others, such as a browser: who has it can read this object until `seconds` have gone by, at most a week. With verb := Message.PUT it is for writing it: anything, of any size up to
    // 5 GB. The headers are part of what is allowed, and have to be sent: [("content-type", "image/png")], so that nobody puts a page there.
    function Link(key: string, now: int, seconds: nat := 600, verb: Message.Method := Message.GET, headers: seq<(string, string)> := []): Result<string, Error>
      requires seconds > 0
    {
      var wrong := FirstNot(headers, 0);
      if !IsKey(key) then Failure(BadKey(key))
      else if wrong < |headers| then Failure(BadHeader(headers[wrong].0))
      else
        var place :- Place();
        var request := RequestFor(Message.MethodName(verb), Text.Split(key, '/'), [], headers, Aws.Unsigned);
        Success(place.base + Url.FormatPath(request.path) + "?" + Url.FormatQuery(Aws.Query(request, Scope(), keys, now, if seconds > 604_800 then 604_800 else seconds)))
    }

    // ------------------------------------------------------------ how

    function Scope(): Aws.Scope { Aws.Scope(region, "s3") }

    // Amazon wants the bucket in the name of the server; the others take it in the path as well, and there it needs no names in DNS. A name with a dot has no certificate as a server.
    function Place(): (r: Result<Place, Error>)
      ensures r.Success? ==> '\n' !in r.value.host
    {
      if !IsBucketName(name) then Failure(BadBucket(name))
      else if endpoint.None? then
        if !IsWord(region) then Failure(BadBucket(region))
        else if '.' in name then Success(PlaceAt("https", "s3." + region + ".amazonaws.com", [name]))
        else Success(PlaceAt("https", name + ".s3." + region + ".amazonaws.com", []))
      else
        match Url.ParseUrl(endpoint.value)
        case Failure(_) => Failure(BadBucket(endpoint.value))
        case Success(url) =>
          if url.scheme !in ["http", "https"] || url.userInfo.Some? || url.path !in ["", "/"] || url.query.Some? || url.fragment.Some? then Failure(BadBucket(endpoint.value))
          else
            // As HTTP sends it: without the usual port.
            var port := if url.port == Some(if url.scheme == "https" then 443 else 80) then None else url.port;
            var host := Url.FormatHostAndPort(url.host, port);
            if forall c <- host :: '!' <= c <= '~' then Success(PlaceAt(url.scheme, host, [name])) else Failure(BadBucket(endpoint.value))
    }

    // The address and the headers of a request.
    function Signed(verb: string, key: string, query: seq<(string, string)>, headers: seq<(string, string)>, hash: string, now: int): Result<(string, seq<(string, string)>), Error> {
      if !IsKey(key) then Failure(BadKey(key)) else SignedPath(verb, Text.Split(key, '/'), query, headers, hash, now)
    }

    function SignedPath(verb: string, path: seq<string>, query: seq<(string, string)>, headers: seq<(string, string)>, hash: string, now: int): (r: Result<(string, seq<(string, string)>), Error>)
      // So the theorem of Plus.Aws is about it.
      ensures r.Success? && '\n' !in verb && '\n' !in hash ==> Aws.IsGood(RequestFor(verb, path, query, headers, hash))
    {
      var place :- Place();
      var wrong := FirstNot(headers, 0);
      if wrong < |headers| then Failure(BadHeader(headers[wrong].0))
      else
        var request := RequestFor(verb, path, query, headers, hash);
        assert forall k | 0 <= k < |headers| :: IsHeader(headers[k]) && request.headers[k + 1] == (Text.ToLowerAscii(headers[k].0), headers[k].1);
        assert forall h <- request.headers :: '\n' !in h.0 && ':' !in h.0 && '\n' !in h.1 by {
          forall h <- request.headers ensures '\n' !in h.0 && ':' !in h.0 && '\n' !in h.1 {
            var i :| 0 <= i < |request.headers| && h == request.headers[i];
            if i > 0 { SmallIsAName(headers[i - 1].0); }
          }
        }
        var with := Aws.Headers(request, Scope(), keys, now);
        assert with[0] == request.headers[0];
        // `host` is what HTTP sends of its own.
        Success((place.base + Url.FormatPath(request.path) + (if query == [] then "" else "?" + Url.FormatQuery(query)), with[1..]))
    }

    function RequestFor(verb: string, path: seq<string>, query: seq<(string, string)>, headers: seq<(string, string)>, hash: string): Aws.Request {
      var place := Place().GetOr(PlaceAt("", "", []));
      var all := place.path + path;
      Aws.Request(verb, if all == [] then [""] else all, query, [("host", place.host)] + seq(|headers|, i requires 0 <= i < |headers| => (Text.ToLowerAscii(headers[i].0), headers[i].1)), hash)
    }

    method Ask(verb: Message.Method, key: string, query: seq<(string, string)> := [], headers: seq<(string, string)> := [], body: seq<uint8> := [], tries: nat := 4)
      returns (r: Result<Message.Response, Error>)
    {
      if !IsKey(key) { return Failure(BadKey(key)); }
      r := AskPath(verb, Text.Split(key, '/'), query, headers, body, tries);
    }

    // Nothing is decompressed: an object is the bytes that were put there. And no answer but that of Get and Download is large.
    function How(): Client.Options { Client.Options(timeoutMilliseconds, false, MostAnswer, false) }

    // `timeoutMilliseconds`, and with a body ten seconds more for each megabyte: that is 100 kB in a second.
    // Again when nobody answered, or when the service says that it has too much to do or that something went wrong there.
    method AskPath(verb: Message.Method, path: seq<string>, query: seq<(string, string)> := [], headers: seq<(string, string)> := [], body: seq<uint8> := [], tries: nat := 4)
      returns (r: Result<Message.Response, Error>)
    {
      var hash := Hex.OfBytes(Hash.Sha256(body));
      r := Failure(NoS3);
      for attempt := 0 to if tries == 0 then 1 else tries {
        if attempt > 0 { Retry.Wait(attempt - 1); }
        var now := Clock.UnixMilliseconds();
        var asked :- SignedPath(Message.MethodName(verb), path, query, headers, hash, now);
        var answer := Client.Send(verb, asked.0, asked.1, body, How().(timeoutMilliseconds := if timeoutMilliseconds == 0 then 0 else timeoutMilliseconds + |body| / 100));
        r := answer.MapFailure((e: Client.Error) => NoConnection(e));
        if (if answer.Success? then answer.value.status !in [429, 500, 502, 503, 504] else !answer.error.ConnectionFailed? && (!answer.error.Timeout? || |body| > 1_000_000)) { return; }
      }
    }

    // GET, whose answer is read piece by piece. None: there is no such object.
    method Begin(key: string) returns (r: Result<Option<Client.Incoming>, Error>)
      decreases *
    {
      var hash := Hex.OfBytes(Hash.Sha256([]));
      r := Failure(NoS3);
      for attempt := 0 to 4 {
        if attempt > 0 { Retry.Wait(attempt - 1); }
        var now := Clock.UnixMilliseconds();
        var asked :- Signed("GET", key, [], [], hash, now);
        var object_ := Client.Open(Message.GET, asked.0, asked.1, [], How());
        if object_.Failure? {
          r := Failure(NoConnection(object_.error));
          if !object_.error.ConnectionFailed? && !object_.error.Timeout? { return; }
        } else {
          var head := object_.value.Head();
          if head.IsSuccess() { return Success(Some(object_.value)); }
          var answer :- Rest(object_.value);
          if IsMissing(answer) { return Success(None); }
          r := Failure(Refusal(answer));
          if answer.status !in [429, 500, 502, 503, 504] { return; }
        }
      }
    }
  }

  const Bytes := "application/octet-stream"
  const MostObject: nat := 50_000_000_000_000    // as S3
  const MostAnswer: nat := 50_000_000            // a page of 1000 names of 1024 bytes each, all of them encoded, is less

  // Where a bucket is: "https://host", the host as HTTP says it, and the beginning of all paths.
  datatype Place = Place(base: string, host: string, path: seq<string>)
  function PlaceAt(scheme: string, host: string, path: seq<string>): Place { Place(scheme + "://" + host, host, path) }

  predicate IsWord(text: string) { text != "" && forall c <- text :: 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-' }

  // A header that can be signed: what the two sides see has to be the same, so there is nothing that one of them would change.
  predicate IsHeader(header: (string, string)) {
    && header.0 != "" && (forall c <- header.0 :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-')
    && (forall c <- header.1 :: ' ' <= c <= '~') && !Text.Contains(header.1, "  ") && (header.1 != "" ==> header.1[0] != ' ' && header.1[|header.1| - 1] != ' ')
    && Text.ToLowerAscii(header.0) !in ["host", "authorization", "x-amz-date", "x-amz-content-sha256", "x-amz-security-token", "content-length"]
  }

  lemma SmallIsAName(name: string)
    requires forall c <- name :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c == '-'
    ensures forall c <- Text.ToLowerAscii(name) :: 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-'
  {
    var small := Text.ToLowerAscii(name);
    forall c <- small ensures 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-' { var i :| 0 <= i < |small| && c == small[i]; assert name[i] in name; }
  }

  function {:tailrecursion} FirstNot(headers: seq<(string, string)>, i: nat): (r: nat)
    requires i <= |headers|
    ensures i <= r <= |headers| && forall k | i <= k < r :: IsHeader(headers[k])
    decreases |headers| - i
  { if i < |headers| && IsHeader(headers[i]) && !IsAgain(headers, i) then FirstNot(headers, i + 1) else i }

  // The same name before it. The service would see one header with both values.
  predicate IsAgain(headers: seq<(string, string)>, i: nat)
    requires i < |headers|
  { exists k | 0 <= k < i :: Text.ToLowerAscii(headers[k].0) == Text.ToLowerAscii(headers[i].0) }

  // ---------------------------------------------------------------- answers

  // All of an answer that says no, or that says little.
  method Rest(incoming: Client.Incoming) returns (r: Result<Message.Response, Error>)
    decreases *
  {
    var head := incoming.Head();
    var body := incoming.ReadAll(1_000_000);
    if body.Failure? { return Failure(NoConnection(body.error)); }
    return Success(head.(body := body.value));
  }

  // The bucket is there, and the object is not.
  predicate IsMissing(answer: Message.Response) { answer.status == 404 && CodeOf(answer) == Some("NoSuchKey") }

  // <Error><Code>AccessDenied</Code><Message>...
  function ErrorOf(answer: Message.Response): Option<Xml.Xml> {
    if |answer.body| > 1_000_000 then None
    else match Xml.Parse(Utf8.DecodeAll(answer.body)) case Success(xml) => if xml.Element? && xml.name == "Error" then Some(xml) else None case Failure(_) => None
  }

  function CodeOf(answer: Message.Response): Option<string> { var error :- ErrorOf(answer); Some(ContentOf(error, "Code")) }

  function Refusal(answer: Message.Response): Error {
    match ErrorOf(answer) case Some(error) => Refused(answer.status, ContentOf(error, "Code"), ContentOf(error, "Message")) case None => Refused(answer.status, "", "")
  }

  function ContentOf(xml: Xml.Xml, name: string): string { match xml.Child(name) case Some(child) => child.Content() case None => "" }

  function PageOf(text: string): Option<Page> {
    var xml :- Xml.Parse(text).ToOption();
    if !xml.Element? || xml.name != "ListBucketResult" then None
    else
      var objects :- ObjectsOf(xml.All("Contents"), 0, []);
      var folders :- FoldersOf(xml.All("CommonPrefixes"), 0, []);
      var next := ContentOf(xml, "NextContinuationToken");
      Some(Page(objects, folders, if ContentOf(xml, "IsTruncated") == "true" && next != "" then Some(next) else None))
  }

  function {:tailrecursion} ObjectsOf(items: seq<Xml.Xml>, i: nat, done: seq<Object>): Option<seq<Object>>
    requires i <= |items|
    decreases |items| - i
  {
    if i == |items| then Some(done)
    else
      var key :- Url.DecodeQueryComponent(ContentOf(items[i], "Key")).ToOption();
      var size :- Parse.Nat(ContentOf(items[i], "Size")).ToOption();
      var modified :- Date.ParseUnix(ContentOf(items[i], "LastModified")).ToOption();
      ObjectsOf(items, i + 1, done + [Object(key, size, modified, Unquoted(ContentOf(items[i], "ETag")))])
  }

  function {:tailrecursion} FoldersOf(items: seq<Xml.Xml>, i: nat, done: seq<string>): Option<seq<string>>
    requires i <= |items|
    decreases |items| - i
  { if i == |items| then Some(done) else var folder :- Url.DecodeQueryComponent(ContentOf(items[i], "Prefix")).ToOption(); FoldersOf(items, i + 1, done + [folder]) }

  function Unquoted(tag: string): string { if |tag| >= 2 && tag[0] == '"' && tag[|tag| - 1] == '"' then tag[1..|tag| - 1] else tag }

  const Months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  // "Wed, 21 Oct 2015 07:28:00 GMT"
  function OfHttpDate(text: string): Option<int> {
    if |text| != 29 then None
    else
      Date.ParseUnix(text[12..16] + "-" + Date.Digits(MonthOf(text[8..11], 0), 2) + "-" + text[5..7] + "T" + text[17..25] + "Z").ToOption()
  }

  // 13 when it is none, which no date has.
  function {:tailrecursion} MonthOf(name: string, i: nat): nat
    requires i <= 12
    decreases 12 - i
  { if i == 12 || Months[i] == name then i + 1 else MonthOf(name, i + 1) }
}
