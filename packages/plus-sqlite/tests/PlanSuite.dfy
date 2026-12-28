// What plans should do in every database. plus-postgres/tests and plus-mysql/tests have a link to this file.
module Plus.PlanSuite {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Tables
  import opened Plans
  import Clock
  import Db
  import Format
  import S = Schema
  import Sql

  datatype Account = Account(id: nat, name: string, coins: int)

  const Id := Col("suite_accounts", "id", Nats()).Generated()
  const Name := Col("suite_accounts", "name", Texts()).Unique()
  const Coins := Col("suite_accounts", "coins", Ints())
  const Accounts: Table<Account> := Table3("suite_accounts",
    Id.From((a: Account) => a.id),
    Name.From((a: Account) => a.name),
    Coins.From((a: Account) => a.coins),
    make := (id, name, coins) => Account(id, name, coins))

  const Word := Col("suite_pairs", "word", Texts()).Key()
  const Meaning := Col("suite_pairs", "meaning", Texts()).Unique()
  const Pairs: Table<(string, string)> := Table2("suite_pairs",
    Word.From((p: (string, string)) => p.0),
    Meaning.From((p: (string, string)) => p.1),
    make := (word, meaning) => (word, meaning))

  function Balance(name: string): Plan<Account> { Find(Accounts.Where(Name.Is(name)), "There is no account of " + name + ".") }

  function Pay(from: string, to: string, coins: int): Plan<Account> {
    Balance(from).Then((payer: Account) =>
    Change(Accounts, [Coins.Increase(-coins)], Id.Is(payer.id)).Then((_: nat) =>
    Tell("paid", from).Then((_: ()) =>
    Balance(to).Then((payee: Account) =>
    Change(Accounts, [Coins.Increase(coins)], Id.Is(payee.id)).Then((_: nat) =>
    Balance(from).Then((payer: Account) =>
    Check(payer.coins >= 0, NotValid("Not enough coins.")).Map((_: ()) => payer)))))))
  }

  // A plan that only reads can be proved to.
  lemma AllAccountsOnlyReads()
    ensures OnlyReads(All(Accounts.OrderBy(Id.Ascending())))
  {
    AllOnlyReads(Accounts.OrderBy(Id.Ascending()));
  }

  // Larger ones too, from their parts.
  lemma BalanceAndCountOnlyRead(name: string)
    ensures OnlyReads(Pair(Balance(name), Count(From(Accounts))))
  {
    FindOnlyReads(Accounts.Where(Name.Is(name)), "There is no account of " + name + ".");
    CountOnlyReads(From(Accounts));
    AsksOnlyPair(Balance(name), Count(From(Accounts)), ChangesNothing);
  }

  method Coins_(db: Db.Database) returns (coins: seq<int>)
    decreases *
  {
    var all := Look(db, All(Accounts.OrderBy(Name.Ascending())));
    expect all.Success?, all;
    return seq(|all.value|, i requires 0 <= i < |all.value| => all.value[i].coins);
  }

