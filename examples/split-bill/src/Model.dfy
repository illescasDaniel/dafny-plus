// What the service is about, and the rule that matters. The notes in {: } say how a bill looks as JSON and in the database:
// `dafny-plus derive src` writes Model.derived.dfy from them, with NewBillSchema(), BillSchema() and the table Bills.
module BillModel {
  import opened Plus.Schema

  datatype {:json} NewBill = NewBill(
    {:between 1, 100}
    title: string,

    {:between 1, 1_000_000}
    cents: nat,

    {:between 1, 100}
    people: Positive)

  datatype
    {:json}
    {:table "bills"}
  Bill = Bill(
    {:generated}
    id: nat,

    title: string,
    cents: nat,
    people: Positive)

  function Sum(parts: seq<nat>): nat { if parts == [] then 0 else parts[0] + Sum(parts[1..]) }

  // 10.00 for three is 3.34 + 3.33 + 3.33: no cent is lost,
  // and nobody pays more than one cent extra.
  function Split(cents: nat, people: Positive): (shares: seq<nat>)
    ensures |shares| == people && Sum(shares) == cents
    ensures forall a <- shares, b <- shares :: a <= b + 1
  {
    Deal(cents / people, cents % people, people)
  }

  // Deals the shares out: `extra` people pay a cent more.
  function Deal(each: nat, extra: nat, people: nat): (shares: seq<nat>)
    requires extra <= people
    ensures |shares| == people && Sum(shares) == each * people + extra
    ensures forall share <- shares :: each <= share <= each + 1
  {
    if people == 0 then []
    else if extra > 0 then [each + 1] + Deal(each, extra - 1, people - 1)
    else [each] + Deal(each, 0, people - 1)
  }
}
