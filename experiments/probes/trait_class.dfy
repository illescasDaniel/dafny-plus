trait Animal { function Name(): string  method Speak() { print Name(), "\n"; } }
class Dog extends Animal { var n: int constructor() { n := 0; } function Name(): string { "dog" } method Inc() modifies this { n := n + 1; } }
method Main() { var d := new Dog(); d.Inc(); var a: Animal := d; a.Speak(); print d.n, "\n"; }
