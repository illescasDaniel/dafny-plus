// Made-up input of any size for the measurements, always the same for the same size.
module BenchInputs {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import opened Plus.Json
  import Plus.Format
  import Plus.Text

  datatype {:json} Item = Item(
    id: nat,
    {:between 1, 200} title: string,
    project: Option<string>,
    done: bool,
    {:time} created: int,
    size: nat)

  const Vocabulary := ["dafny", "proof", "loop", "sequence", "a", "of", "server", "table", "x", "lemma", "invariant"]

  // Something between 0 and `most` that looks like chance.
  function Mixed(i: nat, most: nat): nat { (i * 7919 + i / 13 * 104729 + 17) % (most + 1) }

  function Word(i: nat): string { Vocabulary[Mixed(i, |Vocabulary| - 1)] }

  // `n` characters at least of words, nine in a line.
  function Prose(n: nat): string {
    Text.Join(seq(n / 6 + 1, (i: nat) => if i % 9 == 8 then Word(i) + "\n" + Word(i + 1) else Word(i)), " ")
  }

  function World(n: nat): string {
    Text.Join(seq(n / 6 + 1, (i: nat) => if i % 3 == 0 then "ñandú" else if i % 3 == 1 then "日本語" else "😀 naïve"), " ")
  }

  function Item_(i: nat): Item {
    Item(i, Word(i) + " " + Word(i + 5) + " \"" + Word(i + 9) + "\"", if i % 3 == 0 then None else Some("p" + Format.Nat(i % 7)), i % 2 == 0,
         1766800000000 + i * 61_003, Mixed(i, 100_000))
  }

  function Items(n: nat): seq<Item> { seq(n, (i: nat) => Item_(i)) }

  function Numbers(n: nat): seq<int> { seq(n, (i: nat) => Mixed(i, 1_000_000)) }

  function Table(rows: nat, columns: nat): seq<seq<string>> {
    seq(rows, (r: nat) => seq(columns, (c: nat) => if (r + c) % 5 == 0 then Word(r + c) + ", " + Word(c) else Word(r + c)))
  }

  function Pairs(n: nat): seq<(string, string)> { seq(n, (i: nat) => ("name" + Format.Nat(i), Word(i) + " & " + Word(i + 1))) }

  // The object with `n` fields.
  function Wide(n: nat): Json { Object(seq(n, (i: nat) => ("name" + Format.Nat(i), OfInt(Mixed(i, 1000))))) }

  function Digits(n: nat): string { seq(n, (i: nat) => if i % 3 == 0 then '7' else if i % 3 == 1 then '1' else '4') }

  function Bytes(n: nat): seq<uint8> { seq(n, (i: nat) => Mixed(i, 255) as uint8) }
}
