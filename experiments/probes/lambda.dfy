function Map<A,B>(f: A -> B, xs: seq<A>): seq<B> { if xs == [] then [] else [f(xs[0])] + Map(f, xs[1..]) }
method Main() { var k := 3; var f := (x: int) => x + k; print Map(f, [1,2]), Map(x => [x], [1]), "\n"; }
