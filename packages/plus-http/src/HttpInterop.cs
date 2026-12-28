// Conversions shared by the *Externs.cs files of plus-http. Not an extern itself.
//
// Inside `namespace Plus.Http`, the names Message, Router, Client and Server denote the namespaces
// Dafny generates for our modules, so .NET types are always written with `System.` in full.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;

  internal static class HttpInterop {
    // As in Interop.cs of plus-sys, which this package does not need otherwise.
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
        foreach (var rune in runes) {
          int value = rune.Value;
          if (value > 0xFFFF) {
            units[i++] = (char)(0xD7C0 + (value >> 10));
            units[i++] = (char)(0xDC00 + (value & 0x3FF));
          } else {
            units[i++] = (char)value;
          }
        }
      });
    }

    public static DHeader Header(string name, string value) {
      return _System.Tuple2<DString, DString>.create(ToDafny(name), ToDafny(value));
    }

    public static Dafny.ISequence<DHeader> Headers(System.Collections.Generic.List<DHeader> headers) {
      return Dafny.Sequence<DHeader>.FromArray(headers.ToArray());
    }
  }
}
