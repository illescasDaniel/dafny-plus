module TotalTests {
  import opened Std.Wrappers
  import opened Total

  method {:test} Numbers() {
    var a := Step(Start, " 12 ");
    expect a == Success(State(1, 12));
    var b := Step(a.value, "");
    expect b == Success(State(2, 12));
    var c := Step(b.value, "-100000000000000000000");
    expect c == Success(State(3, -99999999999999999988));
    var d := Step(c.value, "1.5");
    expect d == Failure("not a number: 1.5");
  }
}
