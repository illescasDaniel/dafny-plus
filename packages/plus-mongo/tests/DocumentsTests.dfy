module DocumentsTests {
  import opened Std.Wrappers
  import opened Plus.Json
  import S = Plus.Schema
  import opened Plus.Documents

  const Title := At("title", S.Strings())
  const Year := At("year", S.Ints())
  const Tags := At("tags", S.ListOf(S.Strings()))

  function J(text: string): Json { match Parse(text) case Success(json) => json case Failure(_) => Null }

  method Same(condition: Condition, text: string) { expect condition.ToJson() == J(text), Write(condition.ToJson()); }

  method {:test} Conditions() {
    Same(Always, "{}");
    Same(Title.Is("Emma"), "{\"title\":{\"$eq\":\"Emma\"}}");
    // What a user writes stays a text.
    Same(Title.Is("{\"$gt\":\"\"}"), "{\"title\":{\"$eq\":\"{\\\"$gt\\\":\\\"\\\"}\"}}");
    Same(Year.AtLeast(1800).AndAlso(Year.Below(1900)), "{\"$and\":[{\"year\":{\"$gte\":1800}},{\"year\":{\"$lt\":1900}}]}");
    Same(Always.AndAlso(Year.Above(1)), "{\"year\":{\"$gt\":1}}");
    Same(Year.AtMost(1).OrElse(Year.IsNull()), "{\"$or\":[{\"year\":{\"$lte\":1}},{\"year\":{\"$eq\":null}}]}");
    Same(Not(Year.IsThere()), "{\"$nor\":[{\"year\":{\"$exists\":true}}]}");
    Same(Year.OneOf([1, 2]), "{\"year\":{\"$in\":[1,2]}}");
    Same(Has(Tags, S.Strings(), "new"), "{\"tags\":{\"$elemMatch\":{\"$eq\":\"new\"}}}");
    Same(Contains(Title, "a.b\n\U{E9}"), "{\"title\":{\"$regex\":\"(?i)a\\\\.b\\\\x0A\U{E9}\"}}");
    Same(And([]), "{\"$expr\":true}");
    Same(Or([]), "{\"$expr\":false}");
    Same(StartsWith(Title, "^"), "{\"title\":{\"$regex\":\"^\\\\^\"}}");
    expect At("address", S.Strings()).Inside(At("city", S.Strings())).name == "address.city";
  }

  method {:test} Changes() {
    var changes := ChangesJson([Title.To("a"), Year.Increase(2), Tags.Remove(), Year.Inside(Year).To(3), Add(Tags, S.Strings(), "x")]);
    expect changes == J("{\"$set\":{\"title\":\"a\",\"year.year\":3},\"$inc\":{\"year\":2},\"$unset\":{\"tags\":\"\"},\"$push\":{\"tags\":{\"$each\":[\"x\"]}}}"), Write(changes);
    // Whatever somebody writes stays one item, and a step is what it is in the program.
    changes := ChangesJson([AddNew(At("list", S.ListOf(S.Anything())), S.Anything(), J("{\"$each\":[],\"$slice\":0}")), At("price", S.Decimals(2)).Increase(5), At("old", S.OptionOf(S.Decimals(1))).Increase(-1)]);
    expect changes == J("{\"$addToSet\":{\"list\":{\"$each\":[{\"$each\":[],\"$slice\":0}]}},\"$inc\":{\"price\":0.05,\"old\":-0.1}}"), Write(changes);
    expect OrderJson([Year.Descending(), Title.Ascending()]) == J("{\"year\":-1,\"title\":1}");
  }

  method {:test} Finds() {
    var all := Collection("books", S.Strings());
    var find := all.Where(Title.Is("a")).WhereSome(None, (year: int) => Year.Is(year)).Where(Year.Is(1)).OrderBy(Year.Ascending()).Limit(10).Skip(3).Limit(20);
    expect find.condition == And([Title.Is("a"), Year.Is(1)]) && find.limit == Some(7) && find.skip == 3;
    expect find.Skip(8).limit == Some(0);
  }

  method {:test} Values() {
    expect Ids().read(IdJson("65a1b2c3d4e5f60718293a4b")) == Success("65a1b2c3d4e5f60718293a4b");
    expect Ids().read(IdJson("65A1b2c3d4e5f60718293a4b")).Failure? && Ids().read(String("65a1b2c3d4e5f60718293a4b")).Failure?;
    expect Dates().read(DateJson(-5)) == Success(-5) && Dates().read(Number(5, 0)).Failure?;
    expect Blobs().read(BlobJson([0, 255])) == Success([0, 255]);
  }
}
