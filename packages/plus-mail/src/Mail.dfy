// Plus.Mail: an e-mail as a value, and as the lines that servers send around (RFC 5322, MIME). Pure and verified: whatever is in the subject, the names, the
// texts and the files, it becomes no header, no other part of the message, and not its end. Plus.Smtp sends it.
//
//   Mail.Message(from := Mail.Address("shop@example.com", "The shop"), to := [Mail.Address("ana@example.com")],
//                subject := "Your order", text := "It is on its way.", html := Some("<p>It is on its way.</p>"))
module Plus.Mail {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Base64
  import Date
  import Format
  import Quoted
  import Text
  import Url
  import Utf8

  datatype Address = Address(email: string, name: string := "")

  datatype Attachment = Attachment(name: string, bytes: seq<uint8>, mediaType: string := "application/octet-stream")

  datatype Message = Message(
    from: Address,
    to: seq<Address>,
    subject: string,
    // Give it also when there is HTML: for small screens, for people who listen, and for filters, which do not like messages without it.
    text: string,
    html: Option<string> := None,
    cc: seq<Address> := [],
    // They get it, and nobody sees that they do.
    bcc: seq<Address> := [],
    replyTo: Option<Address> := None,
    attachments: seq<Attachment> := [],
    // Such as ("List-Unsubscribe", "<https://example.com/bye>").
    headers: seq<(string, string)> := [])

  datatype Problem =
    | NotAnAddress(text: string)
    | NoRecipient
    // The name of a header that is none, or of one that is written here anyway, or a value with other letters than ASCII or more than 900.
    | BadHeader(name: string)
    // A type that is not like "image/png", or a name that is empty, longer than 255 letters, or a path: with a / or a \.
    | BadAttachment(name: string)

  function Describe(problem: Problem): string {
    match problem
    case NotAnAddress(text) => "this is no e-mail address: " + Text.Printable(text)
    case NoRecipient => "the message goes to nobody"
    case BadHeader(name) => "a header cannot have this name, or not this value: " + Text.Printable(name)
    case BadAttachment(name) => "the name or the type of this attachment is not possible: " + Text.Printable(name)
  }

  // None: the message can be sent.
  opaque function ProblemOf(message: Message): (r: Option<Problem>)
    ensures r.None? ==>
      && IsEmail(message.from.email)
      && (forall a <- message.to + message.cc + message.bcc + Maybe(message.replyTo) :: IsEmail(a.email))
      && (forall h <- message.headers :: IsHeaderName(h.0) && IsHeaderValue(h.1))
      && (forall a <- message.attachments :: IsGoodAttachment(a))
      && Recipients(message) != []
  {
    var addresses := [message.from] + message.to + message.cc + message.bcc + Maybe(message.replyTo);
    assert forall a <- message.to + message.cc + message.bcc + Maybe(message.replyTo) :: a in addresses;
    var a := FirstNot(addresses, (a: Address) => IsEmail(a.email), 0);
    var h := FirstNot(message.headers, (h: (string, string)) => IsHeaderName(h.0) && IsHeaderValue(h.1), 0);
    var f := FirstNot(message.attachments, IsGoodAttachment, 0);
    if a < |addresses| then Some(NotAnAddress(addresses[a].email))
    else if Recipients(message) == [] then Some(NoRecipient)
    else if h < |message.headers| then Some(BadHeader(message.headers[h].0))
    else if f < |message.attachments| then Some(BadAttachment(message.attachments[f].name))
    else None
  }

  // Everybody who gets it, each once.
  function Recipients(message: Message): seq<string> { Once(message.to + message.cc + message.bcc, 0, [], {}) }

  // The lines of a message, without the ends of the lines. `milliseconds` is the time since 1970, `id` something that no other message has. Who is in bcc is not in it.
  function Lines(message: Message, milliseconds: int, id: string): (lines: seq<string>)
    requires ProblemOf(message).None? && IsId(id)
    ensures forall line <- lines :: IsLine(line)
  {
    HeadIsGood(message, milliseconds, id);
    BodyIsGood(message);
    WholeIsLines(Of(message, milliseconds, id));
    Whole(Of(message, milliseconds, id))
  }

  // All of a message: its headers, and what is in it.
  function Of(message: Message, milliseconds: int, id: string): Part
    requires ProblemOf(message).None? && IsId(id)
  {
    var body := Body(message);
    Part(Head(message, milliseconds, id) + body.headers, body.lines)
  }

  // ---------------------------------------------------------------- what is proved

  // A line that a server takes as it is: at most 998 plain characters, and no "." at the beginning, which would be the end of the message.
  predicate IsLine(line: string) { |line| <= 998 && (forall c <- line :: Quoted.IsPlain(c)) && (line != "" ==> line[0] != '.') }

  // The names of the headers that a program sees, from line i on: up to the first empty line; a line with a space in front belongs to the one before it.
  ghost function NamesIn(lines: seq<string>): seq<string> {
    if lines == [] || lines[0] == "" then []
    else (if lines[0][0] == ' ' then [] else [UpToColon(lines[0])]) + NamesIn(lines[1..])
  }

