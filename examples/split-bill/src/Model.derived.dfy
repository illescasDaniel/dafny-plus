// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module BillModelDerived {
  import opened Std.Wrappers
  import opened BillModel
  import S = Plus.Schema
  import T = Plus.Tables

  function NewBillSchema(): S.Schema<NewBill> {
    S.Object3(
      "NewBill",
      S.Required("title", S.StringsBetween(1, 100), (x: NewBill) => x.title),
      S.Required("cents", S.NatsBetween(1, 1_000_000), (x: NewBill) => x.cents),
      S.Required("people", S.Positives(100), (x: NewBill) => x.people),
      (title, cents, people) => NewBill.NewBill(title, cents, people))
  }

  lemma NewBillSchemaIsCorrect()
    ensures S.Correct(NewBillSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.BetweenIsCorrect(0, 0, 1, 100);
    S.OneIsCorrect("title", S.StringsBetween(1, 100), Option.None, "");
    S.NatsBetweenIsCorrect(1, 1_000_000);
    S.OneIsCorrect("cents", S.NatsBetween(1, 1_000_000), Option.None, "");
    S.PositivesIsCorrect(100);
    S.OneIsCorrect("people", S.Positives(100), Option.None, "");
    S.Object3IsCorrect(
      "NewBill",
      S.Required("title", S.StringsBetween(1, 100), (x: NewBill) => x.title),
      S.Required("cents", S.NatsBetween(1, 1_000_000), (x: NewBill) => x.cents),
      S.Required("people", S.Positives(100), (x: NewBill) => x.people),
      (title, cents, people) => NewBill.NewBill(title, cents, people));
  }

  function BillSchema(): S.Schema<Bill> {
    S.Object4(
      "Bill",
      S.Required("id", S.Nats(), (x: Bill) => x.id),
      S.Required("title", S.Strings(), (x: Bill) => x.title),
      S.Required("cents", S.Nats(), (x: Bill) => x.cents),
      S.Required("people", S.Positives(S.MostId), (x: Bill) => x.people),
      (id, title, cents, people) => Bill.Bill(id, title, cents, people))
  }

  lemma BillSchemaIsCorrect()
    ensures S.Correct(BillSchema())
  {
    S.SimpleSchemasAreCorrect();
    S.OneIsCorrect("id", S.Nats(), Option.None, "");
    S.OneIsCorrect("title", S.Strings(), Option.None, "");
    S.OneIsCorrect("cents", S.Nats(), Option.None, "");
    S.PositivesIsCorrect(S.MostId);
    S.OneIsCorrect("people", S.Positives(S.MostId), Option.None, "");
    S.Object4IsCorrect(
      "Bill",
      S.Required("id", S.Nats(), (x: Bill) => x.id),
      S.Required("title", S.Strings(), (x: Bill) => x.title),
      S.Required("cents", S.Nats(), (x: Bill) => x.cents),
      S.Required("people", S.Positives(S.MostId), (x: Bill) => x.people),
      (id, title, cents, people) => Bill.Bill(id, title, cents, people));
  }

  const BillId := T.Col("bills", "id", T.Nats()).Generated()
  const BillTitle := T.Col("bills", "title", T.Texts())
  const BillCents := T.Col("bills", "cents", T.Nats())
  const BillPeople := T.Col("bills", "people", T.Positives())
  const Bills: T.Table<Bill> := T.Table4(
    "bills",
    BillId.From((x: Bill) => x.id),
    BillTitle.From((x: Bill) => x.title),
    BillCents.From((x: Bill) => x.cents),
    BillPeople.From((x: Bill) => x.people),
    (id, title, cents, people) => Bill.Bill(id, title, cents, people))

  lemma BillsIsCorrect()
    ensures T.CorrectFields(Bills.fields)
  {
    T.SimpleTypesAreCorrect();
    T.Table4IsCorrect(
      "bills",
      BillId.From((x: Bill) => x.id),
      BillTitle.From((x: Bill) => x.title),
      BillCents.From((x: Bill) => x.cents),
      BillPeople.From((x: Bill) => x.people),
      (id, title, cents, people) => Bill.Bill(id, title, cents, people));
  }
}
