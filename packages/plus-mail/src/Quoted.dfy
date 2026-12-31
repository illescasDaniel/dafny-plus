// Plus.Quoted: text in lines of at most 76 plain characters, as "quoted-printable" (RFC 2045): "Olá = hi" is "Ol=C3=A1 =3D hi". Most of a text can still be read by
// people, and mail programs like it better than Base64. For what is no text, Base64 is shorter.
module Plus.Quoted {
  import opened Std.BoundedInts
  import opened Buffers
  import Utf8

  // One line for each line of the text, or more, that end in "=" then. No line begins with "." or "-", so none can be the end of a message or of a part of it.
  function Lines(text: string): (lines: seq<string>)
    ensures |lines| > 0 && forall line <- lines :: IsLine(line)
  {
    LinesAreLines(Utf8.Encode(text), 0, "");
    From(Utf8.Encode(text), 0, "")
  } by method {
    var bytes := Utf8.Encode(text);
    var n := Size(bytes);
    var out := new Buffer<string>();
    var line := new Buffer<char>();
    var i: uint32, column: uint32 := 0, 0;
    while i < n
      invariant i <= n && column as nat == |line.all| <= Width
      invariant out.Valid() && line.Valid() && fresh(out.Own()) && fresh(line.Own()) && out.Own() !! line.Own()
      invariant out.all + From(bytes, i as nat, line.all) == From(bytes, 0, "")
      decreases n - i, |line.all|
    {
      if bytes[i] == 10 || (bytes[i] == 13 && i + 1 < n && bytes[i + 1] == 10) {
        var whole := line.Contents();
        out.Put(whole);
        line := new Buffer<char>(); column := 0;
        i := if bytes[i] == 10 then i + 1 else i + 2;
      } else {
        var token := Token(bytes, i as nat, column == 0);
        if column + |token| as uint32 > Width as uint32 {
          line.Put('=');
          var whole := line.Contents();
          out.Put(whole);
          line := new Buffer<char>(); column := 0;
        } else {
          line.PutAll(token);
          i, column := i + 1, column + |token| as uint32;
        }
      }
    }
    var last := line.Contents();
    out.Put(last);
    lines := out.Contents();
    LinesAreLines(bytes, 0, "");
  }

  const Width := 75

  predicate IsPlain(c: char) { ' ' <= c <= '~' }

  predicate IsLine(line: string) {
    && |line| <= 76
    && (forall c <- line :: IsPlain(c))
    && (line != "" ==> line[0] != '.' && line[0] != '-')
  }

  // What a program that gets the lines makes of them (RFC 2045, 6.7): the text, with a line feed at the end of each line.
  ghost function Read(lines: seq<string>): seq<uint8> {
    if lines == [] then []
    else if lines[0] != "" && lines[0][|lines[0]| - 1] == '=' then ReadLine(lines[0][..|lines[0]| - 1]) + Read(lines[1..])
    else ReadLine(lines[0]) + (if |lines| == 1 then [] else [10]) + Read(lines[1..])
  }

  // "=" and two digits are a byte.
  ghost function ReadLine(line: string): seq<uint8> {
    if line == "" then []
    else if line[0] == '=' && |line| >= 3 then [ValueOf(line[1]) * 16 + ValueOf(line[2])] + ReadLine(line[3..])
    else [CodeOf(line[0])] + ReadLine(line[1..])
  }

  ghost function ValueOf(digit: char): (r: uint8)
    ensures r < 16
  { if '0' <= digit <= '9' then digit as uint8 - 48 else if 'A' <= digit <= 'F' then digit as uint8 - 55 else 0 }

  ghost function CodeOf(c: char): uint8 { if c < '\U{80}' then c as uint8 else 0 }

  // The bytes from i on, with the line ends of Windows as line feeds.
  ghost function WithLineFeeds(bytes: seq<uint8>, i: nat): seq<uint8>
    requires i <= |bytes|
    decreases |bytes| - i
  {
    if i == |bytes| then []
    else if EndsAt(bytes, i) then [10] + WithLineFeeds(bytes, if bytes[i] == 10 then i + 1 else i + 2)
    else [bytes[i]] + WithLineFeeds(bytes, i + 1)
  }

  // Whoever reads the lines gets the text.
  lemma ReadsTheText(text: string)
    ensures Read(Lines(text)) == WithLineFeeds(Utf8.Encode(text), 0)
  { ReadsTheRest(Utf8.Encode(text), 0, ""); }

  // ---------------------------------------------------------------- how

  predicate EndsAt(bytes: seq<uint8>, i: nat)
    requires i < |bytes|
  { bytes[i] == 10 || (bytes[i] == 13 && i + 1 < |bytes| && bytes[i + 1] == 10) }

