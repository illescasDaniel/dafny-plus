// Conversions shared by the *Externs.cs files of plus-sys. Not an extern itself.
//
// Inside `namespace Plus`, the names Console, Path, Text, Files, Env and Clock denote the
// namespaces Dafny generates for our modules, so .NET types are always written with `System.`.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;

  internal static class Interop {
    public static readonly System.Text.Encoding LenientUtf8 = new System.Text.UTF8Encoding(false, false);
    public static readonly System.Text.Encoding StrictUtf8 = new System.Text.UTF8Encoding(false, true);

    // Text of .NET has 16 bits for each unit, and two units for the characters beyond U+FFFF; a character of Dafny is always whole. Both ways go
    // over an array: one character at a time through the interfaces of a sequence takes ten times as long.
    public static DString ToDafny(string s) {
      if (string.IsNullOrEmpty(s)) { return Dafny.Sequence<Dafny.Rune>.Empty; }
      var runes = new Dafny.Rune[s.Length];
      int count = 0;
      for (int i = 0; i < s.Length; i++) {
        char c = s[i];
        // Half a pair cannot be a character: ConvertToUtf32 throws.
        runes[count++] = new Dafny.Rune(char.IsSurrogate(c) ? char.ConvertToUtf32(s, i++) : c);
      }
      if (count < runes.Length) { System.Array.Resize(ref runes, count); }
      return Dafny.Sequence<Dafny.Rune>.FromArray(runes);
    }

    public static string ToNet(DString s) {
      var runes = s.CloneAsArray();
      int length = runes.Length;
      foreach (var rune in runes) { if (rune.Value > 0xFFFF) { length++; } }
      return string.Create(length, runes, static (units, runes) => {
        int i = 0;
        foreach (var rune in runes) { i = Put(units, i, rune.Value); }
      });
    }

    // Writes the text, and '\n' when it is a line, piece by piece: it makes no string for it.
    public static void WriteTo(System.IO.TextWriter writer, DString s, bool isLine = false) {
      var runes = s.CloneAsArray();
      var units = System.Buffers.ArrayPool<char>.Shared.Rent(System.Math.Min(2 * runes.Length, 4096) + 3);
      int count = 0;
      foreach (var rune in runes) {
        if (count + 3 > units.Length) { writer.Write(units, 0, count); count = 0; }
        count = Put(units, count, rune.Value);
      }
      if (isLine) { units[count++] = '\n'; }   // together with the text: a terminal gets everything at once
      writer.Write(units, 0, count);
      System.Buffers.ArrayPool<char>.Shared.Return(units);
    }

    // Puts this character at `i`; the position after it.
    private static int Put(System.Span<char> units, int i, int value) {
      if (value > 0xFFFF) {
        units[i++] = (char)(0xD7C0 + (value >> 10));
        units[i++] = (char)(0xDC00 + (value & 0x3FF));
      } else {
        units[i++] = (char)value;
      }
      return i;
    }

    public static Dafny.ISequence<byte> ToDafny(byte[] bytes) {
      return Dafny.Sequence<byte>.FromArray(bytes);
    }

    public static Dafny.ISequence<byte> ToDafny(byte[] bytes, int offset, int count) {
      var copy = new byte[count];
      System.Array.Copy(bytes, offset, copy, 0, count);
      return Dafny.Sequence<byte>.FromArray(copy);
    }
  }
}
