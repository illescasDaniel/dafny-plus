---
id: DOC-015
title: Web pages as functions of their state
summary: Why pages in Dafny are functions with hooks that have names, why what a click does is a value, how the change of a page is proved, why the JavaScript of Dafny is rewritten, and what was rejected
type: decision
status: current
updated: 2026-12-31
verified: 2026-12-31 f5cfed7
covers: [packages/plus-ui/src, tools/dafny-plus/src/Script.dfy, tools/dafny-plus/src/Standard.dfy, tools/page-live]
related: [DOC-005, DOC-007, DOC-012, DOC-014]
supersedes:
superseded_by:
---

# Web pages as functions of their state

Pages in a browser, declared as in React, written in Dafny and with proofs.

## Choice

- **A view is a function,** `Hooks -> Html`. React asks for pure components and cannot check it; Dafny does. So a proof about the function is one about the page.
- **Hooks have names.** React counts calls, which gives rules that a linter has to watch. A name costs a word and makes a hook an ordinary call, in an `if` too. State is a map from names to values, which a function
  can read.
- **What a click does is a value,** a `Task`, as for [windows](desktop.md) and [databases](plans.md). A view cannot do anything by itself, and a test can look at what it wants.
- **The page is compared, and the proof is about that.** `Difference(last, next)` returns a patch, and `Apply(patch, Shown(last)) == Shown(next)` is proved for all pages. Signals, as in Solid and Svelte, do less
  work for small changes in long lists ([half the script](../benchmarks.md#web-pages)), but then the page is the result of its history, and there is nothing as short to prove.
- **Where an element can be is in its type:** `Element<InRow>` for a cell. The parameter exists only for Dafny. So `Tr([P("x")])` does not compile, which a browser would repair without a word.
- **Events are found by place.** Listeners are functions inside of the view, so they are always those of the page that is shown. The browser listens once for each kind of event and says where it happened.
  What it says while the page is being changed, such as that a field which is taken away lost the focus, nobody hears: the places are not those of any page then.
- **CSS as values, one rule for each look,** made when it is first shown. Names of classes are what goes wrong in large style sheets.
- **The JavaScript of Dafny, rewritten.** `dafny translate js` is right but slow and large: each number is an object of BigNumber.js, each text a list of objects, and all of the standard library is there. `Script.dfy`
  reads its output word by word, turns those into numbers and strings of the browser, keeps what the page uses, and makes names short. It is a third of a megabyte before, and 15 to 27 KB compressed after.
  A comparison of whole numbers becomes an operator by its name, such as `isEqualTo`, unless a type of the program has a function with that name. Values lose their `toString` when nothing in Dafny writes them:
  a script by hand that needs it calls `_dafny$toString(value)`, not `String(value)`.
- **JavaScript of one's own is a request,** `Script("count", schema, value, schema)`: a value like every task, and what comes back is checked by a schema, as from a server. So a view stays a function, and a test says what a
  script answers. A script has its own names and shares only `scripts`. It is not `Call`, since that asks the program in a window, and who asks whom should be visible.
- **Tests on .NET.** The other side of a page is a trait, `Browser`. A test has one that only remembers, so it runs without a browser and in a moment. How tests are written is a decision of its own: [scenarios](scenarios.md#pages).

## Rejected

- **A compiler of our own from Dafny to JavaScript:** the best code, and a second Dafny to keep up with.
- **Dafny in WebAssembly through .NET:** megabytes before the first element, and each change of the page still goes through JavaScript.
- **HTML in a language of its own,** as JSX or a template: Dafny has no macros, so it would need another tool before Dafny, and the editor would not know it. Calls with lists are close enough.
- **Hooks as methods with effects,** `var count := UseState(0)`: then a view is a method, and nothing can be proved about what it returns without saying it all again in its contract.
- **Rendering on a server first.** Pages are one small file, and start about as soon as those of Svelte; it can come later, as `Html.Render` is there.

## Consequences

- What rewrites the script knows the shapes that Dafny 4.11 writes. Another version needs a look at `Script.dfy`; `scripts/page-live.sh` fails when something is different.
- Two states with one name at one place are one, which Dafny does not notice. The browser stops with a message when their values are of another kind, and tests always do.
- Elements and events are those of the browser, so tools for testing pages, such as Playwright, need nothing from us.
- A state can have any type, which `Pack` hides. Its promise, that the same value comes out, is for types whose values can be told apart as JSON (`IsData`): promised for all types, it proves `false`.
- A list of thousands of rows needs `Cached` to be as fast as others.
