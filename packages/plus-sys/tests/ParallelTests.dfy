module ParallelTests {
  import opened Std.Wrappers
  import Clock = Plus.Clock
  import Files = Plus.Files
  import Parallel = Plus.Parallel
  import Shared = Plus.Shared

  function Sum(n: nat): nat { if n == 0 then 0 else n + Sum(n - 1) }

  method {:test} TheSameAsOneAfterTheOther() {
    var xs := seq(1000, i => i);
    for threads := 0 to 6 {
      var ys := Parallel.Map(xs, (x: int) => x * x, threads);
      assert ys[7] == 49;
      expect ys == seq(1000, i => i * i);
    }
    var none := Parallel.Map([], (x: int) => x);
    expect none == [];
    // A function that is not for all values.
    var halves := Parallel.Map([10, 5, 1], (x: int) requires x != 0 => 10 / x);
    expect halves == [1, 2, 10];
    // Each thread has room for functions that call themselves deeply.
    var large: seq<nat> := [100_000, 100_001, 100_002];
    var deep := Parallel.Map(large, (n: nat) => Sum(n), 3);
    expect deep == [5_000_050_000, 5_000_150_001, 5_000_250_003];
  }

  class Waits extends Parallel.Task<nat> {
    const n: nat
    const most: Shared.Variable<(int, int)>   // how many are at work, and the most there ever were
    constructor (n: nat, most: Shared.Variable<(int, int)>) { this.n, this.most := n, most; }
    method Do() returns (r: nat)
      decreases *
    {
      var _ := most.Update((t: (int, int)) => ((t.0 + 1, if t.0 + 1 > t.1 then t.0 + 1 else t.1), ()));
      Clock.Sleep(100);
      var _ := most.Update((t: (int, int)) => ((t.0 - 1, t.1), ()));
      return n;
    }
  }

  method {:test} ManyAtATime()
    decreases *
  {
    var most := Shared.NewVariable((0, 0));
    var tasks: seq<Parallel.Task<nat>> := [];
    for i := 0 to 20 { var task := new Waits(i, most); tasks := tasks + [task]; }
    var started := Clock.MonotonicNanoseconds();
    var results := Parallel.Run(tasks, 10);
    var ended := Clock.MonotonicNanoseconds();
    expect results == seq(20, i => i);
    var seen := most.Read();
    expect seen == (0, 10), seen;
    // One after the other it takes 2 s.
    expect started + 190_000_000 <= ended < started + 1_500_000_000;
  }

  method {:test} BesideTheRest()
    decreases *
  {
    var most := Shared.NewVariable((0, 0));
    var one := new Waits(1, most);
    var other := new Waits(2, most);
    var started := Clock.MonotonicNanoseconds();
    var first := Parallel.Start(one);
    var second := Parallel.Start(other);
    var begun := Clock.MonotonicNanoseconds();
    var b := second.Wait();
    var a := first.Wait();
    var again := first.Wait();
    var ended := Clock.MonotonicNanoseconds();
    expect (a, b, again) == (1, 2, 1);
    expect begun < started + 90_000_000 && started + 99_000_000 <= ended < started + 190_000_000, (started, begun, ended);
  }

  method {:test} NotForever()
    decreases *
  {
    var most := Shared.NewVariable((0, 0));
    var one := new Waits(7, most);
    var running := Parallel.Start(one);
    var early := running.WaitFor(1);
    var later := running.WaitFor(60_000);
    var again := running.WaitFor(0);
    expect early == None && later == Some(7) && again == Some(7), (early, later, again);
  }

  method {:test} Folders() {
    var folder :- expect Files.MakeTemporary();
    var other :- expect Files.MakeTemporary();
    expect folder != other;
    var made := Files.CreateDirectory(folder + "/a/b");
    var written := Files.WriteText(folder + "/a/b/c.txt", "c");
    expect made.Success? && written.Success?;
    var plain := Files.Delete(folder);
    expect plain == Failure(Files.DirectoryNotEmpty(folder)), plain;
    var no := Files.DeleteFolder(folder + "/a/b/c.txt");
    expect no == Failure(Files.NotADirectory(folder + "/a/b/c.txt")), no;
    expect Files.Describe(no.error) == folder + "/a/b/c.txt: this is no folder";
    no := Files.DeleteFolder(folder + "/x");
    expect no == Failure(Files.NotFound(folder + "/x")), no;
    var gone := Files.DeleteFolder(folder + "/a");
    expect gone.Success?, gone;
    var there := Files.Exists(folder + "/a");
    expect !there;
    gone := Files.Delete(folder);
    expect gone.Success?, gone;
    gone := Files.Delete(other);
    expect gone.Success?, gone;
  }
}
