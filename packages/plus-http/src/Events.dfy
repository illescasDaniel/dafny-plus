// Plus.Http.Events: server-sent events (text/event-stream), with which a server tells a web page or a program what
// happens while it happens. Pure. A server sends ToBytes(event) with Server.Stream.Write; a client gives what
// Client.Incoming.Read returns to Reader.Feed. Browsers have EventSource for it.
module Plus.Http.Events {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import Format
  import Parse
  import Text
  import Utf8

  const ContentType := "text/event-stream"

  // `name` is "message" when it is not said; `id` comes back in the header Last-Event-ID when a client connects again.
  datatype Event = Event(data: string, name: string := "message", id: string := "")

  // Nothing in a name or an id can end its line.
  function Line(field: string, value: string): string { field + ": " + Text.Printable(value) + "\n" }

  function DataLines(lines: seq<string>): string {
    Text.Join(seq(|lines|, i requires 0 <= i < |lines| => "data: " + lines[i] + "\n"), "")
  }

  // "\r" alone ends a line too: here, all ends of lines are "\n".
  function OneLineEnd(text: string): string { Text.Replace(Text.Replace(text, "\r\n", "\n"), "\r", "\n") }

  function ToText(event: Event): string {
    (if event.name == "message" then "" else Line("event", event.name))
    + (if event.id == "" then "" else Line("id", event.id))
    + DataLines(Text.Split(OneLineEnd(event.data), '\n')) + "\n"
  }

  function ToBytes(event: Event): seq<uint8> { Utf8.Encode(ToText(event)) }

  // Says nothing, but shows that the connection is alive. Send one every half a minute or so when there is no event:
  // servers and proxies between here and there close connections that are quiet.
  const Alive: seq<uint8> := [58, 10, 10]   // ":\n\n"

  // How long a client waits before it connects again.
  function RetryAfter(milliseconds: nat): seq<uint8> { Utf8.Encode("retry: " + Format.Nat(milliseconds) + "\n\n") }

  // ---------------------------------------------------------------- reading

  // What was read so far. Start with NewReader.
  datatype Reader = Reader(
    rest: seq<uint8>,       // the beginning of a line that has not ended
    data: seq<string>,      // the lines of the event that has not ended
    name: string,
    id: string,             // of the last event that has come: for the header Last-Event-ID after a lost connection
    retry: Option<nat>,     // the last wish of the server
    held: nat := 0,         // how much is in `data`
    most: nat := 16_777_216,
    coming: Option<string> := None,   // the id in the event that has not ended
    begun: bool := false,             // a line was read: only the first one can have a byte order mark
    tooLong: bool := false) // an event was longer than `most`: there will be no more events. Close the connection
  {
    // The next bytes, cut anywhere, and the events that they complete. Lines end with "\n" or "\r\n".
    function Feed(bytes: seq<uint8>): (Reader, seq<Event>) {
      if tooLong then (this, [])
      else
        // Only the new bytes are searched for ends of lines: there is none in `rest`.
        var (lines, left) := Cut(bytes);
        if lines == [] then this.(rest := rest + left).Limited([])
        else
          var reading := Lines([rest + lines[0]] + lines[1..]);
          reading.reader.(rest := left).Limited(reading.events)
    }

    function Limited(events: seq<Event>): (Reader, seq<Event>) {
      if |rest| + held > most then (this.(rest := [], data := [], held := 0, tooLong := true), events) else (this, events)
    }

    function Lines(lines: seq<seq<uint8>>): Reading
      decreases |lines|
    {
      if |lines| == 0 then Reading(this, [])
      else
        var (next, events) := One(lines[0]);
        var later := next.Lines(lines[1..]);
        Reading(later.reader, events + later.events)
    } by method {
      var reader, events := this, [];
      assert lines[0..] == lines;
      for i := 0 to |lines|
        invariant Lines(lines) == Reading(reader.Lines(lines[i..]).reader, events + reader.Lines(lines[i..]).events)
      {
        assert lines[i..][0] == lines[i] && lines[i..][1..] == lines[i + 1..];
        var (next, more) := reader.One(lines[i]);
        reader, events := next, events + more;
      }
      assert events + [] == events;
      return Reading(reader, events);
    }

    function One(bytes: seq<uint8>): (Reader, seq<Event>) {
      if !begun then this.(begun := true).Next(if [0xEF, 0xBB, 0xBF] <= bytes then bytes[3..] else bytes) else Next(bytes)
    }

    function Next(bytes: seq<uint8>): (Reader, seq<Event>) {
      var line := Text.StripCarriageReturn(Utf8.DecodeAll(bytes));
      if line == "" then
        var id := coming.GetOr(id);
        (this.(data := [], held := 0, name := "", id := id, coming := None),
         if data == [] then [] else [Event(Text.Join(data, "\n"), if name == "" then "message" else name, id)])
      else
        var (field, value) := match Text.IndexOf(line, ':')
          case None => (line, "")
          case Some(i) => (line[..i], if i + 1 < |line| && line[i + 1] == ' ' then line[i + 2..] else line[i + 1..]);
        match field
        case "data" => (this.(data := data + [value], held := held + |value| + 1), [])
        case "event" => (this.(name := value), [])
        case "id" => (if '\0' in value then this else this.(coming := Some(value)), [])
        case "retry" => (match Parse.Nat(value) case Success(n) => this.(retry := Some(n)) case Failure(_) => this, [])
        case _ => (this, [])   // a comment, when it is empty
    }
  }

  const LineFeed: uint8 := 10

  const NewReader := Reader([], [], "", "", None)

  datatype Reading = Reading(reader: Reader, events: seq<Event>)

  // The lines of the text, without their ends, and what follows the last one.
  function Cut(bytes: seq<uint8>): (r: (seq<seq<uint8>>, seq<uint8>))
    ensures forall line <- r.0 :: LineFeed !in line
    ensures LineFeed !in r.1
  {
    CutFrom(bytes, 0, 0)
  } by method {
    var lines: seq<seq<uint8>> := [];
    var start := 0;
    assert [] + CutFrom(bytes, 0, 0).0 == CutFrom(bytes, 0, 0).0;
    for i := 0 to |bytes|
      invariant start <= i && LineFeed !in bytes[start..i]
      invariant Cut(bytes) == (lines + CutFrom(bytes, start, i).0, CutFrom(bytes, start, i).1)
    {
      if bytes[i] == LineFeed {
        ghost var later := CutFrom(bytes, i + 1, i + 1).0;
        assert lines + ([bytes[start..i]] + later) == (lines + [bytes[start..i]]) + later;
        lines := lines + [bytes[start..i]];
        start := i + 1;
      } else {
        assert bytes[start..i + 1] == bytes[start..i] + [bytes[i]];
      }
    }
    assert lines + [] == lines;
    return (lines, bytes[start..]);
  }

  // The line that begins at `start` has no end before `i`.
  function CutFrom(bytes: seq<uint8>, start: nat, i: nat): (r: (seq<seq<uint8>>, seq<uint8>))
    requires start <= i <= |bytes| && LineFeed !in bytes[start..i]
    ensures forall line <- r.0 :: LineFeed !in line
    ensures LineFeed !in r.1
    decreases |bytes| - i
  {
    if i == |bytes| then
      assert bytes[start..] == bytes[start..i];
      ([], bytes[start..])
    else if bytes[i] == LineFeed then
      var (lines, rest) := CutFrom(bytes, i + 1, i + 1);
      ([bytes[start..i]] + lines, rest)
    else
      assert bytes[start..i + 1] == bytes[start..i] + [bytes[i]];
      CutFrom(bytes, start, i + 1)
  }
}
