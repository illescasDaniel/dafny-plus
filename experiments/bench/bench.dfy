newtype i64 = x: int | -0x8000_0000_0000_0000 <= x < 0x8000_0000_0000_0000
datatype Tree = Leaf | Node(l: Tree, v: int, r: Tree)
function Insert(t: Tree, x: int): Tree {
  match t case Leaf => Node(Leaf, x, Leaf)
  case Node(l, v, r) => if x < v then Node(Insert(l, x), v, r) else if x > v then Node(l, v, Insert(r, x)) else t
}
function Size(t: Tree): int { match t case Leaf => 0 case Node(l, _, r) => Size(l) + 1 + Size(r) }
method BigIntLoop(n: int) returns (s: int) { s := 0; var i := 0; while i < n { s := (s + i * i) % 1000003; i := i + 1; } }
method NativeLoop(n: i64) returns (s: i64) requires 0 <= n < 1_000_000_000 {
  s := 0; var i: i64 := 0;
  while i < n invariant 0 <= s < 1000003 invariant 0 <= i <= n { s := (s + (i % 1000003) * (i % 1000003)) % 1000003; i := i + 1; } }
method SeqBuild(n: int) returns (s: seq<int>) { s := []; var i := 0; while i < n { s := s + [i]; i := i + 1; } }
method MapBuild(n: int) returns (m: map<int, int>) { m := map[]; var i := 0; while i < n { m := m[i := i * 2]; i := i + 1; } }
method TreeBuild(n: int) returns (t: Tree) { t := Leaf; var i := 0; while i < n { t := Insert(t, (i * 7919) % 100003); i := i + 1; } }
method Main(args: seq<string>) {
  expect |args| == 2;
  var which := args[1];
  if which == "bigint" { var s := BigIntLoop(20_000_000); print s, "\n"; }
  if which == "native" { var s := NativeLoop(200_000_000); print s, "\n"; }
  if which == "seq" { var s := SeqBuild(200_000); print |s|, " ", s[|s|-1], "\n"; }
  if which == "map" { var m := MapBuild(300_000); print |m|, "\n"; }
  if which == "tree" { var t := TreeBuild(100_000); print Size(t), "\n"; }
}
