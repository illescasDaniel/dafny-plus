// split-bill: shares bills so that no cent is lost. A web service with a database and tools for models, and its client.
//   split-bill                   serves on http://127.0.0.1:8080; PORT and DATABASE (default: bills.db) change that
//   split-bill Dinner 1000 3     asks the service, at BILLS_URL if it is somewhere else: Dinner: 3.34 + 3.33 + 3.33
module BillStore {
  import opened Plus.Plans
  import opened Plus.Tables
  import opened BillModel
  import opened BillModelDerived
  import Plus.Db

  const Migrations := [Db.Migration("bills", [CreateStatement(Bills)])]

  function Add(bill: NewBill): Plan<Bill> {
    Insert(Bills, Bill(0, bill.title, bill.cents, bill.people))
  }

  function SharesOf(id: nat): Plan<seq<nat>> {
    Find(Bills.Where(BillId.Is(id)), "There is no such bill.").Map((bill: Bill) =>
    Split(bill.cents, bill.people))
  }
}

module BillApi {
  import opened Plus.Rest
  import opened Plus.Schema
  import opened Plus.Web
  import opened BillModelDerived
  import BillStore

  const BillApp := App("Bills", "1.0", [
    Post("/bills", Input1(Body(NewBillSchema()), BillStore.Add))
      .Returns(BillSchema(), 201).Summary("Add a bill").Tool("add_bill"),
    Get("/bills/{id}/shares", Input1(Path("id", Ids()), BillStore.SharesOf))
      .Returns(ListOf(Nats())).AnswersOnly(404).Summary("What everybody pays, in cents").Tool("split_bill")],
    BillStore.Migrations)
}

module SplitBill {
  import opened Std.Wrappers
  import opened Plus.Http.JsonClient
  import opened Plus.Http.Message
  import opened Plus.Schema
  import opened BillModel
  import opened BillModelDerived
  import BillApi
  import Plus.Console
  import Plus.Env
  import Plus.Format
  import Plus.Parse
  import Plus.Sqlite
  import Plus.Web

  method AskForShares(server: Service, bill: NewBill) returns (shares: Result<seq<nat>, Error>) {
    var added :- AskWith(server, POST, "/bills", NewBillSchema(), bill, BillSchema());
    shares := Ask(server, GET, "/bills/" + Format.Nat(added.id) + "/shares", ListOf(Nats()));
  }

  function Line(title: string, shares: seq<nat>): string {
    if |shares| == 0 then title + ":"
    else Line(title, shares[..|shares| - 1]) + (if |shares| == 1 then " " else " + ") + Format.Decimal(shares[|shares| - 1], 2)
  }

  method Usage()
    ensures false
  {
    var _ := Console.WriteErrorLine("usage: split-bill [TITLE CENTS PEOPLE]");
    Env.Exit(64);
  }

  method Client(title: string, cents: string, people: string) {
    var c, p := Parse.Nat(cents), Parse.Nat(people);
    if c.Failure? || p.Failure? || p.value == 0 {
      Usage();
    }
    var url := Env.Get("BILLS_URL");
    var shares := AskForShares(Service(url.GetOr("http://127.0.0.1:8080")), NewBill(title, c.value, p.value));
    if shares.Failure? {
      var _ := Console.WriteErrorLine("split-bill: " + Describe(shares.error));
      Env.Exit(1);
    }
    var _ := Console.WriteLine(Line(title, shares.value));
  }

  method Main()
    decreases *
  {
    var arguments := Env.Args();
    if |arguments| == 3 {
      Client(arguments[0], arguments[1], arguments[2]);
    } else if |arguments| != 0 {
      Usage();
    } else {
      var file := Env.Get("DATABASE");
      var db := Sqlite.Open(file.GetOr("bills.db"));
      Web.StartWith(BillApi.BillApp, db);
    }
  }
}
