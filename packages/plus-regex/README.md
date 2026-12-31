<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-regex</h1>

<p align="center"><b>Regular expressions that are proved to find what the pattern means, and that no pattern can make slow.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
</p>

<!-- from packages/plus-regex/tests/ReadmeTests.dfy -->
```dafny
method Hosts(text: string) returns (hosts: Result<seq<string>, string>) {
  var address :- Regex.Parse(@"(?<user>[\w.]+)@(?<host>[\w.]+)");
  var all := address.All(text);
  return Success(seq(|all|, i requires 0 <= i < |all| => all[i].Named("host")));
}

method Hide(text: string) returns (hidden: Result<string, string>) {
  var address :- Regex.Parse(@"(?<user>[\w.]+)@(?<host>[\w.]+)");
  return Success(address.ReplaceWith(text, (m: Regex.Match) => "***@" + m.Named("host")));
}
```

`Find`, `All`, `Matches`, `IsIn`, `Replace`, `Split`, groups with names, `*?`, `\b`, `(?i)`: [all of it](src/Regex.md).

## Why another one

**A pattern cannot hang the program.** With `(a+)+$` and thirty times `a` and a `!`, the usual libraries try every way to divide the letters: thirty more letters, and it is a thousand million times as long.
Sites have gone down for it. Here one search looks at each character once, whatever the pattern is, so it can even come from a user, when the text has [a limit](src/Regex.md#patterns-and-texts-of-strangers).

**What is found is what the pattern means.** The meaning is a definition of some lines, which says in which order the ways to match are tried, as in Perl, Python and JavaScript. What runs is something else, a table made from the pattern.
It is proved that both find the same match with the same groups, for every pattern and every text.

**It is fast enough.** On 4 MB of text mostly 1.3 to 6 times faster than the library of Go, which promises the same, sometimes faster and sometimes slower than Python's, and slower than those of .NET and Node. [Measured](../../docs/benchmarks.md#regular-expressions-and-formats).

Left out, with a message: looking ahead and back, and `\1`, for which no fast way is known; `\p{L}`.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
