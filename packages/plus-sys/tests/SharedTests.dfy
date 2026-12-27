module SharedTests {
  import Plus.Shared

  type Counter = c: Shared.Cell<int> | forall n :: c.Holds(n) <==> n >= 0 witness *

  method {:test} Cells() {
    var visits: Counter := Shared.Create((n: int) => n >= 0, 3);
    var n := visits.Read();
    assert n >= 0;
    expect n == 3;
    var before := visits.Update((n: int) => (n + 1, n));
    expect before == 3;
    var after := visits.Read();
    expect after == 4;

    var text := Shared.NewVariable("a");
    var length := text.Update((t: string) => (t + "b", |t|));
    expect length == 1;
    Shared.Write(text, "new");
    var t := text.Read();
    expect t == "new";
  }
}