  method Basics(db: Db.Database)
    decreases *
  {
    var ana := Perform(db, Insert(Accounts, Account(0, "Ana", 100)));
    expect ana.Success? && ana.value == Account(ana.value.id, "Ana", 100), ana;
    // Look finds out that it has to change something.
    var ben := Look(db, Balance("Ben").Instead((_: Reason) => Missing("nobody")));
    expect ben == Failure(Missing("nobody")), ben;
    var news;
    ben, news := PerformWith(Some(db), Tell("new", "Ben").Then((_: ()) => Insert(Accounts, Account(0, "Ben", 5))), true);
    expect ben.Success? && news == [News("new", "Ben")], (ben, news);
    // So nothing is left of what it added before it stopped, there either.
    var undone := Look(db, Insert(Accounts, Account(0, "Eva", 1)).Then((_: Account) => Balance("Nobody")));
    expect undone == Failure(Missing("There is no account of Nobody.")), undone;
    var eva := Look(db, Exists(Accounts.Where(Name.Is("Eva"))));
    expect eva == Success(false), eva;

    var taken := Perform(db, Insert(Accounts, Account(0, "Ana", 1)).IfTaken("The name is taken."));
    expect taken == Failure(Taken("The name is taken.")), taken;
    taken := Perform(db, Insert(Accounts, Account(0, "Ana", 1)));
    expect taken.Failure? && taken.error.Broken? && taken.error.error.Duplicate?, taken;

    var paid, told := PerformWith(Some(db), Pay("Ana", "Ben", 30), false);
    expect paid == Success(ana.value.(coins := 70)) && told == [News("paid", "Ana")], (paid, told);
    // A plan that stops leaves nothing behind, and tells nothing.
    paid, told := PerformWith(Some(db), Pay("Ana", "Ben", 71), false);
    expect paid == Failure(NotValid("Not enough coins.")) && told == [], (paid, told);
    paid, told := PerformWith(Some(db), Pay("Ana", "Eva", 1), false);
    expect paid == Failure(Missing("There is no account of Eva.")) && told == [], (paid, told);
    var coins := Coins_(db);
    expect coins == [70, 35], coins;

    var both := Look(db, Pair(Count(Accounts.Where(Coins.Above(50))), Exists(Accounts.Where(Coins.Above(500)))));
    expect both == Success((1, false)), both;
    var sum := Look(db, Measured(From(Accounts), SumOf(Coins)));
    expect sum == Success(105), sum;
    var none := Look(db, First(From(Accounts).Limit(0)));
    expect none == Success(None), none;
    var wrong := Look(db, Run([Sql.Code("nonsense")]));
    expect wrong.Failure? && wrong.error.Broken? && wrong.error.error.WrongStatement?, wrong;
  }

  method Many(db: Db.Database)
    decreases *
  {
    var rows := seq(1200, i requires 0 <= i < 1200 => Account(0, "many" + Format.Nat(i), 1));
    var added := Perform(db, InsertAll(Accounts, rows));
    expect added == Success(()), added;
    var one := Perform(db, InsertAll(Accounts, rows[..600] + [Account(0, "Ana", 1)]).Instead((_: Reason) => Missing("")));
    expect one.Failure?;
    var count := Look(db, Count(From(Accounts)));
    expect count == Success(1202), count;
    var gone := Perform(db, DeleteWhere(Accounts, Name.StartsWith("many")));
    expect gone == Success(1200), gone;
  }

  function Twice(n: int): Plan<int> { Done(2 * n) }

  // Long enough to need more stack than there is, if every item took some.
  method Long(db: Db.Database, numbers: seq<int>)
    requires numbers != []
    decreases *
  {
    var doubled := Look(db, ForEach(numbers, Twice));
    expect doubled.Success? && |doubled.value| == |numbers| && doubled.value[|numbers| - 1] == 2 * numbers[|numbers| - 1];
  }

  // From one item to the next with what is known so far, and nothing when there is nothing to change.
  method Steps(db: Db.Database)
    decreases *
  {
    var step := (coins: int, name: string) => Insert(Accounts, Account(0, name, coins)).Map((a: Account) => 2 * a.coins);
    var last := Perform(db, Fold(["f1", "f2", "f3"], 1, step));
    expect last == Success(8), last;
    var added := Look(db, All(Map(Accounts.Where(Name.StartsWith("f")).OrderBy(Name.Ascending()), (a: Account) => a.coins)));
    expect added == Success([1, 2, 4]), added;
    var gone := Perform(db, MustChange(DeleteWhere(Accounts, Name.StartsWith("f")), "Nothing there."));
    expect gone == Success(()), gone;
    gone := Perform(db, MustChange(DeleteWhere(Accounts, Name.StartsWith("f")), "Nothing there."));
    expect gone == Failure(Missing("Nothing there.")), gone;
    // Without a change to make, it is still known whether the row is there.
    var same := Perform(db, Pair(Change(Accounts, [], Name.Is("Ana")), Change(Accounts, [], Name.Is("Nobody"))));
    expect same == Success((1, 0)), same;
    // What would come out, without doing it.
    var would, silent := PerformWith(Some(db), Insert(Accounts, Account(0, "Nobody", 1)).Then((a: Account) => Tell("x", "y").As(a.name)), true, keeping := false);
    expect would == Success("Nobody") && silent == [], would;
    var page := Look(db, Paged(Accounts.OrderBy(Id.Ascending()).Limit(1), 2, 1));
    var many := Look(db, Count(Accounts.OrderBy(Id.Ascending())));
    expect page.Success? && many.Success? && page.value.page == 2 && page.value.total == page.value.pages == many.value, page;
    expect |page.value.items| == (if many.value >= 2 then 1 else 0), page;
    var empty := Look(db, Paged(Accounts.Where(Name.Is("Nobody")), 1, 10));
    expect empty == Success(S.Page([], 1, 1, 0)), empty;
    var late := Perform(db, MustChangeOr(Change(Accounts, [Coins.To(1)], Name.Is("Nobody")), Taken("late")));
    expect late == Failure(Taken("late")), late;
    var bytes := Look(db, Pair(RandomBytes(32), RandomBytes(32)));
    expect bytes.Success? && |bytes.value.0| == 32 && bytes.value.0 != bytes.value.1;
  }

