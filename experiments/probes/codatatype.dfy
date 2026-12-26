codatatype Stream = Cons(h: int, t: Stream)
function From(n: int): Stream { Cons(n, From(n + 1)) }
method Main() { print From(0).t.t.h, "\n"; }
