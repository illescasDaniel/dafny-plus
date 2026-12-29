// wc: counts lines, words and bytes, like the Unix tool.
//   wc < file            counts standard input
//   wc FILE...           counts each file, then a total when there are several
// Exit code 0, or 1 when a file could not be read or is not UTF-8.
module Wc {
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Text
  import Plus.Utf8
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Counts = Counts(lines: nat, words: nat, bytes: nat)
  {
    function With(other: Counts): Counts {
      Counts(lines + other.lines, words + other.words, bytes + other.bytes)
    }

    function ToText(): string {
      Format.Nat(lines) + " " + Format.Nat(words) + " " + Format.Nat(bytes)
    }
  }

  // The meaning of the counts: a line ends with "\n", a word is a run of non-whitespace characters.
  opaque function Count(text: string): Counts {
    Counts(Text.Count(text, '\n'), Text.CountWords(text), Utf8.Length(text))
  }

  // ---------------------------------------------------------------- in pieces
  // A file can be larger than the memory, so it is read and counted piece by piece. JoinedCounts says that this is the count of the whole.

  predicate StartsWord(text: string) { text != "" && !Text.IsWhitespace(text[0]) }
  predicate EndsInWord(text: string) { text != "" && !Text.IsWhitespace(text[|text| - 1]) }

  // The counts of a text of which `counts` are for the first part and `piece` is the rest. A word on both sides is one word.
  function Joined(counts: Counts, inWord: bool, piece: string): Counts {
    var more := Count(piece);
    var both := if inWord && StartsWord(piece) && more.words > 0 then 1 else 0;
    counts.With(more.(words := more.words - both))
  }

  lemma JoinedCounts(a: string, b: string)
    ensures Joined(Count(a), EndsInWord(a), b) == Count(a + b)
  {
    hide *;
    reveal Count, Joined, Counts.With;
    LinesAdd(a, b);
    WordsAdd(a, b);
    BytesAdd(a, b);
  }

