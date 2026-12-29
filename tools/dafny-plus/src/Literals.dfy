// Some habits of the C# that Dafny 4.11 writes, and what they become. A program cannot tell the difference, as values never change.
//
// - A text is built from its characters each time that the code runs. Here it becomes a field that .NET fills once:
//     Dafny.Sequence<Dafny.Rune>.UnicodeFromString("id")   becomes   Dafny.PlusTexts.L7
// - A `const` is computed at each use. Here only at the first one:
//     public static T X { get {\n return E;\n } }   becomes a class _plus_X with a field for E, and   public static T X { get { return _plus_X.Value; } }
// - a[..n] copies the whole array first, and then the part:
//     Dafny.Helpers.SeqFromArray(a).Take(n)   becomes   _PlusSequences.Start(a, n), which is in Runtime.dfy
// - The value of such a field can halt. .NET puts that into an exception of its own, so the program takes it out again before it says why it stops.
// - IsPlain(c) is a call, too long for .NET to put its body at the place of the call without being asked. It is asked for each function that
//   is one short expression.
//
// Everything else in the code stays as it is: PiecesOf. What looks like one of these inside a text or a comment is none, so the code is
// read token by token.
module ToolLiterals {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Buffers
  import Plus.Format
  import Plus.Text

  // What to look for, and how it begins.
  datatype Kind = Texts | Constants | Parts | Shorts | Tests | Halts {
    function Start(): string {
      match this
      case Texts => "Dafny.Sequence<Dafny.Rune>.UnicodeFromString(\""
      case Constants => "public static "
      case Shorts => "public static "
      case Parts => "Dafny.Helpers.SeqFromArray("
      case Tests => "[Xunit.Fact]\n"
      case Halts => "action();\n      } catch (HaltException e) {\n"
    }
  }

  // A part of the code: one of what was looked for, or what is between two of them.
  datatype Piece = Piece(text: string, isFound: bool)

  ghost function Joined(pieces: seq<Piece>): string {
    if |pieces| == 0 then "" else Joined(pieces[..|pieces| - 1]) + pieces[|pieces| - 1].text
  }

  // The code with a field for each text, and the class with the fields.
  method WithTexts(code: string) returns (r: string) {
    var pieces := PiecesOf(code, Texts);
    var out := new Buffer<char>();
    var fields := new Buffer<char>();
    var count := 0;
    for i := 0 to |pieces|
      invariant out.Valid() && fields.Valid() && fresh(out.Own()) && fresh(fields.Own()) && out.Own() !! fields.Own()
    {
      if pieces[i].isFound {
        var name := "L" + Format.Nat(count);
        out.PutAll("Dafny.PlusTexts." + name);
        fields.PutAll("    internal static readonly Dafny.ISequence<Dafny.Rune> " + name + " = " + pieces[i].text + ";\n");
        count := count + 1;
      } else {
        out.PutAll(pieces[i].text);
      }
    }
    out.PutAll("\nnamespace Dafny {\n  internal static class PlusTexts {\n");
    var all := fields.Contents();
    out.PutAll(all);
    out.PutAll("  }\n}\n");
    r := out.Contents();
  }

  // The code with a field for each constant that is more than a number or a character.
  method WithConstants(code: string) returns (r: string) { r := Changed(code, Constants, Once); }

  // The code without the first of the two copies for a[..n].
  method WithParts(code: string) returns (r: string) {
    r := Changed(code, Parts, (text: string) =>
      if |text| >= |Parts.Start() + Take| then "_PlusSequences.Start(" + text[|Parts.Start()|..|text| - |Take|] + ", " else text);
  }

  // The code with a wish at each function that is one short expression.
  method WithShorts(code: string) returns (r: string) { r := Changed(code, Shorts, (text: string) => Inline + text); }

  // The code without the marks of tests. A method with {:test} is an ordinary one here: the program does not have the library with the mark.
  method WithoutTests(code: string) returns (r: string) { r := Changed(code, Tests, (text: string) => "\n"); }

  // The code that says why a program halted also when a constant did.
  // And one that stops with a line of its own when there is no memory left, which is no HaltException.
  method WithHalts(code: string) returns (r: string) {
    r := Changed(code, Halts, (text: string) => Unpacked + Halts.Start()[|"action();"|..]);
    if |r| != |code| { r := r + Memory; }
  }

  // The message is made at the start: later there is no memory for it. 137 is what a shell says of a program that the system stopped,
  // which is what happens when it is the machine that has no memory left.
  const Memory := "\nnamespace Dafny {\n"
    + "  internal static class PlusMemory {\n"
    + "    private static byte[] said;\n"
    + "    internal static void Watch() {\n"
    + "      said = System.Text.Encoding.UTF8.GetBytes(\"[Program halted] out of memory: this program may use \"\n"
    + "        + (System.GC.GetGCMemoryInfo().TotalAvailableMemoryBytes >> 20) + \" MiB\\n\");\n"
    + "      System.AppDomain.CurrentDomain.UnhandledException += (_, e) => { if (e.ExceptionObject is System.OutOfMemoryException) { Stop(); } };\n"
    + "    }\n"
    + "    internal static void Stop() {\n"
    + "      try { using (var err = System.Console.OpenStandardError()) { err.Write(said, 0, said.Length); } } catch (System.Exception) { }\n"
    + "      System.Environment.Exit(137);\n"
    + "    }\n"
    + "  }\n"
    + "}\n"

