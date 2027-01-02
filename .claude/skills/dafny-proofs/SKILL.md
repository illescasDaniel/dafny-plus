---
name: dafny-proofs
description: Write Dafny specifications, lemmas and loops that verify and stay verified, and code that is fast when compiled to C#. Use when a Dafny proof fails, times out or passes only sometimes, when writing a verified function or loop, or when a compiled Dafny program is slow or overflows the stack.
---

# Dafny proofs that hold, and code that is fast

For Dafny 4.11 with the C# backend. Each rule comes from a failure in this repository.

## Find out what is wrong first

```bash
dafny verify --standard-libraries --unicode-char --filter-symbol NAME --verification-time-limit 10 FILE.dfy   # one symbol
dafny verify ... --log-format text FILE.dfy        # which assertion batch is slow, and which assertions are in it
dafny measure-complexity --mutations 6 --random-seed 7 --verification-time-limit 12 ... FILE.dfy              # is it stable?
```

- **Fails quickly**: a fact is missing, or the claim is false. Try the claim on small values first (a `{:test}` with `expect`).
- **Times out**: the solver has too much in front of it. Make the proof smaller; do not raise the limit.
- **Passes sometimes**: the same as a timeout, only later. A proof that needs luck fails in CI. `dafny-plus verify --seeds 5 FILE`
  tries it with other seeds and lists those that failed once or are slow, in any project with dafny-plus. It helps to move the inner loop into a method of its own with a small contract.

Never use `assume`, `{:axiom}` or `{:verify false}` to get past a proof, except for `assume` while you search, and remove it.

## Find the missing fact

1. Put `assert` before the point that fails: first the claim, then what it follows from, then what that follows from. The first
   one that fails is the gap.
2. Typical gaps:
   - **sequences**: `assert xs[..i + 1] == xs[..i] + [xs[i]];` and `assert xs == xs[..i] + xs[i..];`
   - **recursion**: call the lemma for the smaller case. `F(a + b)` needs induction over `a`.
   - **a quantifier that is not used**: name an instance, `assert P(xs[i]);`
   - **an `exists`**: name the witness, `assert P(i);`
   - **two lambdas** are never equal for the solver, not even two that look the same. Use a named function.
3. Turn what helped into a lemma with a name, and delete the other asserts.

## Keep proofs stable

- **One idea per lemma.** Ten lemmas of three lines are cheap; one of thirty lines is a lottery.
- `assert X by { ... }` keeps the facts inside away from the rest.
- **Hide what does not matter:** `hide F, G;` at the top of a lemma stops the solver from unfolding them; `reveal F();` for the
  place that needs it. This is the best cure for definitions that are large tables or call each other. A long text or list in a `const` is such a table too, also where a method
  only hands it on: with one of 10 kB the proof took 20 s, and was no longer slow after `hide M.Text;`. `opaque const` hides it from everybody, also from proofs of others that need what is in it.
- **A change of a contract** can break proofs in files that need it: `dafny-plus verify --users FILE` proves those too.
- **Mutually recursive functions**: the solver unfolds all of them at once. One lemma for each step, and call only those.
- **A step on its own:** when a recursive function has many branches, write a lemma `OneStep` whose `requires` are the results of all its parts, with an empty body, and call it from a proof in which the function is hidden.
- **Texts put together** (`"<" + (name + (rest))`): one lemma for the equality, without anything else in it. With the text and the reader in one proof, the solver tries to divide each at every place.
- **Nonlinear arithmetic and bit vectors** go into a lemma of their own, with integers as parameters and no sequences.
  `Std.Arithmetic` has lemmas for division and remainders.
- A long `match` with a proof in each case: a lemma per case.
- **Facts about a large table**: write it as opaque functions of some 50 leaves, trees of `if`s over `uint32`, and one generated lemma for each fact and each part. Several `assert ... by { reveal ... }` in one lemma are one problem for the solver, and time out
  together where each takes a second. No `/` and `%` on what comes out of the table: two tables instead of two numbers in one.
- **Glue between modules with rich contracts**, such as a long method with a `match` over many steps: begin with `hide *;` and reveal what it needs. It went from a timeout at 60 s to 2 s.
- **Luck:** a new proof about recursive functions can pass and fail with the next solver seed. Try each new file with `dafny-plus verify --seeds 5 FILE`.
  When one fails: leave out of the lemma what it does not need, then `dafny measure-complexity --isolate-assertions --filter-symbol NAME`. When each assertion passes alone,
  write `lemma {:isolate_assertions} Name(...)`, and `hide F, G;` for functions that other lemmas say enough about. A nonlinear product gets a name first: `var part := up * n;`. A sum of sequences becomes a parameter,
  `requires all == before + Encode(s)`, so that the conclusion speaks of `all`; this alone repaired two lemmas.
