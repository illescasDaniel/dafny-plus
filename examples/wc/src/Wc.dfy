// wc: counts lines, words and bytes, like the Unix tool.
//   wc < file            counts standard input
//   wc FILE...           counts each file, then a total when there are several
// Exit code 0, or 1 when a file could not be read or is not UTF-8.
module Wc {
  import Plus.Console
  import Plus.Env
  import Plus.Files
  import Plus.Text
  import Plus.Utf8
  import Std.Strings
  import opened Std.Wrappers
  import opened Std.BoundedInts

  datatype Counts = Counts(lines: nat, words: nat, bytes: nat)
  {
    function Plus(other: Counts): Counts {
      Counts(lines + other.lines, words + other.words, bytes + other.bytes)
    }

    function ToText(): string {
      Strings.OfNat(lines) + " " + Strings.OfNat(words) + " " + Strings.OfNat(bytes)
    }
  }

  // The pure core: a line ends with "\n", a word is a run of non-whitespace characters.
  function Count(text: string): (counts: Counts)
    ensures counts.words <= |text| && counts.lines <= |text| <= counts.bytes
  {
    WordsFitInText(text);
    Counts(Text.Count(text, '\n'), Text.CountWords(text), Utf8.Length(text))
  }

  // Every word has at least one character and words do not overlap.
  lemma WordsFitInText(text: string)
    ensures |Text.Words(text)| <= |text|
  {
    var pieces := Text.SplitBy(text, Text.IsWhitespace);
    PiecesFitInText(text);
    NonEmptyIsBoundedByLength(pieces);
  }

  function TotalLength(pieces: seq<string>): nat {
    if |pieces| == 0 then 0 else |pieces[0]| + TotalLength(pieces[1..])
  }

  lemma PiecesFitInText(text: string)
    ensures TotalLength(Text.SplitBy(text, Text.IsWhitespace)) <= |text|
  {
    if |text| > 0 {
      PiecesFitInText(text[1..]);
      var rest := Text.SplitBy(text[1..], Text.IsWhitespace);
      if !Text.IsWhitespace(text[0]) {
        var pieces := [[text[0]] + rest[0]] + rest[1..];
        assert pieces[1..] == rest[1..];
      } else {
        assert ([""] + rest)[1..] == rest;
      }
    }
  }

  lemma NonEmptyIsBoundedByLength(pieces: seq<string>)
    ensures |Text.NonEmpty(pieces)| <= TotalLength(pieces)
  {
    if |pieces| > 0 {
      NonEmptyIsBoundedByLength(pieces[1..]);
    }
  }

  datatype Problem = Unreadable(detail: string) | NotUtf8(offset: nat)

  function Describe(problem: Problem): string {
    match problem
    case Unreadable(detail) => detail
    case NotUtf8(offset) => "not UTF-8 text (byte " + Strings.OfNat(offset) + ")"
  }

  function CountBytes(bytes: seq<uint8>): Result<Counts, Problem> {
    match Utf8.Decode(bytes)
    case Success(text) => Success(Count(text))
    case Failure(error) => Failure(NotUtf8(error.offset))
  }

  function DescribeFileError(error: Files.Error): string {
    match error
    case NotFound(_) => "no such file or directory"
    case PermissionDenied(_) => "permission denied"
    case IsADirectory(_) => "is a directory"
    case Other(_, message) => message
    case _ => "cannot be read"
  }

  method CountFile(path: string) returns (r: Result<Counts, Problem>) {
    var bytes := Files.ReadBytes(path);
    if bytes.Failure? {
      return Failure(Unreadable(DescribeFileError(bytes.error)));
    }
    return CountBytes(bytes.value);
  }

  method CountInput() returns (r: Result<Counts, Problem>) {
    var bytes := Console.ReadAllBytes();
    if bytes.Failure? {
      return Failure(Unreadable("standard input cannot be read"));
    }
    return CountBytes(bytes.value);
  }

  method Main() {
    var files := Env.Args();
    var failed := false;
    if |files| == 0 {
      var counts := CountInput();
      match counts {
        case Success(c) =>
          var _ := Console.WriteLine(c.ToText());
        case Failure(problem) =>
          var _ := Console.WriteErrorLine("wc: " + Describe(problem));
          failed := true;
      }
    } else {
      var total := Counts(0, 0, 0);
      for i := 0 to |files| {
        var counts := CountFile(files[i]);
        match counts {
          case Success(c) =>
            total := total.Plus(c);
            var _ := Console.WriteLine(c.ToText() + " " + files[i]);
          case Failure(problem) =>
            var _ := Console.WriteErrorLine("wc: " + files[i] + ": " + Describe(problem));
            failed := true;
        }
      }
      if |files| > 1 {
        var _ := Console.WriteLine(total.ToText() + " total");
      }
    }
    if failed {
      Env.Exit(1);
    }
  }
}
