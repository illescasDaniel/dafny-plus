// split-bill: shares a bill so that no cent is lost, as a REST service with documentation and a tool for models.
//   split-bill        then: curl 'localhost:8080/split?cents=1000&people=3'
module SplitBill {
  import opened Plus.Rest
  import opened Plus.Schema
  import opened Plus.Web

  function Sum(parts: seq<nat>): nat { if parts == [] then 0 else parts[0] + Sum(parts[1..]) }

  // 10.00 for three is 3.34 + 3.33 + 3.33: no cent is lost,
  // and nobody pays more than one cent extra.
  function Split(cents: nat, people: Positive): (parts: seq<nat>)
    ensures |parts| == people && Sum(parts) == cents
    ensures forall a <- parts, b <- parts :: a <= b + 1
  {
    Deal(cents / people, cents % people, people)
  }

  // Deals the shares out: `extra` people pay a cent more.
  function Deal(each: nat, extra: nat, people: nat): (parts: seq<nat>)
    requires extra <= people
    ensures |parts| == people && Sum(parts) == each * people + extra
    ensures forall part <- parts :: each <= part <= each + 1
  {
    if people == 0 then []
    else if extra > 0 then [each + 1] + Deal(each, extra - 1, people - 1)
    else [each] + Deal(each, 0, people - 1)
  }

  // The web service: GET /split reads a bill, gives it to Split, and answers with the shares.
  // Anything that is not a bill gets a 422 that says why. Models see it as `split_bill`.
  const Bills := App("Bills", "1.0", [
    Get("/split", Pure(Input2(Query("cents", NatsBetween(0, 1_000_000)),
                              Query("people", Positives(100)), Split)))
      .Returns(ListOf(Nats())).Summary("Share a bill fairly").Tool("split_bill")])

  method Main()
    decreases *
  {
    Start(Bills);
  }
}
