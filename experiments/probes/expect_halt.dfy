datatype R = Ok(v: int) | Err(m: string) { predicate IsFailure() { Err? } function PropagateFailure(): R { this } function Extract(): int requires Ok? { v } }
method F(b: bool) returns (r: R) { if b { return Ok(1); } return Err("bad"); }
method G() returns (r: R) { var x :- F(true); var y :- F(false); return Ok(x + y); }
method Main() { var r := G(); print r, "\n"; expect r.Ok?, "boom"; }
