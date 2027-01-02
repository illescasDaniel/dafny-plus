module NamesTests {
  import opened Std.Wrappers
  import opened ToolNames

  const Shop := "module Shop.Goods {\n  import opened Plus.Text\n  import G = Other.Goods\n  // function Nothing()\n  datatype {:json} Coin<T> = | Gold(weight: nat, {:old} of: T) | Silver {\n    predicate IsHeavy() { weight > 3 }\n  }\n"
    + "  function {:opaque} Price<T(!new)>(what: map<T, set<int>>, much: nat := 3): (all: nat) requires what != map[] { var inner: nat := 1; much }\n"
    + "  lemma Good(x: nat) { }\n  class Purse { var coins: seq<nat> constructor Empty() { } ghost const Repr: set<int> }\n  module Inner { const Most := 3 }\n  method Pay(a: nat, b: nat) returns (c: nat) { c := a; }\n}\nmodule Closed { export provides F  function F(): nat { 1 } }\n"

  method {:test} WhatAFileDeclares() {
    var goods := ["Shop", "Goods"];
    var source := Read("Shop.dfy", Shop);
    var expected := [
      Known(goods, "Coin", Type, ["Gold?", "weight", "of", "Silver?", "IsHeavy"], "Shop.dfy"), Known(goods, "Gold", Value, ["weight", "of"], "Shop.dfy"), Known(goods, "Silver", Value, [], "Shop.dfy"),
      Known(goods, "Price", Value, ["what", "much"], "Shop.dfy"), Known(goods, "Good", Lemma, ["x"], "Shop.dfy"), Known(goods, "Purse", Type, ["coins", "Empty", "Repr"], "Shop.dfy"),
      Known(goods + ["Inner"], "Most", Value, [], "Shop.dfy"), Known(goods, "Pay", Value, ["a", "b"], "Shop.dfy"), Known(["Closed"], "F", Value, [], "Shop.dfy")];
    expect source.known == expected, source.known;
    expect source.imports == [Import(goods, "Text", ["Plus", "Text"], true), Import(goods, "G", ["Other", "Goods"], false)], source.imports;
    expect source.closed == [["Closed"]], source.closed;
    var heads := Heads(Shop);
    expect heads == [(goods, true), (["Inner"], false), (["Closed"], true)], heads;
  }

  method {:test} WhichNamesAreNear() {
    var cases := [("indexof", "IndexOf", Some(0)), ("StartWith", "StartsWith", Some(1)), ("Findd", "Find", Some(1)), ("Delimeters", "Delimiter", Some(2)), ("Fidn", "Find", None),
                  ("ToLower", "ToLowerAscii", Some(3)), ("ParseNat", "Nat", Some(3)), ("Lower", "ToLowerAscii", Some(4)),
                  // Too short for a slip of the pen, no whole words, and nothing alike.
                  ("Map", "Max", None), ("Http", "Html", None), ("Form", "Format", None), ("Reverse", "Replace", None), ("Length", "Find", None), ("F", "Find", None)];
    for i := 0 to |cases| {
      var (wanted, name, distance) := cases[i];
      expect Distance(wanted, name) == distance, (wanted, name);
    }
  }

  method {:test} AtMostThree() {
    var names := ["Trim", "ReadText", "ReadParts", "Read", "OpenRead", "ReadBytes"];
    var all := seq(|names|, i requires 0 <= i < |names| => Choice(names[i], "Files." + names[i]));
    var wanted := ["ReadAll", "read", "Trimm", "Length"];
    var near := seq(|wanted|, i requires 0 <= i < |wanted| => Nearest(wanted[i], all));
    expect near == [["Files.Read"], ["Files.Read"], ["Files.Trim"], []], near;
    var without := seq(|wanted|, i requires 0 <= i < |wanted| => Nearest("Read", all[..3] + all[4..]));
    expect without[0] == ["Files.ReadText", "Files.ReadParts", "Files.OpenRead"], without[0];
  }
}
