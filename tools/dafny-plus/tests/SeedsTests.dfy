module ToolSeedsTests {
  import opened ToolSeeds
  import opened Std.Wrappers

  // As Dafny 4.11 has written it, for three times and a limit of 3 seconds.
  const Table := "TestResult.DisplayName,TestResult.Outcome,TestResult.Duration,TestResult.ResourceCount,RandomSeed\n"
    + "A.Hard (correctness),Failed,00:00:03.0153085,35285511,1755192844\n"
    + "A.Hard (correctness),Passed,00:00:02.8348598,23604634,1559595546\n"
    + "A.Hard (correctness),Failed,00:00:00.5862169,3861695,0\n"
    + "A.Id (correctness) (assertion batch 1),Passed,00:00:00.0566466,7101,0\n"
    + "A.F (well-formedness),Passed,00:00:00.0566145,6408,0\n"
    + "A.Id (correctness) (assertion batch 1),Passed,00:00:01.0514001,7102,1559595546\n"
    + "A.F (well-formedness),Passed,00:00:00.0162260,6412,1755192844\n"
    + "A.Id (correctness) (assertion batch 1),Passed,00:00:00.0149088,7101,1755192844\n"
    + "A.F (well-formedness),Passed,00:00:00.0149482,6413,1559595546\n"

  method {:test} ReadsATable() {
    var tries := Read(Table);
    var proofs := Proofs(tries);
    var hard, id, f := Proof("A.Hard (correctness)", 2, 3, 586, 3015), Proof("A.Id (correctness) (assertion batch 1)", 0, 3, 14, 1051), Proof("A.F (well-formedness)", 0, 3, 14, 56);
    expect |tries| == 9 && proofs == [hard, id, f], proofs;
    var nothing := Read("TestResult.DisplayName,TestResult.Outcome,TestResult.Duration,TestResult.ResourceCount,RandomSeed\n");
    expect nothing == [];
  }

  method {:test} ReadsTimes() {
    var times := [("00:00:03", Some(3_000)), ("01:02:03.5000000", Some(3_723_500)), ("00:00:00.0009999", Some(0)), ("3.5", None), ("", None), ("00:00:-1", None), ("a:b:c", None)];
    for i := 0 to |times| { expect TimeOf(times[i].0) == times[i].1, times[i].0; }
  }

  method Says(proofs: seq<Proof>, limit: nat, wanted: seq<string>) {
    var said := Report(proofs, limit);
    expect said == wanted, said;
  }

  method {:test} SaysWhatFailsAndWhatIsSlow() {
    var hard, slow, slower, quick := Proof("Hard", 2, 3, 586, 3015), Proof("Slow", 0, 3, 14, 1051), Proof("Slower", 0, 3, 950, 2000), Proof("Quick", 0, 3, 14, 1000);
    Says([slow, hard, quick, slower], 3, ["failed: Hard: 2 of 3 times, 0.6 to 3.0 s", "slow: Slower: 0 of 3 times, 1.0 to 2.0 s", "slow: Slow: 0 of 3 times, 0.0 to 1.1 s",
                                          "4 proofs, 1 failed at least once, 2 are slow"]);
    Says([slow, quick], 0, ["2 proofs, 0 failed at least once, 0 are slow"]);
  }
}
