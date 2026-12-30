<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-ui</h1>

<p align="center"><b>Web pages in Dafny: functions with hooks, like React, and proved to show what their state says.</b></p>

<p align="center">
  <img alt="Dafny with JavaScript externs" src="https://img.shields.io/badge/Dafny-with%20JavaScript%20externs-c9552a">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
  <img alt="Tested in Chrome" src="https://img.shields.io/badge/tested%20in-Chrome-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-ui.svg" alt="The state goes into your view, a function that returns HTML as a value; what is different is found in Dafny, with a proof that the page is the view afterwards; the browser changes it, and a click gives a task that changes the state." width="880"></p>

<!-- from packages/plus-ui/tests/UiTests.dfy -->
```dafny
function Counter(use: Hooks): Html {
  var count := use.State("count", 0);
  Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
}
```

A whole page needs one more thing, its name in `lemmata.toml`:

```toml
[page]
view = "Hello.Counter"
```

`dafny-plus build` makes `index.html` of it, one file, and `dafny-plus dev` shows it while you write. There is no JavaScript to write and no Node.js to install. From nothing:

```bash
scripts/new-project.sh page ~/list && cd ~/list && dafny-plus dev
```

**Data from a server** is a hook too, and the answer has a type:

<!-- from packages/plus-ui-test/tests/PageViews.dfy -->
```dafny
function Names(use: Hooks): Html {
  var names := use.Load("names", Fetch("/api/names", S.ListOf(S.Strings())));
  Div([
    match names
    case Loading => P("Please wait")
    case Ready(all) => Ul(Each(all, (name: string) => Li(name)))
    case Refused(message) => P("No: " + message),
    Button("Again").OnClick(use.Reload("names"))
  ])
}
```

**Looks are values,** without names of classes:

<!-- from templates/page/src/Page.dfy -->
```dafny
// As with a marker pen.
const Struck := Look([Background("linear-gradient(transparent 38%, " + Marker + " 38% 70%, transparent 70%)")])
```

**A desktop program** can have such a page in its window, and calls go from one to the other with their types: [jars](../../examples/jars/README.md), a program that is Dafny only.

## Modules

| | |
|---|---|
| [Ui](src/Ui.md) | elements, hooks, events, requests: what a page is made of |
| [Css](src/Css.md) | how elements look |
| [Html](src/Html.md) | pages as text, and what is safe in them |
| [UiPage](src/UiPage.md), [UiChanges](src/UiChanges.md) | what shows a page and changes it, with the proofs |

Tests are in a package of their own, [plus-ui-test](../plus-ui-test/README.md): given, when, then, without a browser and in one. [Playwright](src/Ui.md#tests) works as with any page too.

## Coming from React

| | |
|---|---|
| `useState`, `useReducer` | `use.State("count", 0)`, with `Set` and `Change` |
| `useEffect` with a request | `use.Load`, which also handles answers that come too late |
| `useEffect` with a timer or a listener | `use.Every`, `use.On`; both end by themselves |
| `useMemo`, `memo` | `Cached(view, input)` |
| the rules of hooks | none: each has a name, so it can be in an `if` |
| a component | a function |
| `key` | `.Key(...)` |

## What is proved

- **After each click, answer and tick, the page shows the view of its state.** For all views and all pages: the code that finds out what to change has the proof.
- **A text is a text.** No value can become an element, a script or a rule of CSS.
- **What you prove about your view holds for your page,** since a view is a function: that a sum is right, or that "All done" is only there when all is done.

The browser is trusted, and so is the way from Dafny to JavaScript. Both are tried with 400 random pages in Chrome for each change: [what is trusted](../../docs/proofs-and-trust.md).

---

Part of [dafny-plus](../../README.md) · [Why it is like this](../../docs/decisions/pages.md) · [All documents](../../docs/INDEX.md)
