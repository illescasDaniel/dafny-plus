datatype Shape = Circle(r: int) | Rect(w: int, h: int)
function Area(s: Shape): int { match s case Circle(r) => 3 * r * r case Rect(w, h) => w * h }
function Sum(xs: seq<int>): int { if |xs| == 0 then 0 else xs[0] + Sum(xs[1..]) }
method Main() {
  var shapes := [Circle(2), Rect(3, 4)];
  print Area(shapes[0]) + Area(shapes[1]), "\n";
  print Sum([1,2,3,4]), "\n";
  var m := map["a" := 1, "b" := 2];
  print m["a"], " ", |m|, "\n";
}