  // Gets in somebody's way until the time is `until`, which is what the server says when it has to choose between two.
  function Unlucky(name: string, until: int): Plan<nat> {
    Insert(Accounts, Account(0, name, 1)).And(
    Tell("added", name).And(
    Now().Then((now: int) =>
    if now >= until then Count(Accounts.Where(Name.Is(name)))
    else WithDialect((dialect: Sql.Dialect) => Run([Sql.Code(Conflict(dialect))])))))
  }

  function Conflict(dialect: Sql.Dialect): string {
    if dialect.MySql? then "SIGNAL SQLSTATE '40001' SET MYSQL_ERRNO = 1213"
    else "DO $$ BEGIN RAISE EXCEPTION 'conflict' USING ERRCODE = '40001'; END $$"
  }

  // Tried again until it works, and then everything happened once, the news too.
  method Again(db: Db.Database)
    decreases *
  {
    if db.Dialect().Sqlite? { return; }   // one writer at a time: no conflicts of this kind
    var now := Clock.Now();
    var once, none := PerformWith(Some(db), Unlucky("lucky", now.unixMilliseconds + 60_000), false, 1);
    expect once.Failure? && once.error.Broken? && once.error.error.Conflict? && none == [], (once, none);
    now := Clock.Now();
    var more, news := PerformWith(Some(db), Unlucky("lucky", now.unixMilliseconds + 60), false, 1000);
    expect more == Success(1) && news == [News("added", "lucky")], (more, news);
    var gone := Perform(db, DeleteWhere(Accounts, Name.Is("lucky")));
    expect gone == Success(1), gone;
  }

  method Saving(db: Db.Database)
    decreases *
  {
    var plan := Save(Pairs, ("one", "1")).Then((_: ()) => Save(Pairs, ("one", "I"))).Then((_: ()) => All(From(Pairs)));
    var saved := Perform(db, plan);
    expect saved == Success([("one", "I")]), saved;
    // Another row has this value.
    saved := Perform(db, Save(Pairs, ("eins", "I")).Then((_: ()) => All(From(Pairs))));
    expect saved.Failure? && saved.error.Broken? && saved.error.error.Duplicate?, saved;
    var updated := Perform(db, Pair(Update(Pairs, ("one", "uno")), Update(Pairs, ("two", "dos"))));
    expect updated == Success((true, false)), updated;
    var keyless := Table1("suite_accounts", Name.From((name: string) => name), make := name => name);
    var refused := Perform(db, Save(keyless, "x"));
    expect refused.Failure?;
  }

  method All_(db: Db.Database)
    decreases *
  {
    var names := ["suite_accounts", "suite_pairs"];
    for i := 0 to |names| {
      var dropped := db.Run([Sql.Code("DROP TABLE IF EXISTS "), Sql.Name(names[i])]);
      expect dropped.Success?, dropped;
    }
    // Not in a plan: in MySQL, such a statement would end the transaction.
    var made := db.Run(CreateStatement(Accounts));
    expect made.Success?, made;
    made := db.Run(CreateStatement(Pairs));
    expect made.Success?, made;
    Basics(db);
    Many(db);
    Long(db, seq(100_000, i requires 0 <= i < 100_000 => i));
    Saving(db);
    Steps(db);
    Again(db);
  }
}
