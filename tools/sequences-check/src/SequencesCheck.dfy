// Does the same things with sequences whether they are those of Dafny or those of tools/dafny-plus/runtime/Sequences.cs, and prints what comes
// out. scripts/check.sh programs builds it both ways (dafny-plus build --plain) and compares. The operations are random, but the same each time.
module SequencesCheck {
  import PlusSequences
  newtype uint8 = x: int | 0 <= x < 0x100
  newtype uint32 = x: int | 0 <= x < 0x1_0000_0000
  newtype int64 = x: int | -0x8000_0000_0000_0000 <= x < 0x8000_0000_0000_0000
  newtype uint64 = x: int | 0 <= x < 0x1_0000_0000_0000_0000

  datatype Colour = Red | Green(shade: int) | Mixed(parts: seq<Colour>)

  trait Shape extends object {
    const id: int
  }
  class Circle extends Shape {
    constructor (id: int) ensures this.id == id { this.id := id; }
  }
  class Square extends Shape {
    constructor (id: int) ensures this.id == id { this.id := id; }
  }

  class Chance {
    var state: uint32
    constructor (seed: uint32) { state := seed; }

    // 0 to n - 1.
    method Below(n: nat) returns (r: nat)
      requires 0 < n
      modifies this
      ensures r < n
    {
      state := ((state as uint64 * 1_103_515_245 + 12_345) % 0x8000_0000) as uint32;
      return (state / 7) as nat % n;
    }
  }

  const Slots := 24
  const Longest := 5000

  // `make` gives the element for a number. Prints a line for every operation.
  method Exercise<T(==)>(name: string, make: nat -> T, show: T -> string, steps: nat) {
    print "=== ", name, "\n";
    var chance := new Chance((|name| % 100 + 17) as uint32);
    var all: seq<seq<T>> := seq(Slots, _ => []);
    for step := 0 to steps
      invariant |all| == Slots
    {
      var kind := chance.Below(24);
      var i := chance.Below(Slots);
      var j := chance.Below(Slots);
      var a, b := all[i], all[j];
      var n := chance.Below(1000);
      var from := chance.Below(|a| + 1);
      var to := chance.Below(|a| + 1);
      if from > to { from, to := to, from; }
      var c := a;
      print step, " ", kind, ": ";
      match kind {
        case 0 => c := a + [make(n)];
        case 1 => c := [make(n)] + a;
        case 2 => c := a + b;
        case 3 => c := a[from..to];
        case 4 => c := a[from..];
        case 5 => c := a[..to];
        case 6 => if |a| < 0x1_0000_0000 { c := a[from as uint64..to as uint64]; }
        case 7 => c := if from < |a| then a[from := make(n)] else a;
        case 8 => c := seq(n % 40, (k: nat) => make(k + n));
        case 9 =>
          var array_ := new T[n % 50 + 1]((k: nat) => make(k * 3 + n));
          c := array_[..];
          array_[0] := make(0);          // the sequence stays as it was
          print show(c[0]), " ";
          c := c + array_[..n % array_.Length] + array_[n % array_.Length..];
        case 10 => c := [make(n), make(n + 1)] + a[from..to] + [make(n), make(n), make(n), make(n), make(n)];
        case 11 => print a == b, a <= b, a < b, a != b, b <= a + b, a + b == b + a;
        case 12 => print a <= a + [make(n)], a < a, a[..from] <= a, a[..from] < a, a[from..] + [] == a[from..];
        case 13 => print make(n) in a, make(n) !in a, |a| > 0 && a[from % |a|] in a;
        case 14 => print |multiset(a)|, " ", multiset(a)[make(n)], multiset(a + b) == multiset(b + a);
        case 15 => print |{a, b, a + b, b + a, a[..from], a[from..], a[..from] + a[from..]}|;
        case 16 =>
          var m := map[a := 1, b := 2, a[..from] := 3];
          print |m|, " ", m[b], " ", if a[..to] in m then m[a[..to]] else 0;
        case 17 => print |set k | 0 <= k < |a| :: a[k]|;
        case 18 =>
          if |a| > 0 {
            var k := n % |a|;
            print show(a[k]), " ", show(a[k as uint32]), " ", show(a[k as int64]), " ", show(a[k as uint64]);
          }
        case 19 => print |a|, " ", |a[from..to]|, " ", |[a, b, a]|, " ", [a, b] == [b, a], a in [b, a[..from], a[..]];
        case 20 => if |a| < 60 { print a; }
        case 21 => print {a[..from % 5 % (|a| + 1)]}, map[1 := a[..to % 5 % (|a| + 1)]];
        case 22 => c := Turned(a[from..to]);
        case 23 => c := Doubled(a[..to % 200 % (|a| + 1)]);
      }
      if |c| > Longest { c := c[|c| - 100..]; }
      all := all[i := c];
      if kind % 3 == 0 {   // others stay unread, as concatenations
        var text := Text(c, show);
        print " ", |c|, " ", text;
      }
      print "\n";
    }
    for i := 0 to |all| {
      var text := Text(all[i], show);
      print |all[i]|, " ", text, "\n";
    }
  }

  // Some of the elements.
  method Text<T>(s: seq<T>, show: T -> string) returns (text: string) {
    text := "";
    for i := 0 to |s| {
      if i < 5 || i % 97 == 0 || i > |s| - 3 { text := text + show(s[i]) + ","; }
    }
  }

  function Turned<T>(s: seq<T>): seq<T> {
    if s == [] then [] else Turned(s[1..]) + [s[0]]
  }

  function Doubled<T>(s: seq<T>): seq<T> {
    if s == [] then [] else [s[0], s[0]] + Doubled(s[1..])
  }

