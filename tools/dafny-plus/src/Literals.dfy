// The literals of a program, made once. In the C# of Dafny, "text" builds a sequence from its characters again each time that the code runs, and
// a number of more than 32 bits is read from its digits each time. Here each of them becomes a field that .NET fills once:
//
//   Dafny.Sequence<Dafny.Rune>.UnicodeFromString("id")   becomes   Dafny.PlusTexts.L7
//
// Sequences and numbers never change, so a program cannot tell the difference. Everything else in the code stays as it is: PiecesOf. What
// looks like a literal inside another text or a comment is no literal, so the code is read token by token.
module ToolLiterals {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Buffers
  import Plus.Format
  import Plus.Text

  // A part of the code: a literal, or what is between two of them.
  datatype Piece = Piece(text: string, isLiteral: bool)

  ghost function Joined(pieces: seq<Piece>): string {
    if |pieces| == 0 then "" else Joined(pieces[..|pieces| - 1]) + pieces[|pieces| - 1].text
  }

  // The code with a field for each text and each long number, and the classes with the fields.
  method WithFields(code: string) returns (r: string) {
    var texts, textFields := Named(code, "Dafny.Sequence<Dafny.Rune>.UnicodeFromString(\"", "Dafny.PlusTexts.L");
    var all, numberFields := Named(texts, "BigInteger.Parse(\"", "Dafny.PlusNumbers.L");
    return all + Class("PlusTexts", "Dafny.ISequence<Dafny.Rune>", textFields) + Class("PlusNumbers", "System.Numerics.BigInteger", numberFields);
  }

  function Class(name: string, ofType: string, literals: seq<string>): string {
    var fields := seq(|literals|, i requires 0 <= i < |literals| =>
      "    internal static readonly " + ofType + " L" + Format.Nat(i) + " = " + literals[i] + ";\n");
    "\nnamespace Dafny {\n  internal static class " + name + " {\n" + Text.Join(fields, "") + "  }\n}\n"
  }

  // The code with `name` and a number for each literal that begins with `start`, and these literals.
  method Named(code: string, start: string, name: string) returns (r: string, literals: seq<string>)
    requires |start| > 0
  {
    var pieces := PiecesOf(code, start);
    var out := new Buffer<char>();
    literals := [];
    for i := 0 to |pieces|
      invariant out.Valid() && fresh(out.Own())
    {
      if pieces[i].isLiteral {
        out.PutAll(name + Format.Nat(|literals|));
        literals := literals + [pieces[i].text];
      } else {
        out.PutAll(pieces[i].text);
      }
    }
    r := out.Contents();
  }

  method PiecesOf(code: string, start: string) returns (pieces: seq<Piece>)
    requires |start| > 0
    ensures Joined(pieces) == code
  {
    var out := new Buffer<Piece>();
    var n := Size(code);
    var done: uint32, i: uint32 := 0, 0;
    while i < n
      invariant done <= i <= n && out.Valid() && fresh(out.Own())
      invariant Joined(out.all) == code[..done]
      decreases n - i
    {
      if code[i] == start[0] && Text.At(code, i as nat, start) {
        var end := AfterQuote(code, i + |start| as uint32, '"');
        if end < n && code[end] == ')' {
          PutPiece(out, Piece(code[done..i], false), code, done as nat);
          PutPiece(out, Piece(code[i..end + 1], true), code, i as nat);
          done := end + 1;
        }
        i := if end < n && code[end] == ')' then end + 1 else end;
      } else {
        i := AfterToken(code, i);
      }
    }
    PutPiece(out, Piece(code[done..], false), code, done as nat);
    pieces := out.Contents();
    assert code[..|code|] == code;
  }

  method PutPiece(out: Buffer<Piece>, piece: Piece, code: string, done: nat)
    requires out.Valid() && done + |piece.text| <= |code| && piece.text == code[done..done + |piece.text|]
    requires Joined(out.all) == code[..done]
    modifies out.Own()
    ensures out.Valid() && fresh(out.Own() - old(out.Own())) && Joined(out.all) == code[..done + |piece.text|]
  {
    out.Put(piece);
    assert out.all[..|out.all| - 1] == old(out.all);
    assert code[..done] + piece.text == code[..done + |piece.text|];
  }

  // The position after the text, character or comment that begins at `i`, or after the character there when it is none of these.
  method AfterToken(code: string, i: uint32) returns (end: uint32)
    requires i as nat < |code| <= Most
    ensures i < end && end as nat <= |code|
  {
    var c := code[i];
    var next := if i as nat + 1 < |code| then code[i + 1] else ' ';
    if c == '"' || c == '\'' {
      end := AfterQuote(code, i + 1, c);
    } else if c == '@' && next == '"' {
      // Until a quote that is not followed by another one.
      end := i + 2;
      while end as nat < |code| && (code[end] != '"' || (end as nat + 1 < |code| && code[end + 1] == '"'))
        invariant i < end && end as nat <= |code|
        decreases |code| - end as nat
      {
        end := if code[end] == '"' then end + 2 else end + 1;
      }
      if end as nat < |code| { end := end + 1; }
    } else if c == '/' && next == '/' {
      end := i + 2;
      while end as nat < |code| && code[end] != '\n'
        invariant i < end && end as nat <= |code|
      {
        end := end + 1;
      }
    } else if c == '/' && next == '*' {
      end := i + 2;
      while end as nat < |code| && !(code[end] == '/' && code[end - 1] == '*' && end - i > 2)
        invariant i + 2 <= end && end as nat <= |code|
      {
        end := end + 1;
      }
      if end as nat < |code| { end := end + 1; }
    } else {
      end := i + 1;
    }
  }

  // The position after the quote that ends the text around `i`; |code| if there is none.
  method AfterQuote(code: string, i: uint32, quote: char) returns (end: uint32)
    requires i as nat <= |code| <= Most
    ensures i <= end && end as nat <= |code|
  {
    end := i;
    while end as nat < |code| && code[end] != quote
      invariant i <= end && end as nat <= |code|
      decreases |code| - end as nat
    {
      end := if code[end] == '\\' && end as nat + 1 < |code| then end + 2 else end + 1;
    }
    if end as nat < |code| { end := end + 1; }
  }
}
