method Main() { var x :| x in {1,2,3} && x > 2; print x, "\n"; var s := {1,2}; while s != {} { var y :| y in s; s := s - {y}; } print "ok\n"; }