  ghost function UpToColon(line: string): string { if line == "" || line[0] == ':' then "" else [line[0]] + UpToColon(line[1..]) }

  // The parts that a program sees in the lines of a body (RFC 2046, 5.1): what is between lines that begin with "--" and the boundary, until the one that has "--" at its end too.
  ghost function PartsIn(lines: seq<string>, boundary: string, part: Option<seq<string>>): seq<seq<string>> {
    if lines == [] then []
    else if Text.StartsWith(lines[0], "--" + boundary + "--") then Finished(part)
    else if Text.StartsWith(lines[0], "--" + boundary) then Finished(part) + PartsIn(lines[1..], boundary, Some([]))
    else PartsIn(lines[1..], boundary, if part.Some? then Some(part.value + [lines[0]]) else None)
  }

  ghost function Finished(part: Option<seq<string>>): seq<seq<string>> { if part.Some? then [part.value] else [] }

  // The headers are these, whatever the message says.
  lemma OnlyTheseHeaders(message: Message, milliseconds: int, id: string)
    requires ProblemOf(message).None? && IsId(id)
    ensures NamesIn(Lines(message, milliseconds, id)) == Names(Head(message, milliseconds, id)) + Names(Body(message).headers)
    ensures Names(Head(message, milliseconds, id)) ==
      ["From"] + (if message.to == [] then [] else ["To"]) + (if message.cc == [] then [] else ["Cc"]) + (if message.replyTo.None? then [] else ["Reply-To"])
      + ["Subject", "Date", "Message-ID", "MIME-Version"] + seq(|message.headers|, i requires 0 <= i < |message.headers| => message.headers[i].0)
    ensures Names(Body(message).headers) == ["Content-Type"] + if message.html.None? && message.attachments == [] then ["Content-Transfer-Encoding"] else []
  {
    var part := Of(message, milliseconds, id);
    HeadIsGood(message, milliseconds, id);
    BodyIsGood(message);
    NamesOfHead(part.headers, 0, part.lines);
    assert part.headers[0..] == part.headers;
    NamesTogether(Head(message, milliseconds, id), Body(message).headers);
    NamesOfThis(message, milliseconds, id);
    reveal Body(), Texts();
  }

  // And the parts are the texts and the files, one after the other.
  lemma OnlyTheseParts(message: Message)
    requires ProblemOf(message).None?
    ensures message.html.Some? ==> PartsIn(Texts(message).lines, "texts", None) == Wholes(TextParts(message), 0)
    ensures message.attachments != [] ==> PartsIn(Body(message).lines, "parts", None) == Wholes(Parts(message), 0)
  {
    TextsAreGood(message);
    reveal Body(), Texts();
    if message.html.Some? { PartsOfMany(TextParts(message), "texts", 0, None); }
    if message.attachments != [] {
      PartsAreGood(message);
      PartsOfMany(Parts(message), "parts", 0, None);
    }
  }

  // ---------------------------------------------------------------- addresses

  // name@example.com, in the letters that every server takes: no spaces, quotes or brackets. A name of a domain with other letters is written as xn--... Whether
  // there is somebody, only a message can tell.
  predicate IsEmail(text: string) {
    && |text| <= 254
    && (forall c <- text :: IsEmailChar(c))
    && Text.Count(text, '@') == 1
    && var at := Text.IndexOf(text, '@').GetOr(0);
    && 1 <= at <= 64
    && text[0] != '.' && text[at - 1] != '.' && !Text.Contains(text, "..")
    // Programs would show it as something else: see TextWords.
    && !Text.Contains(text, "=?")
    && IsDomain(text[at + 1..])
  }

