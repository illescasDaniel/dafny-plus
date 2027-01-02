// What `dafny measure-complexity` found: it proves everything several times, each time with other random numbers for the solver.
module ToolSeeds {
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Parse
  import Plus.Sort
  import Plus.Text

  // A proof, tried once. Times are in milliseconds.
  datatype Try = Try(name: string, isProved: bool, time: nat)

  // And each time: it failed `failed` of `times` times, and took from `least` to `most`.
  datatype Proof = Proof(name: string, failed: nat, times: nat, least: nat, most: nat)

  // ---------------------------------------------------------------- the table that Dafny writes

  method Read(csv: string) returns (tries: seq<Try>) {
    var lines := Text.Lines(csv);
    tries := [];
    for i := 0 to |lines| {
      var one := TryIn(lines[i]);
      if one.Some? { tries := tries + [one.value]; }
    }
  }

  // "A.Id (correctness),Passed,00:00:00.0566466,7101,0". None: the line above the others, which names them.
  function TryIn(line: string): Option<Try> {
    var parts := Text.Split(line, ',');
    if |parts| < 5 then None
    else
      var last := |parts| - 4;
      var time :- TimeOf(parts[last + 1]);
      Some(Try(Text.Join(parts[..last], ","), parts[last] == "Passed", time))
  }

  // "00:01:03.5" is 63500.
  function TimeOf(text: string): Option<nat> {
    var parts := Text.Split(text, ':');
    if |parts| != 3 then None
    else match (Parse.Nat(parts[0]), Parse.Nat(parts[1]), Parse.Decimal(parts[2], 7))
      case (Success(hours), Success(minutes), Success(rest)) => if rest < 0 then None else Some((hours * 60 + minutes) * 60_000 + rest / 10_000)
      case _ => None
  }

  // ---------------------------------------------------------------- proofs

  // Each proof once. Proved in ProofsAreCorrect: each try counts for the one with its name.
  function Proofs(tries: seq<Try>): (proofs: seq<Proof>)
    ensures |proofs| == |Names(tries)| && forall i | 0 <= i < |proofs| :: proofs[i].name == Names(tries)[i]
  {
    var groups, names := Sort.Groups(tries, NameOf), Names(tries);
    seq(|names|, i requires 0 <= i < |names| => (assert names[i] in names; GroupHasAll(tries, names[i]); ProofOf(names[i], groups[names[i]])))
  }

  function Names(tries: seq<Try>): (names: seq<string>)
    ensures forall i, j | 0 <= i < j < |names| :: names[i] != names[j]
    ensures forall name :: name in names <==> exists one <- tries :: one.name == name
  {
    var all := seq(|tries|, i requires 0 <= i < |tries| => tries[i].name);
    assert forall one <- tries :: one.name in all by {
      forall one <- tries ensures one.name in all { var i :| 0 <= i < |tries| && tries[i] == one; assert all[i] == one.name; }
    }
    Sort.Distinct(all)
  }

  lemma ProofsAreCorrect(tries: seq<Try>)
    ensures forall i, j | 0 <= i < j < |Proofs(tries)| :: Proofs(tries)[i].name != Proofs(tries)[j].name
    ensures forall one <- tries :: exists proof <- Proofs(tries) :: proof.name == one.name
    ensures forall proof <- Proofs(tries) :: proof.failed > 0 <==> exists one <- tries :: one.name == proof.name && !one.isProved
  {
    var names, proofs := Names(tries), Proofs(tries);
    forall one <- tries ensures exists proof <- proofs :: proof.name == one.name {
      assert one.name in names;
      var i :| 0 <= i < |names| && names[i] == one.name;
      assert proofs[i] in proofs;
    }
    forall i | 0 <= i < |proofs| ensures proofs[i].failed > 0 <==> exists one <- tries :: one.name == proofs[i].name && !one.isProved {
      assert names[i] in names;
      GroupHasAll(tries, names[i]);
    }
  }

  function NameOf(one: Try): string { one.name }

  ghost predicate IsGroup(group: seq<Try>, tries: seq<Try>, name: string) { |group| > 0 && forall one :: one in group <==> one in tries && one.name == name }

  lemma GroupHasAll(tries: seq<Try>, name: string)
    requires exists one <- tries :: one.name == name
    ensures name in Sort.Groups(tries, NameOf) && IsGroup(Sort.Groups(tries, NameOf)[name], tries, name)
  {
    var before, last := tries[..|tries| - 1], tries[|tries| - 1];
    var groups := Sort.Groups(before, NameOf);
    assert tries == before + [last];
    assert Sort.Groups(tries, NameOf) == Sort.AddToGroup(groups, last.name, last);
    if name in groups { GroupHasAll(before, name); } else { assert forall one <- before :: NameOf(one) in groups; }
  }

  function ProofOf(name: string, tries: seq<Try>): (proof: Proof)
    requires |tries| > 0
    ensures proof.name == name && proof.times == |tries|
    ensures proof.failed > 0 <==> exists one <- tries :: !one.isProved
    ensures forall one <- tries :: proof.least <= one.time <= proof.most
  {
    var last := tries[|tries| - 1];
    var failed := if last.isProved then 0 else 1;
    if |tries| == 1 then Proof(name, failed, 1, last.time, last.time)
    else
      var before := ProofOf(name, tries[..|tries| - 1]);
      Proof(name, before.failed + failed, before.times + 1, if last.time < before.least then last.time else before.least, if last.time > before.most then last.time else before.most)
  }

  // ---------------------------------------------------------------- what to say

  // Those that failed at least once, and those that needed more than a third of the time limit, in seconds; 0 is no limit. The slowest first.
  function Report(proofs: seq<Proof>, limit: nat): seq<string> {
    var failed := Sort.Where(proofs, (proof: Proof) => proof.failed > 0);
    var slow := Sort.Where(proofs, (proof: Proof) => proof.failed == 0 && 0 < limit * 1000 < 3 * proof.most);
    Lines("failed", failed) + Lines("slow", slow)
    + [Format.Nat(|proofs|) + " proofs, " + Format.Nat(|failed|) + " failed at least once, " + Format.Nat(|slow|) + " are slow"]
  }

  function Lines(what: string, proofs: seq<Proof>): seq<string> {
    var sorted := Sort.Sorted(proofs, Sort.OnKey((proof: Proof) => proof.most, Sort.Descending(Sort.Numbers())));
    seq(|sorted|, i requires 0 <= i < |sorted| => what + ": " + Line(sorted[i]))
  }

  function Line(proof: Proof): string {
    proof.name + ": " + Format.Nat(proof.failed) + " of " + Format.Nat(proof.times) + " times, " + Seconds(proof.least) + " to " + Seconds(proof.most) + " s"
  }

  function Seconds(milliseconds: nat): string { Format.Decimal((milliseconds + 50) / 100, 1) }
}