  const Unpacked := "Dafny.PlusMemory.Watch();\n"
    + "        try { action(); }\n"
    + "        catch (OutOfMemoryException) { Dafny.PlusMemory.Stop(); }\n"
    + "        catch (TypeInitializationException e) {\n"
    + "          Exception inner = e;\n"
    + "          while (inner is TypeInitializationException && inner.InnerException != null) { inner = inner.InnerException; }\n"
    + "          System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(inner).Throw();\n"
    + "        }"

  method Changed(code: string, kind: Kind, change: string -> string) returns (r: string) {
    var pieces := PiecesOf(code, kind);
    var out := new Buffer<char>();
    for i := 0 to |pieces|
      invariant out.Valid() && fresh(out.Own())
    {
      out.PutAll(if pieces[i].isFound then change(pieces[i].text) else pieces[i].text);
    }
    r := out.Contents();
  }

  const Take := ").Take("
  const Inline := "[System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.AggressiveInlining)] "
  const Body := ") {\n      return "
  const BodyEnd := ";\n    }"
  const ShortLength: uint32 := 140
  const Getter := " { get {\n      return "
  const End := ";\n    } }"

  // `public static T X { get {`, a line with `return E;`, and `} }`. E can have several lines.
  function Once(text: string): string {
    var getter := Text.Find(text, Getter).GetOr(0);
    var name := Text.LastIndexOf(if getter <= |text| then text[..getter] else "", ' ').GetOr(0);
    if !(|Constants.Start()| <= name < getter && getter + |Getter| + |End| <= |text|) then text
    else
      var value := text[getter + |Getter|..|text| - |End|];
      if IsPlain(value) then text
      else
        var typeName, name := text[|Constants.Start()|..name], text[name + 1..getter];
        var owner := "_plus_" + (if name != "" && name[0] == '@' then name[1..] else name);   // @base, as `base` means something in C#
        "private static class " + owner + " { internal static readonly " + typeName + " Value = " + value + "; }\n"
        + "    " + text[..getter] + " { get { return " + owner + ".Value; } }"
  }

  // A number, a character or a name: nothing that takes time.
  predicate IsPlain(value: string) {
    var rest := if Text.StartsWith(value, "new BigInteger(") || Text.StartsWith(value, "new Dafny.Rune(") then value[15..] else value;
    '(' !in rest
  }

  // The code from `i` on begins with kind.Start(). The position after what was looked for; `i` when it is not that after all.
  method EndOf(kind: Kind, code: string, i: uint32) returns (end: uint32)
    requires |code| <= Most && Text.At(code, i as nat, kind.Start())
    ensures end == i || (i as nat + |kind.Start()| <= end as nat <= |code|)
  {
    var first := i + |kind.Start()| as uint32;
    match kind {
      case Texts =>
        end := AfterQuote(code, first, '"');
        end := if end as nat < |code| && code[end] == ')' then end + 1 else i;
      case Parts =>
        end := first;
        while end as nat < |code| && code[end] !in "()[] ,\"'\n"
          invariant first <= end && end as nat <= |code|
        {
          end := end + 1;
        }
        end := if Text.At(code, end as nat, Take) then end + |Take| as uint32 else i;
      case Tests => end := first;
      case Halts => end := first;
      case Shorts =>
        end := first;
        while end as nat < |code| && code[end] !in "{}=;\n"
          invariant first <= end && end as nat <= |code|
        {
          end := end + 1;
        }
        if end - first < 2 || end as nat == |code| || !Text.At(code, end as nat - 2, Body) { return i; }
        end := if end as nat - 2 + |Body| <= |code| then end - 2 + |Body| as uint32 else end;
        var last := if |code| as uint32 - end < ShortLength then |code| as uint32 else end + ShortLength;
        while end < last && code[end] != '\n' && !Text.At(code, end as nat, BodyEnd)
          invariant first <= end && last as nat <= |code|
        {
          end := AfterToken(code, end);
          if end > last { return i; }
        }
        end := if end < last && Text.At(code, end as nat, BodyEnd) then end + |BodyEnd| as uint32 else i;
      case Constants =>
        // Its line, up to where a getter would begin.
        end := first;
        while end as nat < |code| && code[end] !in "{}=;(\n"
          invariant first <= end && end as nat <= |code|
        {
          end := end + 1;
        }
        if end == first || !Text.At(code, end as nat - 1, Getter) { return i; }
        while end as nat < |code| && !Text.At(code, end as nat, End)
          invariant first <= end && end as nat <= |code|
        {
          end := AfterToken(code, end);
        }
        end := if end as nat < |code| then end + |End| as uint32 else i;
    }
  }

  method PiecesOf(code: string, kind: Kind) returns (pieces: seq<Piece>)
    ensures Joined(pieces) == code
  {
    var out := new Buffer<Piece>();
    var n := Size(code);
    var start := kind.Start();
    var done: uint32, i: uint32 := 0, 0;
    while i < n
      invariant done <= i <= n && out.Valid() && fresh(out.Own())
      invariant Joined(out.all) == code[..done]
      decreases n - i
    {
      var end := i;
      if code[i] == start[0] && Text.At(code, i as nat, start) { end := EndOf(kind, code, i); }
      if end > i {
        PutPiece(out, Piece(code[done..i], false), code, done as nat);
        PutPiece(out, Piece(code[i..end], true), code, i as nat);
        done, i := end, end;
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
