// split-bill: shares a bill so that no cent is lost, as a REST service with documentation and a tool for models.
//   split-bill [PORT]        then: curl '127.0.0.1:8080/split?cents=1000&people=3'
module SplitBill {
  import opened Plus.Rest
  import opened Plus.Http.Message
  import Plus.Http.Server
  import Plus.RestServer
  import Plus.Mcp
  import Plus.Env
  import Plus.Parse
  import S = Plus.Schema

  function Sum(parts: seq<nat>): nat { if parts == [] then 0 else parts[0] + Sum(parts[1..]) }

  // 10.00 for three is 3.34 + 3.33 + 3.33: no cent is lost,
  // and nobody pays more than one cent extra.
  function Split(cents: nat, people: nat): (parts: seq<nat>)
    requires people > 0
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

  datatype Bill = Bill(cents: int, people: int)

  // What a request must have, with its limits.
  // Anything else gets a 422 that says why.
  function Cents(): Input<int> { Query("cents", IntsBetween(0, 1_000_000)) }
  function People(): Input<int> { Query("people", IntsBetween(1, 100)) }
  function MakeBill(cents: int, people: int): Bill { Bill(cents, people) }
  function BillInput(): Input<Bill> { Input2(Cents(), People(), MakeBill) }

  // The web service: GET /split takes a bill and answers
  // a list of numbers. Models see it as `split_bill`.
  function Bills(): Api<Bill> {
    Api("Bills", "1.0", [
      Get("/split", BillInput()).Summary("Share a bill fairly")
        .Answers(200, S.ListOf(S.Nats())).Tool("split_bill")])
  }

  class Service extends RestServer.Service<Bill> {
    constructor () {}

    ghost predicate Accepts(bill: Bill) { bill.cents >= 0 && bill.people > 0 }

    method Handle(bill: Bill, request: Request) returns (response: Response)
      requires Accepts(bill)
      decreases *
    {
      response := Reply(200, S.ListOf(S.Nats()), Split(bill.cents, bill.people));
    }
  }

  lemma ServiceFits(service: Service)
    ensures RestServer.Fits(Bills().endpoints, service)
  {
    forall call: Call | BillInput().read(call).Success? ensures service.Accepts(BillInput().read(call).value) {
      Input2Reads(Cents(), People(), MakeBill, call);
    }
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    var port := Parse.Nat(if arguments == [] then "8080" else arguments[0]);
    expect port.Success?, "usage: split-bill [PORT]";
    var service := new Service();
    ServiceFits(service);
    var app := RestServer.New(Bills(), service);
    expect app.Success?;
    var tools := Mcp.New(app.value, "Shares bills.");
    expect tools.Success?;
    var _ := Server.ServeHandler(Server.Local(port.value), tools.value);
  }
}
