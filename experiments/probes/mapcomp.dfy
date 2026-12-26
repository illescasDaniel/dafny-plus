method Main() { var m := map x | x in {1,2,3} :: x * 2; print m[2], "\n"; var s := set x | x in {1,2,3} && x > 1; print |s|, "\n"; print m.Keys, m.Values, |m.Items|, "\n"; }
