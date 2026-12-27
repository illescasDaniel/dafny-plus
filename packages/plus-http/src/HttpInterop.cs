// Conversions shared by the *Externs.cs files of plus-http. Not an extern itself.
//
// Inside `namespace Plus.Http`, the names Message, Router, Client and Server denote the namespaces
// Dafny generates for our modules, so .NET types are always written with `System.` in full.
namespace Plus.Http {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;

  internal static class HttpInterop {
    public static DString ToDafny(string s) {
      return Dafny.Sequence<Dafny.Rune>.UnicodeFromString(s ?? "");
    }

    public static string ToNet(DString s) {
      return s.ToVerbatimString(false);
    }

    public static DHeader Header(string name, string value) {
      return _System.Tuple2<DString, DString>.create(ToDafny(name), ToDafny(value));
    }

    public static Dafny.ISequence<DHeader> Headers(System.Collections.Generic.List<DHeader> headers) {
      return Dafny.Sequence<DHeader>.FromArray(headers.ToArray());
    }
  }
}
