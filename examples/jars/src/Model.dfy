// The jars, and what was taken out of them. The page and the program both use this; nothing in it knows of either.
module JarsModel {
  import opened Std.Wrappers
  import Plus.Format
  import Plus.Parse
  import Plus.Text

  datatype {:json} Jar = Home | Food | Travel | Health | Fun | Gifts

  const AllJars := [Home, Food, Travel, Health, Fun, Gifts]

  datatype {:json} NewEntry = NewEntry(
    // 2026-12-30
    {:between 10, 10}
    day: string,

    jar: Jar,

    {:between 1, 100_000_000}
    cents: nat,

    {:between 1, 60}
    what: string)

  datatype {:json} Entry = Entry(
    id: nat,

    {:between 10, 10}
    day: string,

    jar: Jar,

    {:between 1, 100_000_000}
    cents: nat,

    {:between 1, 60}
    what: string)
  {
    function In(month: string): bool { Text.StartsWith(day, month) }
  }

  // What each month puts into a jar.
  datatype {:json} Fill = Fill(jar: Jar, cents: nat)

  datatype {:json} Book = Book(entries: seq<Entry>, fills: seq<Fill>)

  const Fresh := Book([], [Fill(Home, 60000), Fill(Food, 40000), Fill(Travel, 12000), Fill(Health, 8000), Fill(Fun, 10000), Fill(Gifts, 5000)])

  // ---------------------------------------------------------------- sums

  // What was taken out of this jar in a month such as "2026-12".
  function Spent(entries: seq<Entry>, month: string, jar: Jar): nat {
    if entries == [] then 0
    else
      var last := entries[|entries| - 1];
      Spent(entries[..|entries| - 1], month, jar) + if last.jar == jar && last.In(month) then last.cents else 0
  } by method {
    var sum := 0;
    for i := 0 to |entries|
      invariant sum == Spent(entries[..i], month, jar)
    {
      assert entries[..i + 1][..i] == entries[..i];
      if entries[i].jar == jar && entries[i].In(month) { sum := sum + entries[i].cents; }
    }
    assert entries[..|entries|] == entries;
    return sum;
  }

  function SpentInAll(entries: seq<Entry>, month: string): nat {
    if entries == [] then 0
    else SpentInAll(entries[..|entries| - 1], month) + if entries[|entries| - 1].In(month) then entries[|entries| - 1].cents else 0
  } by method {
    var sum := 0;
    for i := 0 to |entries|
      invariant sum == SpentInAll(entries[..i], month)
    {
      assert entries[..i + 1][..i] == entries[..i];
      if entries[i].In(month) { sum := sum + entries[i].cents; }
    }
    assert entries[..|entries|] == entries;
    return sum;
  }

  // Not a cent is lost, and none is counted twice.
  lemma JarsAddUp(entries: seq<Entry>, month: string)
    ensures SpentInAll(entries, month) == Spent(entries, month, Home) + Spent(entries, month, Food) + Spent(entries, month, Travel)
                                          + Spent(entries, month, Health) + Spent(entries, month, Fun) + Spent(entries, month, Gifts)
  {
  }

  function FillOf(fills: seq<Fill>, jar: Jar): nat {
    if fills == [] then 0 else if fills[0].jar == jar then fills[0].cents else FillOf(fills[1..], jar)
  }

  function FillOfAll(fills: seq<Fill>): nat {
    FillOf(fills, Home) + FillOf(fills, Food) + FillOf(fills, Travel) + FillOf(fills, Health) + FillOf(fills, Fun) + FillOf(fills, Gifts)
  }

  // How high the jar is filled, out of `height`. It never flows over, and is empty when nothing is left.
  function Level(fill: nat, spent: nat, height: nat): (level: nat)
    ensures level <= height
    ensures spent == 0 < fill ==> level == height
    ensures spent >= fill ==> level == 0
  {
    if spent >= fill then 0
    else ShareFits(fill - spent, fill, height); (fill - spent) * height / fill
  }

  lemma ShareFits(part: nat, whole: nat, height: nat)
    requires part <= whole && whole > 0
    ensures 0 <= part * height / whole <= height
    ensures part == whole ==> part * height / whole == height
  {
    var share, rest := part * height / whole, part * height % whole;
    assert part * height == whole * share + rest;
    assert part * height <= whole * height by { MoreIsMore(part, whole, height); }
    if share > height { MoreIsMore(height + 1, share, whole); assert whole * share >= whole * height + whole; }
    if part == whole && share < height { MoreIsMore(share + 1, height, whole); }
    if share < 0 { MoreIsMore(share, -1, whole); }
  }

  lemma MoreIsMore(a: int, b: int, times: nat)
    requires a <= b
    ensures a * times <= b * times
  {
    if times > 0 { MoreIsMore(a, b, times - 1); assert a * times == a * (times - 1) + a && b * times == b * (times - 1) + b; }
  }