  lemma LinesAdd(a: string, b: string)
    ensures Text.Count(a + b, '\n') == Text.Count(a, '\n') + Text.Count(b, '\n')
  {
    if b == "" {
      assert a + b == a;
    } else {
      assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1];
      LinesAdd(a, b[..|b| - 1]);
    }
  }

  lemma BytesAdd(a: string, b: string)
    ensures Utf8.Length(a + b) == Utf8.Length(a) + Utf8.Length(b)
  {
    if a == "" {
      assert a + b == b;
    } else {
      assert (a + b)[1..] == a[1..] + b;
      BytesAdd(a[1..], b);
    }
  }

  lemma WordsAdd(a: string, b: string)
    ensures StartsWord(b) ==> Text.CountWords(b) > 0
    ensures Text.CountWords(a + b) == Text.CountWords(a) + Text.CountWords(b) - (if EndsInWord(a) && StartsWord(b) then 1 else 0)
  {
    if StartsWord(b) { FirstWord(b); }
    if a == "" {
      assert a + b == b;
      NoWords();
    } else {
      assert (a + b)[1..] == a[1..] + b;
      WordsAdd(a[1..], b);
      FirstWord(a);
      FirstWord(a + b);
    }
  }

  lemma NoWords()
    ensures Text.CountWords("") == 0
  {
    assert Text.SplitBy("", Text.IsWhitespace) == [""];
    assert Text.NonEmpty([""]) == Text.NonEmpty([""][1..]) == [];
  }

  // A character begins a word when it is in one and the next one is not.
  lemma FirstWord(text: string)
    requires text != ""
    ensures Text.CountWords(text) == Text.CountWords(text[1..]) + (if StartsWord(text) && !StartsWord(text[1..]) then 1 else 0)
  {
    assert text[0..] == text;
    Text.WordsStep(text, 0);
  }

  // Where to cut: a character at the end may need bytes that are still to come.
  function WholeCharacters(bytes: seq<uint8>): (n: nat)
    ensures n <= |bytes| <= n + 3
  {
    var n := |bytes|;
    if n >= 1 && bytes[n - 1] >= 0xC0 then n - 1
    else if n >= 2 && bytes[n - 2] >= 0xE0 && Utf8.IsContinuation(bytes[n - 1]) then n - 2
    else if n >= 3 && bytes[n - 3] >= 0xF0 && Utf8.IsContinuation(bytes[n - 1]) && Utf8.IsContinuation(bytes[n - 2]) then n - 3
    else n
  }

  // What was counted so far.
  class Counter {
    var counts: Counts
    var inWord: bool
    var rest: seq<uint8>          // the beginning of a character
    ghost var text: string        // what the bytes before it say

    ghost predicate Valid() reads this { counts == Count(text) && inWord == EndsInWord(text) }

    constructor ()
      ensures Valid() && text == ""
    {
      counts, inWord, rest, text := Counts(0, 0, 0), false, [], "";
      reveal Count;
      NoWords();
    }

    // More of the bytes, or none at the end. Fails with the place of the first byte that is not UTF-8.
    method Add(bytes: seq<uint8>) returns (r: Result<(), nat>)
      requires Valid()
      modifies this
      ensures r.Success? ==> Valid()
      ensures r.Success? && bytes == [] ==> rest == []
    {
      var all := if rest == [] then bytes else rest + bytes;
      var cut := if bytes == [] then |all| else WholeCharacters(all);
      hide *;
      reveal Valid;
      var decoded := Utf8.Decode(if cut == |all| then all else all[..cut]);
      match decoded
      case Failure(error) => return Failure(counts.bytes + error.offset);
      case Success(piece) =>
        JoinedCounts(text, piece);
        counts := Joined(counts, inWord, piece);
        inWord := if piece == "" then inWord else EndsInWord(piece);
        assert inWord == EndsInWord(text + piece) by { reveal EndsInWord; }
        text := text + piece;
        rest := all[cut..];
        return Success(());
    }
  }

  // ---------------------------------------------------------------- shell

  function NotUtf8(offset: nat): string { "not UTF-8 text (byte " + Format.Nat(offset) + ")" }

  function DescribeFileError(error: Files.Error): string {
    match error
    case NotFound(_) => "no such file or directory"
    case PermissionDenied(_) => "permission denied"
    case IsADirectory(_) => "is a directory"
    case Other(_, message) => message
    case _ => "cannot be read"
  }

  method CountFile(path: string) returns (r: Result<Counts, string>)
    decreases *
  {
    var file := Files.OpenBytes(path);
    if file.Failure? { return Failure(DescribeFileError(file.error)); }
    var counter := new Counter();
    while true
      invariant counter.Valid() && fresh(counter)
      decreases *
    {
      var bytes := file.value.Read();
      if bytes.Failure? { r := Failure(DescribeFileError(bytes.error)); break; }
      var added := counter.Add(bytes.value);
      if added.Failure? { r := Failure(NotUtf8(added.error)); break; }
      if bytes.value == [] { r := Success(counter.counts); break; }
    }
    var _ := file.value.Close();
  }

  method CountInput() returns (r: Result<Counts, string>)
    decreases *
  {
    var counter := new Counter();
    while true
      invariant counter.Valid() && fresh(counter)
      decreases *
    {
      var bytes := Console.ReadBytes(65536);
      if bytes.Failure? { return Failure("standard input cannot be read"); }
      var added := counter.Add(bytes.value);
      if added.Failure? { return Failure(NotUtf8(added.error)); }
      if bytes.value == [] { return Success(counter.counts); }
    }
  }

  method Main()
    decreases *
  {
    var files := Env.Args();
    if files == ["--help"] || files == ["-h"] {
      var _ := Console.WriteLine("usage: wc [FILE...]\nCounts lines, words and bytes, of standard input when there is no file.");
      return;
    }
    if files == [] {
      var counts := CountInput();
      match counts
      case Success(c) => var _ := Console.WriteLine(c.ToText());
      case Failure(problem) =>
        var _ := Console.WriteErrorLine("wc: " + problem);
        Env.Exit(1);
      return;
    }
    var total, failed := Counts(0, 0, 0), false;
    for i := 0 to |files| {
      var counts := CountFile(files[i]);
      match counts {
        case Success(c) =>
          total := total.With(c);
          var _ := Console.WriteLine(c.ToText() + " " + files[i]);
        case Failure(problem) =>
          var _ := Console.WriteErrorLine("wc: " + files[i] + ": " + problem);
          failed := true;
      }
    }
    if |files| > 1 {
      var _ := Console.WriteLine(total.ToText() + " total");
    }
    if failed { Env.Exit(1); }
  }
}