  function Number(n: int): string
    decreases n < 0, if n < 0 then -n else n
  {
    if n < 0 then "-" + Number(-n) else if n < 10 then ["0123456789"[n]] else Number(n / 10) + Number(n % 10)
  }

  // Sequences of a class where some of a trait are expected: with elements of a more special type inside.
  method Shapes() {
    print "=== shapes\n";
    var circles: seq<Circle> := [];
    for i := 0 to 100
      invariant |circles| == i && forall k | 0 <= k < i :: circles[k].id == k
    {
      var circle := new Circle(i);
      circles := circles + [circle];
    }
    var joined := circles[..50] + circles[20..];              // not read yet
    var shapes: seq<Shape> := joined;
    var more: seq<Shape> := shapes + circles + joined[3..90];
    var some: seq<Shape> := circles[1..3];
    print |shapes|, " ", |more|, " ", shapes[70].id, " ", more[131].id, " ", more[200].id, " ", some[1].id, "\n";
    print shapes == joined, more[..130] == shapes, shapes <= more, circles[5] in more, some == circles[1..3], some + some == some, "\n";
    var changed := more[2 := circles[99]] + some;
    var square := new Square(1000);
    // Not joined[2 := square]: the sequences of Dafny end the program there, as the array inside is one of circles. Ours do not.
    var one: seq<Shape> := [square];
    var start := one + joined[..29];
    var mixed := start[2 := square] + one + circles[..2];
    print mixed[2].id, " ", mixed[30].id, " ", mixed[32].id, " ", square in shapes, square in mixed, "\n";
    var total := 0;
    for i := 0 to |changed| { total := (total * 31 + changed[i].id) % 1_000_003; }
    print total, " ", |set shape | shape in changed|, " ", |multiset(changed)|, "\n";
  }

  method Long() {
    print "=== long\n";
    var s, t: seq<int> := [], [];
    for i := 0 to 300_000
      invariant |s| == |t| == i
    {
      s, t := s + [i], [i] + t;
    }
    print s[299_999], " ", t[0], " ", s == t, " ", s[..100] == s[..50] + s[50..100], "\n";
    var u := s + t;
    for i := 0 to 12 { u := u + u[|u| / 2..]; }
    var total := 0;
    for i := 0 to |u| { if i % 1000 == 0 { total := (total * 31 + u[i]) % 1_000_003; } }
    print |u|, " ", total, "\n";
    var texts: map<string, nat> := map[];
    for i := 0 to 3000 { texts := texts[Number(i % 1000) + "-" + Number(i % 7) := i]; }
    var count := 0;
    for i := 0 to 1000 { if Number(i) + "-" + Number(i % 7) in texts { count := count + texts[Number(i) + "-" + Number(i % 7)]; } }
    print |texts|, " ", count, "\n";
  }

  method {:extern "SequencesCheckThreads", "SumTogether"} SumTogether(all: seq<int>, part: seq<int>) returns (sum: int)

  method Threads() {
    print "=== threads\n";
    var total := 0;
    for round := 0 to 500 {
      var part := seq(30, k => k + round) + seq(40, k => k * 2);          // nobody has read these
      var more := part + seq(50, k => k);
      var all := (seq(60, k => k * k) + more) + (more + part)[3..180];
      var sum := SumTogether(all, part);
      if sum < 0 { print "the threads do not agree\n"; }
      total := total + sum;
    }
    print total, "\n";
  }

  method {:extern "SequencesCheckThreads", "Hash"} Hash(text: string) returns (hash: int)

  // With the argument `hashes`: how many different ones 10,000 texts have that end alike. Those of Dafny have a single one, so there is nothing to compare.
  method Hashes() {
    var hashes: set<int> := {};
    for i := 0 to 10_000 {
      var hash := Hash("user" + Number(i) + "@example.com");
      hashes := hashes + {hash};
    }
    print |hashes|, "\n";
  }

  method Main(arguments: seq<string>) {
    if |arguments| > 1 { Hashes(); return; }
    Exercise("int", (n: nat) => n as int - 500, Number, 3000);
    Exercise("few ints", (n: nat) => n as int % 3, Number, 3000);
    Exercise("char", (n: nat) => if n % 50 == 0 then '\U{1F600}' else ('a' as int + n % 26) as char, (c: char) => [c], 3000);
    Exercise("few chars", (n: nat) => if n % 2 == 0 then 'x' else '\n', (c: char) => [c], 3000);
    Exercise("uint8", (n: nat) => (n % 256) as uint8, (x: uint8) => Number(x as int), 3000);
    Exercise("bool", (n: nat) => n % 2 == 0, (x: bool) => if x then "t" else "f", 2000);
    Exercise("string", (n: nat) => Number(n % 30) + Number(n % 3), (s: string) => s, 2000);
    Exercise("colour", (n: nat) => if n % 5 == 0 then Red else if n % 5 == 1 then Mixed([Red, Green(n % 4)]) else Green(n % 7),
             (c: Colour) => match c case Red => "r" case Green(g) => Number(g) case Mixed(p) => Number(|p|), 2000);
    Exercise("set", (n: nat) => {n % 3, n % 5}, (s: set<int>) => Number(|s|), 1000);
    Exercise("tuple", (n: nat) => (n % 9, Number(n % 4)), (t: (int, string)) => t.1, 1000);
    Shapes();
    Long();
    Threads();
    print Marked, |Marked|, PlusSequences.Start(3), "\n";
    print Halting, "\n";   // the last thing that it does
  }

  // What a program has may look like what dafny-plus changes in the code.
  const Marked := @"
    [Xunit.Fact]
"

  function Halts(n: nat): nat { n } by method { expect n != 5, "a constant can halt as well"; return n; }
  const Halting := Halts(5)
}

module PlusSequences {
  function Start(n: nat): nat { n }
}
