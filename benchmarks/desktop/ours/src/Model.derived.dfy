// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module OrderModelDerived {
  import opened Std.Wrappers
  import opened OrderModel
  import S = Plus.Schema

  function ItemSchema(): S.Schema<Item> {
    S.Object3(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("name", S.Strings(), (x: Item) => x.name),
      S.Required("price", S.Decimals(2), (x: Item) => x.price),
      (id, name, price) => Item.Item(id, name, price))
  }

  lemma ItemSchemaIsCorrect()
    ensures S.Correct(ItemSchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("name", S.Strings(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("name", S.Strings(), Option.None, "");
    }
    assert S.CorrectFields(S.One("price", S.Decimals(2), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.DecimalsAreCorrect(2);
      S.OneIsCorrect("price", S.Decimals(2), Option.None, "");
    }
    S.Object3IsCorrect(
      "Item",
      S.Required("id", S.Nats(), (x: Item) => x.id),
      S.Required("name", S.Strings(), (x: Item) => x.name),
      S.Required("price", S.Decimals(2), (x: Item) => x.price),
      (id, name, price) => Item.Item(id, name, price));
  }

  function OrderSchema(): S.Schema<Order> {
    S.Object1(
      "Order",
      S.Required("items", S.ListOf(ItemSchema()), (x: Order) => x.items),
      (items) => Order.Order(items))
  }

  lemma OrderSchemaIsCorrect()
    ensures S.Correct(OrderSchema())
  {
    assert S.CorrectFields(S.One("items", S.ListOf(ItemSchema()), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      ItemSchemaIsCorrect();
      S.ListOfIsCorrect(ItemSchema(), Option.None);
      S.OneIsCorrect("items", S.ListOf(ItemSchema()), Option.None, "");
    }
    S.Object1IsCorrect(
      "Order",
      S.Required("items", S.ListOf(ItemSchema()), (x: Order) => x.items),
      (items) => Order.Order(items));
  }

  function TotalSchema(): S.Schema<Total> {
    S.Object2(
      "Total",
      S.Required("count", S.Nats(), (x: Total) => x.count),
      S.Required("sum", S.Decimals(2), (x: Total) => x.sum),
      (count, sum) => Total.Total(count, sum))
  }

  lemma TotalSchemaIsCorrect()
    ensures S.Correct(TotalSchema())
  {
    assert S.CorrectFields(S.One("count", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("count", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("sum", S.Decimals(2), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.DecimalsAreCorrect(2);
      S.OneIsCorrect("sum", S.Decimals(2), Option.None, "");
    }
    S.Object2IsCorrect(
      "Total",
      S.Required("count", S.Nats(), (x: Total) => x.count),
      S.Required("sum", S.Decimals(2), (x: Total) => x.sum),
      (count, sum) => Total.Total(count, sum));
  }
}
