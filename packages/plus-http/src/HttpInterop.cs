// Conversions shared by the *Externs.cs files of plus-http. Not an extern itself.
//
// Inside `namespace Plus.Http`, the names Message, Router, Client and Server denote the namespaces
// Dafny generates for our modules, so .NET types are always written with `System.` in full.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;

  internal static class HttpInterop {
    // All of this is as in Interop.cs of plus-sys, which this package does not need otherwise.

    // The array becomes a sequence without a copy: nobody else has it, and nobody changes it any more.
    public static Dafny.ISequence<T> Own<T>(T[] values) {
      return new Dafny.ArraySequence<T>(System.Runtime.InteropServices.ImmutableCollectionsMarshal.AsImmutableArray(values));
    }

    // The elements, only to look at: this may be the array of the sequence itself.
    public static T[] Read<T>(Dafny.ISequence<T> s) {
      return s is Dafny.Sequence<T> all ? System.Runtime.InteropServices.ImmutableCollectionsMarshal.AsArray(all.ImmutableElements)
                                        : s.CloneAsArray();
    }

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

    public static string ToNet(DString s) {
      var runes = Read(s);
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
      return Own(headers.ToArray());
    }
  }
}
