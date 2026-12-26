newtype u32 = x: int | 0 <= x < 0x1_0000_0000
newtype Even = x: int | x % 2 == 0
method Main() { var a: u32 := 7; var b := a * 3; var e: Even := 4; print b, e, (b as int) + 1, "\n"; }
