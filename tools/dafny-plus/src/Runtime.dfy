// `dafny-plus build` puts the sequences of ../runtime/Sequences.cs in place of those that `dafny translate` writes into each program. Why,
// and that they are trusted: see there. With another version of Dafny nothing is replaced: the program is slower, and right.
module ToolRuntime {
  import opened Std.Wrappers
  import Plus.Hash
  import Plus.Hex
  import Plus.Text
  import Plus.Utf8

  const Begins := "  public interface ISequence<out T> : IEnumerable<T> {\n"
  const Ends := "  public interface IPair<out A, out B> {\n"
  // What is between them in Dafny 4.11.
  const Known := "d51792987f13f9f8f8cb9a9d18c92ca897cb114dcf5b9eb3a36eab77e0a520b1"

  // In a new array .NET has zeros already. Anything else it writes faster than a loop.
  const Loop := "      for (int i0 = 0; i0 < s0; i0++) {\n        a[i0] = z;\n      }\n"
  const Fill := "      if (!System.Collections.Generic.EqualityComparer<T>.Default.Equals(z, default(T))) { System.Array.Fill(a, z); }\n"

  // Sequences.cs ends the namespace that it is put into. The rest of that needs what it had at its top.
  const Again := "namespace Dafny {\n  using System.Collections.Generic;\n  using System.Collections.Immutable;\n  using System.Linq;\n"

  // None when this is not the runtime of Dafny 4.11. `sequences` is the text of Sequences.cs.
  method WithSequences(code: string, sequences: string) returns (r: Option<string>) {
    var from, to := Text.Find(code, Begins), Text.Find(code, Ends);
    if from.None? || to.None? || !(from.value <= to.value <= |code|) { return None; }
    var hash := Hash.Sha256(Utf8.Encode(code[from.value..to.value]));
    if Hex.OfBytes(hash) != Known { return None; }
    return Some(Text.Replace(code[..from.value], Loop, Fill)
                + "}\n" + sequences + Again + Text.Replace(code[to.value..], Loop, Fill));
  }
}
