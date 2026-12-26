namespace Plus {
  public static class IOExterns {
    public static Std.Wrappers._IOption<Dafny.ISequence<Dafny.Rune>> ReadLine() {
      var s = System.Console.In.ReadLine();
      return s == null
        ? Std.Wrappers.Option<Dafny.ISequence<Dafny.Rune>>.create_None()
        : Std.Wrappers.Option<Dafny.ISequence<Dafny.Rune>>.create_Some(Dafny.Sequence<Dafny.Rune>.UnicodeFromString(s));
    }
  }
}