  // The bytes from i on, when `line` is what the current line has already.
  function From(bytes: seq<uint8>, i: nat, line: string): seq<string>
    requires i <= |bytes|
    decreases |bytes| - i, |line|
  {
    if i == |bytes| then [line]
    else if EndsAt(bytes, i) then [line] + From(bytes, if bytes[i] == 10 then i + 1 else i + 2, "")
    else
      var token := Token(bytes, i, |line| == 0);
      if |line| + |token| > Width then [line + "="] + From(bytes, i, "") else From(bytes, i + 1, line + token)
  }

  function Token(bytes: seq<uint8>, i: nat, isFirst: bool): (r: string)
    requires i < |bytes|
    ensures 1 <= |r| <= 3 && (forall c <- r :: IsPlain(c)) && (isFirst ==> r[0] != '.' && r[0] != '-')
    ensures IsTokenOf(r, bytes[i])
  {
    var b := bytes[i];
    if 33 <= b <= 126 && b != 61 && !(isFirst && (b == 46 || b == 45)) then [b as char]
    // A space at the end of a line gets lost on the way.
    else if b == 32 && i + 1 < |bytes| && bytes[i + 1] != 10 && bytes[i + 1] != 13 then " "
    else ['=', Digit(b / 16), Digit(b % 16)]
  }

  ghost predicate IsTokenOf(token: string, b: uint8) {
    (b < 128 && b != 61 && token == [b as char]) || token == ['=', Digit(b / 16), Digit(b % 16)]
  }

  function Digit(value: uint8): (r: char)
    requires value < 16
    ensures IsPlain(r) && r != '=' && ValueOf(r) == value
  { if value < 10 then (value + 48) as char else (value + 55) as char }

  lemma LinesAreLines(bytes: seq<uint8>, i: nat, line: string)
    requires i <= |bytes| && IsLine(line) && |line| <= Width
    ensures From(bytes, i, line) != [] && forall l <- From(bytes, i, line) :: IsLine(l)
    decreases |bytes| - i, |line|
  {
    if i < |bytes| && !EndsAt(bytes, i) {
      var token := Token(bytes, i, |line| == 0);
      if |line| + |token| > Width { assert IsLine(line + "="); } else { assert IsLine(line + token); }
    }
  }

  // A line of whole tokens.
  ghost predicate IsWhole(line: string) {
    line == "" || (if line[0] == '=' then |line| >= 3 && line[1] != '=' && line[2] != '=' && IsWhole(line[3..]) else IsWhole(line[1..]))
  }

  lemma OneMore(line: string, token: string, b: uint8)
    requires IsWhole(line) && IsTokenOf(token, b)
    ensures IsWhole(line + token) && ReadLine(line + token) == ReadLine(line) + [b]
  {
    if line == "" {
      assert line + token == token;
      assert token[|token|..] == "";
    } else {
      var n := if line[0] == '=' then 3 else 1;
      assert (line + token)[n..] == line[n..] + token;
      OneMore(line[n..], token, b);
    }
  }

  lemma NoEqualSignAtTheEnd(line: string)
    requires IsWhole(line) && line != ""
    ensures line[|line| - 1] != '='
  {
    var n := if line[0] == '=' then 3 else 1;
    if |line| > n { NoEqualSignAtTheEnd(line[n..]); }
  }

  lemma ReadsTheRest(bytes: seq<uint8>, i: nat, line: string)
    requires i <= |bytes| && IsWhole(line)
    ensures Read(From(bytes, i, line)) == ReadLine(line) + WithLineFeeds(bytes, i)
    decreases |bytes| - i, |line|
  {
    if line != "" { NoEqualSignAtTheEnd(line); }
    if i == |bytes| {
      assert [line][1..] == [];
    } else if EndsAt(bytes, i) {
      var next := if bytes[i] == 10 then i + 1 else i + 2;
      var rest := From(bytes, next, "");
      NotEmpty(bytes, next, "");
      ReadsTheRest(bytes, next, "");
      assert ([line] + rest)[1..] == rest;
    } else {
      var token := Token(bytes, i, |line| == 0);
      if |line| + |token| > Width {
        var rest := From(bytes, i, "");
        ReadsTheRest(bytes, i, "");
        assert ([line + "="] + rest)[1..] == rest;
        assert (line + "=")[..|line|] == line;
      } else {
        OneMore(line, token, bytes[i]);
        ReadsTheRest(bytes, i + 1, line + token);
      }
    }
  }

  lemma NotEmpty(bytes: seq<uint8>, i: nat, line: string)
    requires i <= |bytes|
    ensures From(bytes, i, line) != []
    decreases |bytes| - i, |line|
  { }
}
