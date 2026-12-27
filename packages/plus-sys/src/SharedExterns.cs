// Externs of Plus.Shared (Shared.dfy).
namespace Plus {
  public static class SharedExterns {
    public static Plus.Shared.Cell<T> Create<T>(T initial) {
      return new Plus.Shared.Cell<T> { value = initial };
    }
  }
}

// The other half of the class Dafny generates for `Cell`.
namespace Plus.Shared {
  public partial class Cell<T> {
    private readonly object changing = new object();
    internal T value;

    public T Read() {
      lock (changing) { return value; }
    }

    public R Update<R>(System.Func<T, _System._ITuple2<T, R>> step) {
      lock (changing) {
        var result = step(value);
        value = result.dtor__0;
        return result.dtor__1;
      }
    }
  }
}
