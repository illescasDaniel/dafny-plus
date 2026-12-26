trait Show { function Show(): string }
datatype P extends Show = P(x: int) { function Show(): string { "P" } }
method Main() { var s: Show := P(1) as Show; print s.Show(), "\n"; }