- **No trigger** for a quantifier with `i as nat` in it: give what it says a name, as a predicate over `nat`.
- A quantifier in a contract: write its trigger so that callers have it, or offer a lemma for one element.

## Loops for functions: `by method`

A recursive function is the specification. On long input its compiled form overflows the stack, or takes quadratic time, since
`xs[1..]` copies. Give it a loop:

```dafny
module Example {
  // How many of them are true.
  function Count(xs: seq<bool>): nat {
    if |xs| == 0 then 0 else Count(xs[..|xs| - 1]) + (if xs[|xs| - 1] then 1 else 0)
  } by method {
    var n := 0;
    for i := 0 to |xs|
      invariant n == Count(xs[..i])
    {
      assert xs[..i + 1][..i] == xs[..i];
      if xs[i] { n := n + 1; }
    }
    assert xs[..|xs|] == xs;
    return n;
  }
}
```

- Recursion from the end (`xs[..|xs| - 1]`) fits a loop from the start. For recursion from the front, the invariant is about the
  rest: `done + F(xs[i..]) == F(xs)`.
- A variable that only the proof needs is `ghost var`. Otherwise it is computed, and can be the slow part itself.
- **Two functions that call each other are no loop**, so a list with 100,000 elements overflows the stack. Give the function for the list a parameter, how to read one element, `read: uint32 --> Read<X>`, with a ghost predicate that says what it does.
  Then the list is a loop, and only things in each other are a recursion, which a `depth` limits. `Elements` in `Plus.Xml` is one.
  A loop `by method` inside of such a circle fails with "decreases clause might not decrease": the function value is the way out there too.
- **Over the items of a tree**, where items are trees again, `F(items, n)` for the first n is called with the same arguments in the last step of the loop, which is no decrease either. Say one step less in the
  invariant, and the step in an assertion: `invariant now == if k == 0 then start else Step(items[k - 1], F(items, k - 1))`, then `assert now == F(items, k);`. `Xml.WalkAll` is one.
- **"What remains from place i"** as the function of a loop that goes forward, `F(items, i)` with `decreases |items| - i`, needs fewer hints than "the first n".
- **`cond && F(i + 1)` and `cond || F(i + 1)` are recursion**, and overflow the stack after some ten thousand elements. `if cond then F(i + 1) else false` is a loop.
- **A wrong result:** when a branch adds to a list, `[x] + F(rest)`, the compiler of 4.11 makes a loop of it, and forgets what was added in a `match` that is behind an `else`. Put the `match` first, or into a function of its own. The proof does not see it.
- `scripts/check-compiled.py` of dafny-plus reads the C# of the packages and names both, lost results and recursion. Run it after each new recursive function.
- Lists of lists in a datatype: Dafny does not see that what is in them is smaller. A `depth` parameter that decreases is the short way.
- `{:tailrecursion}` with an accumulator also gives a loop, when the last thing done is the call.

## Fast code

Measure first: `benchmarks/functions` of dafny-plus times a function at three sizes. A time that grows faster than the input is the
first thing to repair. What was slow, in the order of what it cost here:

