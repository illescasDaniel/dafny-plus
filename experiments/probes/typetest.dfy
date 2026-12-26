trait T {} class A extends T { constructor(){} } class B extends T { constructor(){} }
method Main() { var t: T := new A(); print t is A, t is B, "\n"; }