  // ---------------------------------------------------------------- changes

  // Each entry can be found by its id.
  ghost predicate HaveOwnIds(entries: seq<Entry>) { forall i, j :: 0 <= i < j < |entries| ==> entries[i].id != entries[j].id }

  function NextId(entries: seq<Entry>): (id: nat)
    ensures forall entry <- entries :: entry.id < id
  {
    if entries == [] then 1
    else
      var rest, last := NextId(entries[..|entries| - 1]), entries[|entries| - 1];
      assert forall entry <- entries :: entry == last || entry in entries[..|entries| - 1];
      if last.id < rest then rest else last.id + 1
  } by method {
    id := 1;
    for i := 0 to |entries|
      invariant id == NextId(entries[..i])
    {
      assert entries[..i + 1][..i] == entries[..i];
      if entries[i].id >= id { id := entries[i].id + 1; }
    }
    assert entries[..|entries|] == entries;
  }

  function Added(entries: seq<Entry>, entry: NewEntry): (all: seq<Entry>)
    ensures HaveOwnIds(entries) ==> HaveOwnIds(all)
    ensures forall month :: Spent(all, month, entry.jar) == Spent(entries, month, entry.jar) + if Text.StartsWith(entry.day, month) then entry.cents else 0
    ensures forall month, jar :: jar != entry.jar ==> Spent(all, month, jar) == Spent(entries, month, jar)
  {
    var more := Entry(NextId(entries), entry.day, entry.jar, entry.cents, entry.what);
    assert (entries + [more])[..|entries|] == entries;
    entries + [more]
  }

  function Removed(entries: seq<Entry>, id: nat): (rest: seq<Entry>)
    ensures forall entry :: entry in rest <==> entry in entries && entry.id != id
  {
    if entries == [] then []
    else
      assert entries == [entries[0]] + entries[1..];
      (if entries[0].id == id then [] else [entries[0]]) + Removed(entries[1..], id)
  } by method {
    rest := [];
    for i := |entries| downto 0
      invariant rest == Removed(entries[i..], id)
    {
      if entries[i].id != id { rest := [entries[i]] + rest; }
    }
  }

  function Filled(fills: seq<Fill>, jar: Jar, cents: nat): (all: seq<Fill>)
    ensures FillOf(all, jar) == cents
    ensures forall other :: other != jar ==> FillOf(all, other) == FillOf(fills, other)
  {
    if fills == [] then [Fill(jar, cents)]
    else if fills[0].jar == jar then [Fill(jar, cents)] + fills[1..]
    else [fills[0]] + Filled(fills[1..], jar, cents)
  }

  // Those of a file. What is there already, as it was exported, does not come twice.
  function Merged(entries: seq<Entry>, more: seq<Entry>): (all: seq<Entry>)
    ensures HaveOwnIds(entries) ==> HaveOwnIds(all)
    decreases |more|
  {
    if more == [] then entries
    else
      var it := more[0];
      Merged(if it in entries then entries else Added(entries, NewEntry(it.day, it.jar, it.cents, it.what)), more[1..])
  }

  // A file that was exported changes nothing when it is imported.
  lemma KnownEntriesStay(entries: seq<Entry>, more: seq<Entry>)
    requires forall entry <- more :: entry in entries
    ensures Merged(entries, more) == entries
  {
  }

  // ---------------------------------------------------------------- words

  function Name(jar: Jar): string {
    match jar case Home => "Home" case Food => "Food" case Travel => "Travel" case Health => "Health" case Fun => "Fun" case Gifts => "Gifts"
  }

  function Money(cents: int): string { Format.Decimal(cents, 2) }

  // What somebody typed: 12, 12.5 or 12,50.
  function Cents(text: string): Option<nat> {
    var read := match Parse.Decimal(text, 2) case Success(n) => Success(n) case Failure(_) => Parse.Decimal(Text.Replace(text, ",", "."), 2);
    match read
    case Success(n) => if 1 <= n <= 100_000_000 then Some(n) else None
    case Failure(_) => None
  }

  lemma MoneyIsRead(cents: nat)
    requires 1 <= cents <= 100_000_000
    ensures Cents(Money(cents)) == Some(cents)
  {
    Format.ParseDecimal(cents, 2);
  }

  // Months are counted from the beginning of the year 0, so that one more is the next one.
  function MonthOf(year: int, month: int): nat { if year >= 0 && 1 <= month <= 12 then year * 12 + month - 1 else 0 }
  function MonthCode(month: nat): string { Format.Fixed(month / 12, 4) + "-" + Format.Fixed(month % 12 + 1, 2) }
  function MonthName(month: nat): string {
    ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][month % 12] + " " + Format.Nat(month / 12)
  }
}