| Slow in the C# of Dafny 4.11 | Instead |
|---|---|
| slices in recursion or in a loop, `F(s[1..])`, `xs[i..]`: each one is a copy, so the time is quadratic | a loop with an index `by method`; slices only in `ghost` code |
| `acc := acc + [x]` for each element | a `Plus.Buffers.Buffer`: `Put` in the loop, `Contents` at the end |
| an index of type `int` or `nat`: a `BigInteger` for each step | `for i: uint32 := 0 to n`, with `n` from `Buffers.Size(s)`; `n as int == \|s\|` is known |
| `forall x <- xs :: P(x)` and `exists` in compiled code: first makes a set of all elements | a predicate with a loop `by method` |
| a `const` of a module, used in a loop: computed again at **each** use, a table too | `dafny-plus build` repairs this one; otherwise a `var` before the loop, or, for a large table, a tree of `if`s: a `match` is one comparison after the other in C# |
| a number of more than 64 bits in a loop: parsed from text at each use | a `var` before the loop |
| `const Most := 4096`, compared with a `uint32` in a loop: an `int`, so a `BigInteger` at each step, a quarter of the time of a scan | `const Most: uint32 := 4096`, and `Most as int` in the proof |
| a text such as `"true"` in a loop: made again at each use | `dafny-plus build` repairs this one; otherwise as above |
| `seq(n, i => ...)`: a call and a `BigInteger` for each element | a buffer, or an array |
| a map or set with thousands of texts as keys that end alike (`"...@example.com"`): they all have one hash, so the time is quadratic | `dafny-plus build` repairs this one; in `lem test` and `dafny run` it stays |
| a tuple, `Option` or `Result` for each character | handle the usual case first, without one: "nothing to escape" returns the text as it is |
| an `out` parameter that a loop counts with, `end := end + 1`: it is in memory, not in a register | a `var` for the loop, and `return` it |
| `11 as char`: a conversion through `BigInteger` | `'\U{B}'` |
| `x.(field := v)` inside of a larger expression: three lambdas and their objects | a small function that calls the constructor |
| `x == []`, `s == ""`: makes the empty one to compare | `\|x\| == 0` |
| a map that is updated in each step, `m[k := v]`, with values that are large trees: .NET compares the old value with the new one | a number as the first field of the value, that is another after each change |
| `x in xs` in a loop | a set or map that is made once |

The pattern, for all of them: the recursive function stays as the definition that people read, and the loop is in `by method`. When the definition goes
from the front, name what is left: `ghost function After(done, rest)` says what the result is when `done` was made and `rest` is to come, and one
lemma says that a step keeps it. The invariant is then a single line.

## Specifications worth having

- **There and back:** `Parse(Write(x)) == Success(x)`. It finds more mistakes than any other lemma.
- **What an effect may rely on:** a `requires` on the method that acts, proved from the checks of the input.
- **Total functions:** return a `Result` instead of a `requires` that callers cannot know about.
- Not a copy of the code: if `ensures` repeats the body, leave it out.
- Say in a comment what is *not* proved.

## Language and compiler

- **Datatypes:** a shared field has the same type in all constructors. `x.(field := v)` changes one.
- **A datatype with one constructor and one field** becomes that field in C#. Harmless, except in externs.
- **Type parameters:** `T(==)` for equality in compiled code, `T(!new)` for quantifiers over it. Values of a type parameter have no
  order, so a trait predicate over one needs `decreases` that names it.
- **Traits** that other modules implement need `{:termination false}`. A `modifies`-free method can only change objects it made
  itself: a check for data races, for free.
- **Codatatypes** (values that are computed when asked, such as `Plus.Plans.Plan`): give them **one constructor**, with what varies in an ordinary
  datatype. In C#, `x.A?` and `match x` are wrong for one with several when `x` was not computed yet (Dafny 4.11).
- `error CS0119: 'X.Plus(...)' is a method, which is not valid in the given context`: a datatype or class has a member called `Plus`, which hides the modules
  `Plus.*` in the C# code of that type. The same goes for `Std` and `Dafny`. Rename the member.
- `error CS0103: The name '_td_T' does not exist` when building: a field or an out-parameter has a datatype whose first constructor holds a codatatype of `T`,
  such as a `Plan<T>`, and Dafny 4.11 cannot write its default value. Put a constructor without arguments first, as `Place` in `Plus.Plans` does.
- **Lambdas:** write the type of a parameter as soon as you use a member of it. No methods inside. `nat` results are often taken for `int`: name the
  type at the call, `F<nat>(...)`.
- **`@"...\"`**, a text with `@` that ends in a backslash, crashes the compiler. `"\\"` does not.
- **`match` in parentheses inside a `case`** is lost when a package is packed as a `.doo`. Make it a function.
- *Boogie program had ... resolution errors: undeclared identifier*: a `match` with variables in the `ensures` of a `forall` statement. Put the `match` into a function with a name.
- **`:-` needs a method with one result.** A `ghost` result next to it counts too: say what it says with a `ghost predicate` that has an `exists` in it. And `:- F().MapFailure(...)` does not work for a method `F`: two lines.
- **Warnings stop `lem build`.** The usual ones: an unnecessary `(==)`, indentation that looks wrong, a quantifier without a trigger.
- **A `requires` over a text that is mostly a literal** (`Attr("width", ...)`) is proved at each call, and looking at letters takes about a second. Name the
  usual literals first, `IsUsual(name) || IsSafe(name)`, and prove once that they are safe: `IsName` in `Plus.Html` does so.
- **Tests:** literals in `expect F("...") == ...` are evaluated by the verifier too, which can time out. Put them into a sequence and
  loop over it.
