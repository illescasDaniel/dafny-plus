// What Plus.Ui needs from .NET, where a view can be tried in tests and turned into text, but where there is no browser: that part is in UiExterns.js.
namespace Plus.Ui {
  public sealed class Any {
    internal readonly object value;
    internal Any(object value) { this.value = value; }
    public override bool Equals(object other) { return other is Any any && Equals(value, any.value); }
    public override int GetHashCode() { return value == null ? 0 : value.GetHashCode(); }
  }
}

namespace Plus.UiChanges {
  // Where the elements are that have a key.
  public sealed class Places { internal readonly System.Collections.Generic.Dictionary<Dafny.ISequence<Dafny.Rune>, int> all = new(); }
}

namespace Plus {
  using Plus.Ui;
  using Plus.UiChanges;
  using DNode = Plus.Html._INode<Plus.Ui._ITask<_System._ITuple0>>;
  using DString = Dafny.ISequence<Dafny.Rune>;

  public static class UiExterns {
    public static Any Pack<T>(T value) { return new Any(value); }

    public static T Unpack<T>(Any any, T instead) {
      if (any.value is T value) { return value; }
      throw new Dafny.HaltException("Plus.Ui: a state with this name has a value of another type: " + (any.value == null ? "null" : any.value.GetType().Name)
        + ", and not " + typeof(T).Name + ". Two states of one component have the same name");
    }

    // A thread runs one view at a time.
    [System.ThreadStatic] private static System.Collections.Generic.List<Plus.Ui._IWant> wants;

    public static bool Noted(Plus.Ui._IWant want) { (wants ??= new()).Add(want); return true; }

    public static Dafny.ISequence<Plus.Ui._IWant> TakeWants() {
      var all = Dafny.Sequence<Plus.Ui._IWant>.FromArray((wants ??= new()).ToArray());
      wants.Clear();
      return all;
    }

    public static bool IsSame<D>(Plus.Html._INode<D> a, Plus.Html._INode<D> b) { return ReferenceEquals(a, b); }
    public static bool IsSameList<T>(Dafny.ISequence<T> a, Dafny.ISequence<T> b) { return ReferenceEquals(a, b); }

    public static DNode Cached<A, K>(System.Func<A, DNode> view, A input) { return view(input); }

    public static Places PlacesOf<D>(Dafny.ISequence<Plus.Html._INode<D>> nodes, bool[] taken) {
      var places = new Places();
      for (int i = nodes.Count - 1; i >= 0; i--) {
        var node = nodes.Select(i);
        if (!taken[i] && node.is_Tag && node.dtor_key.Count > 0) { places.all[node.dtor_key] = i; }
      }
      return places;
    }

    public static System.Numerics.BigInteger PlaceIn(Places places, DString key) { return places.all.TryGetValue(key, out int i) ? i : -1; }

    private static System.Exception None() { return new Dafny.HaltException("Plus.Ui.Start shows a page in a browser, and this is a program for .NET: see `dafny-plus build` for pages"); }

    public static Plus.UiPage.Browser NewBrowser(DString place) { throw None(); }
    public static void Begin(Plus.UiPage.Page page, DString place) { throw None(); }
    public static DString Address() { throw None(); }
    public static Dafny.IMap<DString, DString> AllSaved() { throw None(); }
  }
}
