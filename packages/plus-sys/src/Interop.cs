// Conversions shared by the *Externs.cs files of plus-sys. Not an extern itself.
//
// Inside `namespace Plus`, the names Console, Path, Text, Files, Env and Clock denote the
// namespaces Dafny generates for our modules, so .NET types are always written with `System.`.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;

  internal static class Interop {
    public static readonly System.Text.Encoding LenientUtf8 = new System.Text.UTF8Encoding(false, false);
    public static System.ReadOnlySpan<byte> Mark => new byte[] { 0xEF, 0xBB, 0xBF };   // the byte order mark

    // The array becomes a sequence without a copy: nobody else has it, and nobody changes it any more.
    public static Dafny.ISequence<T> Own<T>(T[] values) {
      return new Dafny.ArraySequence<T>(System.Runtime.InteropServices.ImmutableCollectionsMarshal.AsImmutableArray(values));
    }

    // The elements, only to look at: this may be the array of the sequence itself.
    public static T[] Read<T>(Dafny.ISequence<T> s) {
      return s is Dafny.Sequence<T> all ? System.Runtime.InteropServices.ImmutableCollectionsMarshal.AsArray(all.ImmutableElements)
                                        : s.CloneAsArray();
    }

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
      return Own(runes);
    }

    // UTF-8 as a text. What is not UTF-8 becomes U+FFFD, as with LenientUtf8.
    public static DString ToText(System.ReadOnlySpan<byte> bytes) {
      var runes = new Dafny.Rune[bytes.Length];
      var numbers = System.Runtime.InteropServices.MemoryMarshal.Cast<Dafny.Rune, uint>(runes);
      int count = 0;
      for (int i = 0; i < bytes.Length; ) {
        if (i + 16 <= bytes.Length) {
          var sixteen = System.Runtime.Intrinsics.Vector128.Create(bytes.Slice(i, 16));
          if (System.Runtime.Intrinsics.Vector128.LessThanAll(sixteen, System.Runtime.Intrinsics.Vector128.Create((byte)0x80))) {
            var (low, high) = System.Runtime.Intrinsics.Vector128.Widen(sixteen);
            var (a, b) = System.Runtime.Intrinsics.Vector128.Widen(low);
            var (c, d) = System.Runtime.Intrinsics.Vector128.Widen(high);
            var to = numbers.Slice(count, 16);
            System.Runtime.Intrinsics.Vector128.CopyTo(a, to);
            System.Runtime.Intrinsics.Vector128.CopyTo(b, to.Slice(4));
            System.Runtime.Intrinsics.Vector128.CopyTo(c, to.Slice(8));
            System.Runtime.Intrinsics.Vector128.CopyTo(d, to.Slice(12));
            i += 16;
            count += 16;
            continue;
          }
        }
        if (bytes[i] < 0x80) {
          numbers[count++] = bytes[i++];
        } else {
          System.Text.Rune.DecodeFromUtf8(bytes.Slice(i), out var rune, out int used);
          numbers[count++] = (uint)rune.Value;
          i += used;
        }
      }
      if (count < runes.Length) { System.Array.Resize(ref runes, count); }
      return Own(runes);
    }

    // The same, but what is not UTF-8 is an error: DecoderFallbackException.
    public static DString ToTextStrictly(System.ReadOnlySpan<byte> bytes) {
      if (!System.Text.Unicode.Utf8.IsValid(bytes)) { throw new System.Text.DecoderFallbackException(); }
      return ToText(bytes);
    }

    public static string ToNet(DString s) {
      var runes = Read(s);
      int length = runes.Length;
      foreach (var rune in runes) { if (rune.Value > 0xFFFF) { length++; } }
      return string.Create(length, runes, static (units, runes) => {
        int i = 0;
        foreach (var rune in runes) { i = Put(units, i, rune.Value); }
      });
    }

    // Characters as UTF-8, as many of them as fit; the number of bytes. The buffer has room for four characters at least.
    public static int Encode(System.ReadOnlySpan<uint> text, System.Span<byte> bytes, out int read) {
      int i = 0, count = 0;
      while (i < text.Length && bytes.Length - count >= 16) {
        if (text.Length - i >= 16) {
          var a = System.Runtime.Intrinsics.Vector128.Create(text.Slice(i, 4));
          var b = System.Runtime.Intrinsics.Vector128.Create(text.Slice(i + 4, 4));
          var c = System.Runtime.Intrinsics.Vector128.Create(text.Slice(i + 8, 4));
          var d = System.Runtime.Intrinsics.Vector128.Create(text.Slice(i + 12, 4));
          if (System.Runtime.Intrinsics.Vector128.LessThanAll(a | b | c | d, System.Runtime.Intrinsics.Vector128.Create(0x80u))) {
            var sixteen = System.Runtime.Intrinsics.Vector128.Narrow(
              System.Runtime.Intrinsics.Vector128.Narrow(a, b), System.Runtime.Intrinsics.Vector128.Narrow(c, d));
            System.Runtime.Intrinsics.Vector128.CopyTo(sixteen, bytes.Slice(count));
            i += 16;
            count += 16;
            continue;
          }
        }
        // Up to the next chance for sixteen at once.
        int end = System.Math.Min(text.Length, i + 4);
        for (; i < end; i++) {
          uint value = text[i];
          if (value < 0x80) {
            bytes[count++] = (byte)value;
          } else {
            count += new System.Text.Rune(value).EncodeToUtf8(bytes.Slice(count));
          }
        }
      }
      read = i;
      return count;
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

    public static Dafny.ISequence<byte> ToDafny(byte[] bytes, int offset, int count) {
      return Own(new System.ReadOnlySpan<byte>(bytes, offset, count).ToArray());
    }
  }
}
