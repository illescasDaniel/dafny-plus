// Written by derive, from the datatypes in Model.dfy. Change those, and run it again.
module JarsModelDerived {
  import opened Std.Wrappers
  import opened JarsModel
  import S = Plus.Schema

  const JarNames := [("home", Jar.Home), ("food", Jar.Food), ("travel", Jar.Travel), ("health", Jar.Health), ("fun", Jar.Fun), ("gifts", Jar.Gifts)]

  function JarSchema(): S.Schema<Jar> { S.Choice(JarNames) }

  lemma JarSchemaIsCorrect()
    ensures S.Correct(JarSchema())
  {
    S.ChoiceIsCorrect(JarNames);
  }

  function NewEntrySchema(): S.Schema<NewEntry> {
    S.Object4(
      "NewEntry",
      S.Required("day", S.StringsBetween(10, 10), (x: NewEntry) => x.day),
      S.Required("jar", JarSchema(), (x: NewEntry) => x.jar),
      S.Required("cents", S.NatsBetween(1, 100_000_000), (x: NewEntry) => x.cents),
      S.Required("what", S.StringsBetween(1, 60), (x: NewEntry) => x.what),
      (day, jar, cents, what) => NewEntry.NewEntry(day, jar, cents, what))
  }

  lemma NewEntrySchemaIsCorrect()
    ensures S.Correct(NewEntrySchema())
  {
    assert S.CorrectFields(S.One("day", S.StringsBetween(10, 10), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 10, 10);
      S.OneIsCorrect("day", S.StringsBetween(10, 10), Option.None, "");
    }
    assert S.CorrectFields(S.One("jar", JarSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      JarSchemaIsCorrect();
      S.OneIsCorrect("jar", JarSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("cents", S.NatsBetween(1, 100_000_000), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(1, 100_000_000);
      S.OneIsCorrect("cents", S.NatsBetween(1, 100_000_000), Option.None, "");
    }
    assert S.CorrectFields(S.One("what", S.StringsBetween(1, 60), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 60);
      S.OneIsCorrect("what", S.StringsBetween(1, 60), Option.None, "");
    }
    S.Object4IsCorrect(
      "NewEntry",
      S.Required("day", S.StringsBetween(10, 10), (x: NewEntry) => x.day),
      S.Required("jar", JarSchema(), (x: NewEntry) => x.jar),
      S.Required("cents", S.NatsBetween(1, 100_000_000), (x: NewEntry) => x.cents),
      S.Required("what", S.StringsBetween(1, 60), (x: NewEntry) => x.what),
      (day, jar, cents, what) => NewEntry.NewEntry(day, jar, cents, what));
  }

  function EntrySchema(): S.Schema<Entry> {
    S.Object5(
      "Entry",
      S.Required("id", S.Nats(), (x: Entry) => x.id),
      S.Required("day", S.StringsBetween(10, 10), (x: Entry) => x.day),
      S.Required("jar", JarSchema(), (x: Entry) => x.jar),
      S.Required("cents", S.NatsBetween(1, 100_000_000), (x: Entry) => x.cents),
      S.Required("what", S.StringsBetween(1, 60), (x: Entry) => x.what),
      (id, day, jar, cents, what) => Entry.Entry(id, day, jar, cents, what))
  }

  lemma EntrySchemaIsCorrect()
    ensures S.Correct(EntrySchema())
  {
    assert S.CorrectFields(S.One("id", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("id", S.Nats(), Option.None, "");
    }
    assert S.CorrectFields(S.One("day", S.StringsBetween(10, 10), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 10, 10);
      S.OneIsCorrect("day", S.StringsBetween(10, 10), Option.None, "");
    }
    assert S.CorrectFields(S.One("jar", JarSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      JarSchemaIsCorrect();
      S.OneIsCorrect("jar", JarSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("cents", S.NatsBetween(1, 100_000_000), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.NatsBetweenIsCorrect(1, 100_000_000);
      S.OneIsCorrect("cents", S.NatsBetween(1, 100_000_000), Option.None, "");
    }
    assert S.CorrectFields(S.One("what", S.StringsBetween(1, 60), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.BetweenIsCorrect(0, 0, 1, 60);
      S.OneIsCorrect("what", S.StringsBetween(1, 60), Option.None, "");
    }
    S.Object5IsCorrect(
      "Entry",
      S.Required("id", S.Nats(), (x: Entry) => x.id),
      S.Required("day", S.StringsBetween(10, 10), (x: Entry) => x.day),
      S.Required("jar", JarSchema(), (x: Entry) => x.jar),
      S.Required("cents", S.NatsBetween(1, 100_000_000), (x: Entry) => x.cents),
      S.Required("what", S.StringsBetween(1, 60), (x: Entry) => x.what),
      (id, day, jar, cents, what) => Entry.Entry(id, day, jar, cents, what));
  }

  function FillSchema(): S.Schema<Fill> {
    S.Object2(
      "Fill",
      S.Required("jar", JarSchema(), (x: Fill) => x.jar),
      S.Required("cents", S.Nats(), (x: Fill) => x.cents),
      (jar, cents) => Fill.Fill(jar, cents))
  }

  lemma FillSchemaIsCorrect()
    ensures S.Correct(FillSchema())
  {
    assert S.CorrectFields(S.One("jar", JarSchema(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      JarSchemaIsCorrect();
      S.OneIsCorrect("jar", JarSchema(), Option.None, "");
    }
    assert S.CorrectFields(S.One("cents", S.Nats(), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      S.OneIsCorrect("cents", S.Nats(), Option.None, "");
    }
    S.Object2IsCorrect(
      "Fill",
      S.Required("jar", JarSchema(), (x: Fill) => x.jar),
      S.Required("cents", S.Nats(), (x: Fill) => x.cents),
      (jar, cents) => Fill.Fill(jar, cents));
  }

  function BookSchema(): S.Schema<Book> {
    S.Object2(
      "Book",
      S.Required("entries", S.ListOf(EntrySchema()), (x: Book) => x.entries),
      S.Required("fills", S.ListOf(FillSchema()), (x: Book) => x.fills),
      (entries, fills) => Book.Book(entries, fills))
  }

  lemma BookSchemaIsCorrect()
    ensures S.Correct(BookSchema())
  {
    assert S.CorrectFields(S.One("entries", S.ListOf(EntrySchema()), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      EntrySchemaIsCorrect();
      S.ListOfIsCorrect(EntrySchema(), Option.None);
      S.OneIsCorrect("entries", S.ListOf(EntrySchema()), Option.None, "");
    }
    assert S.CorrectFields(S.One("fills", S.ListOf(FillSchema()), Option.None, "")) by {
      S.SimpleSchemasAreCorrect();
      FillSchemaIsCorrect();
      S.ListOfIsCorrect(FillSchema(), Option.None);
      S.OneIsCorrect("fills", S.ListOf(FillSchema()), Option.None, "");
    }
    S.Object2IsCorrect(
      "Book",
      S.Required("entries", S.ListOf(EntrySchema()), (x: Book) => x.entries),
      S.Required("fills", S.ListOf(FillSchema()), (x: Book) => x.fills),
      (entries, fills) => Book.Book(entries, fills));
  }
}
