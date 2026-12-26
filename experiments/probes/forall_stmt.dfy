method Main() { var a := new int[5](i => i); forall i | 0 <= i < 5 { a[i] := a[i] * 2; } var b := new int[2,2]((i,j) => i+j); print a[4], b[1,1], "\n"; for i := 0 to 3 { print i; } print "\n"; }