  predicate IsAlphanumeric(c: char) { 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' }

  predicate IsEmailChar(c: char) { IsAlphanumeric(c) || c in "@.-_+!#$%&'*/=?^`{|}~" }

  predicate IsDomain(text: string) {
    && (forall c <- text :: IsAlphanumeric(c) || c == '.' || c == '-')
    && (forall part <- Text.Split(text, '.') :: part != "" && part[0] != '-' && part[|part| - 1] != '-')
  }

  // What an id can be made of.
  predicate IsId(id: string) { 1 <= |id| <= 100 && forall c <- id :: Base64.IsForUrl(c) }

  // ---------------------------------------------------------------- headers

  const Own := ["from", "to", "cc", "bcc", "reply-to", "subject", "date", "message-id", "mime-version", "return-path", "received", "sender"]

  predicate IsHeaderName(name: string) {
    && 1 <= |name| <= 60
    && IsAlphanumeric(name[0]) && (forall c <- name :: IsAlphanumeric(c) || c == '-')
    && !Text.StartsWith(Text.ToLowerAscii(name), "content-")
    && Text.ToLowerAscii(name) !in Own
  }

  // As it is: what may be written in another way, and how, is different for each header.
  predicate IsHeaderValue(value: string) { value == "" || IsWord(value) }

  function ValueWords(value: string): (words: seq<string>)
    ensures IsHeaderValue(value) ==> forall w <- words :: IsWord(w)
  { if value == "" then [] else [value] }

  // What fits in one line of a header.
  predicate IsWord(word: string) { 1 <= |word| <= 900 && word[0] != ' ' && forall c <- word :: Quoted.IsPlain(c) }

  // The words of a value: one in the line of the name, and each other one in a line with a space in front, which belongs to it.
  function Header(name: string, words: seq<string>): (lines: seq<string>)
    ensures lines != []
  {
    if words == [] then [name + ":"]
    else [name + ": " + words[0]] + seq(|words| - 1, i requires 0 <= i < |words| - 1 => " " + words[i + 1])
  }

  // A text as it is, or, when it has other letters or could be taken for something else, in pieces "=?UTF-8?B?...?=" that programs show as the text (RFC 2047).
  opaque function TextWords(text: string): (words: seq<string>)
    ensures forall w <- words :: IsWord(w)
  {
    var line := OneLine(text);
    if line == "" then []
    else if IsWord(line) && line[|line| - 1] != ' ' && !Text.Contains(line, "=?") then [line]
    else Encoded(line)
  }

  // 9 letters are at most 36 bytes, and a piece has at most 60 characters: a line with one has at most 76 (RFC 2047), also behind the name of a header.
  const Piece := 9

  function Encoded(text: string): (words: seq<string>)
    ensures forall w <- words :: IsWord(w)
  { seq((|text| + Piece - 1) / Piece, i requires 0 <= i < (|text| + Piece - 1) / Piece => EncodedWord(text[i * Piece..if (i + 1) * Piece < |text| then (i + 1) * Piece else |text|])) }

  function EncodedWord(piece: string): (word: string)
    requires |piece| <= Piece
    ensures IsWord(word)
  {
    var bytes := Utf8.Encode(piece);
    AtMostFour(piece);
    Base64.OfBytesIsPlain(bytes);
    "=?UTF-8?B?" + Base64.OfBytes(bytes) + "?="
  }

  // Name <name@example.com>.
  lemma EmailIsPlain(email: string)
    requires IsEmail(email)
    ensures IsWord(email) && IsWord(DomainOf(email)) && |DomainOf(email)| < |email|
  {
    forall i | 0 <= i < |email| ensures Quoted.IsPlain(email[i]) && email[i] != ' ' { assert IsEmailChar(email[i]); }
    var domain := DomainOf(email);
    if domain == "" { assert Text.Split("", '.') == [""]; }
  }

  opaque function AddressWords(address: Address): (words: seq<string>)
    requires IsEmail(address.email)
    ensures words != [] && forall w <- words :: 1 <= |w| <= 500 && IsWord(w)
  {
    EmailIsPlain(address.email);
    var email := "<" + address.email + ">";
    var name := OneLine(address.name);
    if name == "" then [address.email]
    else if |name| <= 100 && !Text.Contains(name, "=?") && forall c <- name :: Quoted.IsPlain(c) && c != '"' && c != '\\' then ["\"" + name + "\" " + email]
    else ShortEncoded(name) + [email]
  }

  function ShortEncoded(name: string): (words: seq<string>)
    ensures forall w <- words :: 1 <= |w| <= 500 && IsWord(w)
  { Encoded(if |name| <= 200 then name else name[..200]) }

  opaque function ListWords(addresses: seq<Address>, i: nat): (words: seq<string>)
    requires i <= |addresses| && forall a <- addresses :: IsEmail(a.email)
    ensures forall w <- words :: IsWord(w)
    decreases |addresses| - i
  {
    if i == |addresses| then []
    else
      var words := AddressWords(addresses[i]);
      (if i + 1 == |addresses| then words else words[..|words| - 1] + [words[|words| - 1] + ","]) + ListWords(addresses, i + 1)
  }

  // ---------------------------------------------------------------- the headers of a message

  type Line = (string, seq<string>)

  function Head(message: Message, milliseconds: int, id: string): seq<Line>
    requires ProblemOf(message).None?
  { Who(message) + What(message, milliseconds, id) + Others(message) }

  function Who(message: Message): seq<Line>
    requires ProblemOf(message).None?
  {
    [("From", AddressWords(message.from))]
    + (if message.to == [] then [] else [("To", ListWords(message.to, 0))])
    + (if message.cc == [] then [] else [("Cc", ListWords(message.cc, 0))])
    + (if message.replyTo.None? then [] else [("Reply-To", AddressWords(message.replyTo.value))])
  }

  function What(message: Message, milliseconds: int, id: string): seq<Line>
    requires IsEmail(message.from.email)
  { [("Subject", TextWords(message.subject)), ("Date", [Time(milliseconds)]), ("Message-ID", [IdWord(message.from.email, id)]), ("MIME-Version", ["1.0"])] }

  function Others(message: Message): seq<Line> {
    seq(|message.headers|, i requires 0 <= i < |message.headers| => (message.headers[i].0, ValueWords(message.headers[i].1)))
  }

  function IdWord(email: string, id: string): string
    requires IsEmail(email)
  { "<" + id + "@" + DomainOf(email) + ">" }

  function DomainOf(email: string): string
    requires IsEmail(email)
  { email[Text.IndexOf(email, '@').value + 1..] }

  const Days := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
  const Months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  // "Thu, 31 Dec 2026 07:35:22 +0000", for the years with four digits.
  opaque function Time(milliseconds: int): (text: string)
    ensures IsWord(text) && |text| == 31
  {
    var t := Date.OfUnixMilliseconds(milliseconds);
    var year := if 0 <= t.date.year <= 9999 then t.date.year else 1970;
    Days[Date.DayOfWeek(t.date)] + ", " + Two(t.date.day) + " " + Months[t.date.month - 1] + " " + Two(year / 100) + Two(year % 100) + " "
    + Two(t.hour) + ":" + Two(t.minute) + ":" + Two(t.second) + " +0000"
  }

  function Two(n: int): (r: string)
    requires 0 <= n < 100
    ensures |r| == 2 && forall c <- r :: '0' <= c <= '9'
  { [(n / 10 + 48) as char, (n % 10 + 48) as char] }

  // ---------------------------------------------------------------- the parts

  datatype Part = Part(headers: seq<Line>, lines: seq<string>)

  opaque function Body(message: Message): Part { if message.attachments == [] then Texts(message) else Many("mixed", "parts", Parts(message)) }

  function Parts(message: Message): seq<Part> {
    [Texts(message)] + seq(|message.attachments|, i requires 0 <= i < |message.attachments| => File(message.attachments[i]))
  }

  opaque function Texts(message: Message): Part { if message.html.None? then TextPart("plain", message.text) else Many("alternative", "texts", TextParts(message)) }

  function TextParts(message: Message): seq<Part> { [TextPart("plain", message.text)] + if message.html.None? then [] else [TextPart("html", message.html.value)] }

  function TextPart(kind: string, text: string): Part {
    Part([("Content-Type", ["text/" + kind + "; charset=utf-8"]), ("Content-Transfer-Encoding", ["quoted-printable"])], Quoted.Lines(text))
  }

  function File(file: Attachment): Part {
    Part([("Content-Type", [file.mediaType]), ("Content-Disposition", ["attachment;"] + FileName(file.name)), ("Content-Transfer-Encoding", ["base64"])], Base64Lines(file.bytes))
  }

  predicate IsGoodAttachment(file: Attachment) { IsMediaType(file.mediaType) && file.name != "" && '/' !in file.name && '\\' !in file.name && |file.name| <= 255 && forall w <- FileName(file.name) :: IsWord(w) }

  // "image/png", in large or small letters. What has parts of its own can only be sent as something else.
  predicate IsMediaType(text: string) {
    && 3 <= |text| <= 100
    && (forall c <- text :: IsAlphanumeric(c) || c in "/.+-_")
    && Text.Count(text, '/') == 1 && text[0] != '/' && text[|text| - 1] != '/'
    && !Text.StartsWith(Text.ToLowerAscii(text), "multipart/") && !Text.StartsWith(Text.ToLowerAscii(text), "message/")
  }

  // With other letters than these, as RFC 2231 has it: a long one in pieces.
  function FileName(name: string): seq<string> {
    if |name| <= 100 && forall c <- name :: IsAlphanumeric(c) || c in " ._-" then ["filename=\"" + name + "\""]
    else
      var line := OneLine(name);
      if |line| <= LettersPerLine then ["filename*=UTF-8''" + Url.PercentEncode(line)]
      else
        var n := (|line| + LettersPerLine - 1) / LettersPerLine;
        seq(n, i requires 0 <= i < n =>
          "filename*" + Format.Nat(i) + "*=" + (if i == 0 then "UTF-8''" else "") + Url.PercentEncode(line[i * LettersPerLine..if i + 1 < n then (i + 1) * LettersPerLine else |line|]) + if i + 1 < n then ";" else "")
  }

  // Each is at most 12 characters.
  const LettersPerLine := 70

  // 57 bytes are 76 characters.
  const PerLine := 57

  function Base64Lines(bytes: seq<uint8>): seq<string> {
    seq((|bytes| + PerLine - 1) / PerLine, i requires 0 <= i < (|bytes| + PerLine - 1) / PerLine =>
      Base64.OfBytes(bytes[i * PerLine..if (i + 1) * PerLine < |bytes| then (i + 1) * PerLine else |bytes|]))
  } by method {
    var size := Size(bytes);
    var n := size as uint64;
    var out := new Buffer<string>();
    var i: uint64 := 0;
    while i < n
      invariant out.Valid() && fresh(out.Own())
      invariant |out.all| <= (|bytes| + PerLine - 1) / PerLine && i as int == (if |out.all| * PerLine < |bytes| then |out.all| * PerLine else |bytes|)
      invariant out.all == Base64Lines(bytes)[..|out.all|]
      decreases n - i
    {
      var to := if n - i > 57 then i + 57 else n;
      var line := Base64.OfBytes(bytes[i..to]);
      ghost var k := |out.all|;
      assert line == Base64Lines(bytes)[k];
      out.Put(line);
      i := to;
    }
    var lines := out.Contents();
    return lines;
  }

  function Many(kind: string, boundary: string, parts: seq<Part>): Part {
    Part([("Content-Type", ["multipart/" + kind + ";", "boundary=" + boundary])], AllParts(parts, boundary, 0))
  }

  function AllParts(parts: seq<Part>, boundary: string, i: nat): seq<string>
    requires i <= |parts|
    decreases |parts| - i
  { if i == |parts| then ["--" + boundary + "--"] else ["--" + boundary] + Whole(parts[i]) + AllParts(parts, boundary, i + 1) }

  function Whole(part: Part): seq<string> { HeadLines(part.headers, 0) + [""] + part.lines }

  function HeadLines(headers: seq<Line>, i: nat): seq<string>
    requires i <= |headers|
    decreases |headers| - i
  { if i == |headers| then [] else Header(headers[i].0, headers[i].1) + HeadLines(headers, i + 1) }

  // ---------------------------------------------------------------- helpers

  function OneLine(text: string): (r: string)
    ensures |r| == |text|
  { seq(|text|, i requires 0 <= i < |text| => if Text.IsControl(text[i]) then ' ' else text[i]) }
  by method { r := Text.Changed(text, c => if Text.IsControl(c) then ' ' else c); }

  function Maybe<T>(x: Option<T>): seq<T> { if x.Some? then [x.value] else [] }

  function {:tailrecursion} FirstNot<T>(xs: seq<T>, p: T -> bool, i: nat): (r: nat)
    requires i <= |xs|
    ensures i <= r <= |xs| && (forall j | i <= j < r :: p(xs[j])) && (r < |xs| ==> !p(xs[r]))
    decreases |xs| - i
  { if i == |xs| || !p(xs[i]) then i else FirstNot(xs, p, i + 1) }

  // `known` has those that are in `done`. Large and small letters are the same in a domain; what they are before the @ is for the server there to say.
  function {:tailrecursion} Once(addresses: seq<Address>, i: nat, done: seq<string>, known: set<string>): seq<string>
    requires i <= |addresses|
    decreases |addresses| - i
  {
    if i == |addresses| then done
    else
      var email := addresses[i].email;
      var key := Same(email);
      if key in known then Once(addresses, i + 1, done, known) else Once(addresses, i + 1, done + [email], known + {key})
  }

  function Same(email: string): string { match Text.IndexOf(email, '@') case Some(at) => email[..at] + Text.ToLowerAscii(email[at..]) case None => email }

  // ---------------------------------------------------------------- proofs

  // Headers that nothing can get out of.
  ghost predicate IsGoodLine(h: Line) { IsName(h.0) && forall w <- h.1 :: IsWord(w) }

  ghost predicate IsName(name: string) { 1 <= |name| <= 60 && IsAlphanumeric(name[0]) && forall c <- name :: IsAlphanumeric(c) || c == '-' }

  ghost predicate AreGood(headers: seq<Line>) { forall h <- headers :: IsGoodLine(h) }

  ghost predicate IsGoodPart(part: Part) { AreGood(part.headers) && forall l <- part.lines :: IsLine(l) }

  ghost function Names(headers: seq<Line>): seq<string> { seq(|headers|, i requires 0 <= i < |headers| => headers[i].0) }

  ghost function Wholes(parts: seq<Part>, i: nat): seq<seq<string>>
    requires i <= |parts|
  { seq(|parts| - i, k requires 0 <= k < |parts| - i => Whole(parts[i + k])) }

  // None of the lines begins or ends a part of whatever has this boundary.
  ghost predicate HasNo(lines: seq<string>, boundary: string) { forall l <- lines :: !Text.StartsWith(l, "--" + boundary) }

  // A line that is no boundary, whatever the boundary is.
  ghost predicate IsInside(line: string) { IsLine(line) && (line != "" ==> line[0] != '-') }

  lemma HeadLinesAreInside(headers: seq<Line>, i: nat)
    requires i <= |headers| && AreGood(headers)
    ensures forall l <- HeadLines(headers, i) :: IsInside(l) && l != ""
    decreases |headers| - i
  {
    if i < |headers| {
      HeaderIsInside(headers[i]);
      HeadLinesAreInside(headers, i + 1);
    }
  }

  lemma HeaderIsInside(h: Line)
    requires IsGoodLine(h)
    ensures forall l <- Header(h.0, h.1) :: IsInside(l) && l != ""
  {
    var lines := Header(h.0, h.1);
    forall i | 0 <= i < |lines| ensures IsInside(lines[i]) && lines[i] != "" {
      if i < |h.1| { assert IsWord(h.1[i]); }
    }
  }

  lemma WholeIsLines(part: Part)
    requires IsGoodPart(part)
    ensures forall l <- Whole(part) :: IsLine(l)
  { HeadLinesAreInside(part.headers, 0); }

  lemma WholeIsInside(part: Part)
    requires IsGoodPart(part) && forall l <- part.lines :: IsInside(l)
    ensures forall l <- Whole(part) :: IsInside(l)
  { HeadLinesAreInside(part.headers, 0); }

  // ---- what is in the message is good

  lemma HeadIsGood(message: Message, milliseconds: int, id: string)
    requires ProblemOf(message).None? && IsId(id)
    ensures AreGood(Head(message, milliseconds, id))
  {
    var from := message.from.email;
    EmailIsPlain(from);
    var word := IdWord(from, id);
    var domain := DomainOf(from);
    forall c <- word ensures Quoted.IsPlain(c) {
      assert c in "<" || c in id || c in "@" || c in domain || c in ">";
      if c in id { assert Base64.IsForUrl(c); }
      if c in domain { assert IsWord(domain); }
    }
    assert IsWord(word) && IsWord("1.0");
    WhoIsGood(message);
    forall h <- What(message, milliseconds, id) ensures IsGoodLine(h) { }
    forall h <- Others(message) ensures IsGoodLine(h) {
      var i :| 0 <= i < |message.headers| && h == (message.headers[i].0, ValueWords(message.headers[i].1));
      assert message.headers[i] in message.headers;
    }
  }

  // Each step on its own, with as little in view as it needs: all of it at once took the solver from 3 to more than 120 seconds.
  lemma WhoIsGood(message: Message)
    requires ProblemOf(message).None?
    ensures AreGood(Who(message))
  {
    EmailsAreGood(message);
    WhoOfIsGood(message.from, message.to, message.cc, message.replyTo);
  }

  lemma EmailsAreGood(message: Message)
    requires ProblemOf(message).None?
    ensures IsEmail(message.from.email) && (message.replyTo.Some? ==> IsEmail(message.replyTo.value.email))
    ensures (forall a <- message.to :: IsEmail(a.email)) && forall a <- message.cc :: IsEmail(a.email)
  {
    hide IsEmail;
    forall a <- message.to + message.cc ensures IsEmail(a.email) { assert a in message.to + message.cc + message.bcc + Maybe(message.replyTo); }
    forall a <- message.to ensures IsEmail(a.email) { assert a in message.to + message.cc; }
    forall a <- message.cc ensures IsEmail(a.email) { assert a in message.to + message.cc; }
    if message.replyTo.Some? { assert message.replyTo.value in Maybe(message.replyTo); }
  }

  lemma WhoOfIsGood(sender: Address, to: seq<Address>, cc: seq<Address>, replyTo: Option<Address>)
    requires IsEmail(sender.email) && (replyTo.Some? ==> IsEmail(replyTo.value.email))
    requires (forall a <- to :: IsEmail(a.email)) && forall a <- cc :: IsEmail(a.email)
    ensures AreGood(
      [("From", AddressWords(sender))] + (if to == [] then [] else [("To", ListWords(to, 0))]) + (if cc == [] then [] else [("Cc", ListWords(cc, 0))])
      + (if replyTo.None? then [] else [("Reply-To", AddressWords(replyTo.value))]))
  {
    hide IsEmail, AreGood;
    NoneIsGood();
    OneIsGood("From", AddressWords(sender));
    if to != [] { OneIsGood("To", ListWords(to, 0)); }
    if cc != [] { OneIsGood("Cc", ListWords(cc, 0)); }
    if replyTo.Some? { OneIsGood("Reply-To", AddressWords(replyTo.value)); }
    var first, second := [("From", AddressWords(sender))], if to == [] then [] else [("To", ListWords(to, 0))];
    var third := if cc == [] then [] else [("Cc", ListWords(cc, 0))];
    TogetherAreGood(first, second);
    TogetherAreGood(first + second, third);
    TogetherAreGood(first + second + third, if replyTo.None? then [] else [("Reply-To", AddressWords(replyTo.value))]);
  }

  lemma NoneIsGood()
    ensures AreGood([])
  { }

  lemma OneIsGood(name: string, words: seq<string>)
    requires IsName(name) && forall w <- words :: IsWord(w)
    ensures AreGood([(name, words)])
  { }

  lemma TogetherAreGood(a: seq<Line>, b: seq<Line>)
    requires AreGood(a) && AreGood(b)
    ensures AreGood(a + b)
  { }

  lemma NamesTogether(a: seq<Line>, b: seq<Line>)
    ensures Names(a + b) == Names(a) + Names(b)
  { }

  lemma NamesOfThis(message: Message, milliseconds: int, id: string)
    requires ProblemOf(message).None? && IsId(id)
    ensures Names(Head(message, milliseconds, id)) ==
      ["From"] + (if message.to == [] then [] else ["To"]) + (if message.cc == [] then [] else ["Cc"]) + (if message.replyTo.None? then [] else ["Reply-To"])
      + ["Subject", "Date", "Message-ID", "MIME-Version"] + seq(|message.headers|, i requires 0 <= i < |message.headers| => message.headers[i].0)
  {
    var who, what, others := Who(message), What(message, milliseconds, id), Others(message);
    NamesOfWho(message);
    NamesTogether(who, what);
    NamesTogether(who + what, others);
    assert Names(what) == ["Subject", "Date", "Message-ID", "MIME-Version"];
    assert Names(others) == seq(|message.headers|, i requires 0 <= i < |message.headers| => message.headers[i].0);
  }

  lemma NamesOfWho(message: Message)
    requires ProblemOf(message).None?
    ensures Names(Who(message)) ==
      ["From"] + (if message.to == [] then [] else ["To"]) + (if message.cc == [] then [] else ["Cc"]) + (if message.replyTo.None? then [] else ["Reply-To"])
  { }

  lemma BodyIsGood(message: Message)
    requires ProblemOf(message).None?
    ensures IsGoodPart(Body(message))
  {
    TextsAreGood(message);
    reveal Body();
    if message.attachments != [] {
      PartsAreGood(message);
      ManyIsGood("mixed", "parts", Parts(message));
    }
  }

  lemma TextIsGood(kind: string, text: string)
    requires kind == "plain" || kind == "html"
    ensures IsGoodPart(TextPart(kind, text)) && forall l <- TextPart(kind, text).lines :: IsInside(l)
  {
    var part := TextPart(kind, text);
    assert part.headers[0].1 == ["text/" + kind + "; charset=utf-8"];
    assert IsWord(part.headers[0].1[0]);
    assert IsWord("quoted-printable");
    assert IsGoodLine(part.headers[0]) && IsGoodLine(part.headers[1]);
    forall l <- part.lines ensures IsInside(l) { assert Quoted.IsLine(l); }
  }

  lemma TextsAreGood(message: Message)
    ensures forall p <- TextParts(message) :: IsGoodPart(p) && HasNo(Whole(p), "texts")
    ensures IsGoodPart(Texts(message)) && HasNo(Whole(Texts(message)), "parts")
  {
    reveal Texts();
    TextIsGood("plain", message.text);
    WholeIsInside(TextPart("plain", message.text));
    if message.html.Some? {
      TextIsGood("html", message.html.value);
      WholeIsInside(TextPart("html", message.html.value));
      ManyIsGood("alternative", "texts", TextParts(message));
      HeadLinesAreInside(Texts(message).headers, 0);
      NoOther(TextParts(message), 0);
    }
  }

  // The lines around the texts are none of those around the parts.
  lemma NoOther(parts: seq<Part>, i: nat)
    requires i <= |parts| && forall p <- parts :: forall l <- Whole(p) :: IsInside(l)
    ensures HasNo(AllParts(parts, "texts", i), "parts")
    decreases |parts| - i
  {
    var begin, end := "--" + "texts", "--" + "texts" + "--";
    assert begin[2] == 't' && end[2] == 't' && ("--" + "parts")[2] == 'p';
    if i < |parts| { NoOther(parts, i + 1); }
  }

  lemma FileIsGood(file: Attachment)
    requires IsGoodAttachment(file)
    ensures IsGoodPart(File(file)) && forall l <- File(file).lines :: IsInside(l)
  {
    var part := File(file);
    assert IsWord(file.mediaType) by { forall k | 0 <= k < |file.mediaType| ensures Quoted.IsPlain(file.mediaType[k]) && file.mediaType[k] != ' ' { assert file.mediaType[k] in file.mediaType; } }
    assert IsWord("attachment;") && IsWord("base64");
    assert IsGoodLine(part.headers[0]) && IsGoodLine(part.headers[1]) && IsGoodLine(part.headers[2]);
    forall i | 0 <= i < |part.lines| ensures IsInside(part.lines[i]) {
      var piece := file.bytes[i * PerLine..if (i + 1) * PerLine < |file.bytes| then (i + 1) * PerLine else |file.bytes|];
      assert part.lines[i] == Base64.OfBytes(piece);
      Base64.OfBytesIsPlain(piece);
      forall k | 0 <= k < |part.lines[i]| ensures var c := part.lines[i][k]; Quoted.IsPlain(c) && c != '.' && c != '-' { assert Base64.IsForText(part.lines[i][k]); }
    }
  }

  lemma PartsAreGood(message: Message)
    requires ProblemOf(message).None?
    ensures forall p <- Parts(message) :: IsGoodPart(p) && HasNo(Whole(p), "parts")
  {
    TextsAreGood(message);
    forall i | 0 <= i < |message.attachments| ensures var p := File(message.attachments[i]); IsGoodPart(p) && HasNo(Whole(p), "parts") {
      assert message.attachments[i] in message.attachments;
      FileIsGood(message.attachments[i]);
      WholeIsInside(File(message.attachments[i]));
    }
  }

  lemma ManyIsGood(kind: string, boundary: string, parts: seq<Part>)
    requires (kind == "mixed" && boundary == "parts") || (kind == "alternative" && boundary == "texts")
    requires forall p <- parts :: IsGoodPart(p)
    ensures IsGoodPart(Many(kind, boundary, parts))
  {
    var words := ["multipart/" + kind + ";", "boundary=" + boundary];
    assert IsWord(words[0]) && IsWord(words[1]);
    assert IsGoodLine(("Content-Type", words));
    AllPartsAreLines(parts, boundary, 0);
  }

  lemma AllPartsAreLines(parts: seq<Part>, boundary: string, i: nat)
    requires i <= |parts| && (boundary == "parts" || boundary == "texts") && forall p <- parts :: IsGoodPart(p)
    ensures forall l <- AllParts(parts, boundary, i) :: IsLine(l)
    decreases |parts| - i
  {
    if i < |parts| {
      WholeIsLines(parts[i]);
      AllPartsAreLines(parts, boundary, i + 1);
    }
  }

  // ---- and is read as it was meant

  lemma NameIsRead(name: string, rest: string)
    requires forall c <- name :: c != ':'
    ensures UpToColon(name + ":" + rest) == name
  {
    if name != "" {
      assert (name + ":" + rest)[1..] == name[1..] + ":" + rest;
      assert name[0] in name;
      assert forall c <- name[1..] :: c in name;
      NameIsRead(name[1..], rest);
      assert [name[0]] + name[1..] == name;
    }
  }

  // Lines with a space in front add no name.
  lemma {:induction false} NoNames(more: seq<string>, rest: seq<string>)
    requires forall l <- more :: l != "" && l[0] == ' '
    ensures NamesIn(more + rest) == NamesIn(rest)
    decreases |more|
  {
    if more == [] { assert more + rest == rest; } else {
      var all := more + rest;
      assert all[0] == more[0] && more[0] in more && all[1..] == more[1..] + rest;
      forall l <- more[1..] ensures l != "" && l[0] == ' ' { assert l in more; }
      NoNames(more[1..], rest);
      calc { NamesIn(all); [] + NamesIn(all[1..]); NamesIn(all[1..]); NamesIn(rest); }
    }
  }

  lemma NamesOfHead(headers: seq<Line>, i: nat, body: seq<string>)
    requires i <= |headers| && AreGood(headers)
    ensures NamesIn(HeadLines(headers, i) + [""] + body) == Names(headers[i..])
    decreases |headers| - i
  {
    var rest := HeadLines(headers, i) + [""] + body;
    if i < |headers| {
      var h := headers[i];
      assert IsGoodLine(h);
      var lines, after := Header(h.0, h.1), HeadLines(headers, i + 1) + [""] + body;
      assert rest == [lines[0]] + (lines[1..] + after);
      assert rest[1..] == lines[1..] + after;
      NameIsRead(h.0, if h.1 == [] then "" else " " + h.1[0]);
      assert lines[0] == h.0 + ":" + (if h.1 == [] then "" else " " + h.1[0]);
      NoNames(lines[1..], after);
      NamesOfHead(headers, i + 1, body);
      assert Names(headers[i..]) == [h.0] + Names(headers[i + 1..]);
    }
  }

  lemma NotTheEnd(line: string, boundary: string)
    requires !Text.StartsWith(line, "--" + boundary)
    ensures !Text.StartsWith(line, "--" + boundary + "--")
  {
    var begin, end := "--" + boundary, "--" + boundary + "--";
    if Text.StartsWith(line, end) { assert line[..|begin|] == end[..|begin|] == begin; }
  }

  lemma InsidePart(lines: seq<string>, rest: seq<string>, boundary: string, part: seq<string>)
    requires HasNo(lines, boundary)
    ensures PartsIn(lines + rest, boundary, Some(part)) == PartsIn(rest, boundary, Some(part + lines))
  {
    if lines == [] {
      assert lines + rest == rest && part + lines == part;
    } else {
      assert (lines + rest)[1..] == lines[1..] + rest;
      NotTheEnd(lines[0], boundary);
      InsidePart(lines[1..], rest, boundary, part + [lines[0]]);
      assert part + [lines[0]] + lines[1..] == part + lines;
    }
  }

  lemma PartsOfMany(parts: seq<Part>, boundary: string, i: nat, part: Option<seq<string>>)
    requires i <= |parts| && forall p <- parts :: HasNo(Whole(p), boundary)
    ensures PartsIn(AllParts(parts, boundary, i), boundary, part) == Finished(part) + Wholes(parts, i)
    decreases |parts| - i
  {
    var lines := AllParts(parts, boundary, i);
    if i < |parts| {
      var whole, after := Whole(parts[i]), AllParts(parts, boundary, i + 1);
      assert lines[1..] == whole + after;
      InsidePart(whole, after, boundary, []);
      assert [] + whole == whole;
      PartsOfMany(parts, boundary, i + 1, Some(whole));
      assert Wholes(parts, i) == [whole] + Wholes(parts, i + 1);
    }
  }

  lemma RecipientsAreEmails(message: Message)
    requires ProblemOf(message).None?
    ensures forall e <- Recipients(message) :: IsEmail(e)
  { OnceAreEmails(message.to + message.cc + message.bcc, 0, [], {}); }

  lemma OnceAreEmails(addresses: seq<Address>, i: nat, done: seq<string>, known: set<string>)
    requires i <= |addresses| && (forall a <- addresses :: IsEmail(a.email)) && forall e <- done :: IsEmail(e)
    ensures forall e <- Once(addresses, i, done, known) :: IsEmail(e)
    decreases |addresses| - i
  { }

  lemma AtMostFour(text: string)
    ensures |Utf8.Encode(text)| <= 4 * |text|
  { if text != "" { AtMostFour(text[1..]); } }
}
