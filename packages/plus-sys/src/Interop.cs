// Conversions shared by the *Externs.cs files of plus-sys. Not an extern itself.
//
// Inside `namespace Plus`, the names Console, Path, Text, Files, Env and Clock denote the
// namespaces Dafny generates for our modules, so .NET types are always written with `System.`.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;

  internal static class Interop {
    public static readonly System.Text.Encoding LenientUtf8 = new System.Text.UTF8Encoding(false, false);
    public static readonly System.Text.Encoding StrictUtf8 = new System.Text.UTF8Encoding(false, true);

    public static DString ToDafny(string s) {
      return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(s ?? "");
    }

    public static string ToNet(DString s) {
      return s.ToVerbatimString(false);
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
