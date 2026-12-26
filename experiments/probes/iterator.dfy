iterator Gen(n: nat) yields (x: nat) ensures true { var i := 0; while i < n { yield i; i := i + 1; } }
method Main() { var g := new Gen(3); var more := true; while more decreases * { more := g.MoveNext(); if more { print g.x, "\n"; } } }
