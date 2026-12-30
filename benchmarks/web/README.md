# Web pages against other frameworks

The table of [js-framework-benchmark](https://github.com/krausest/js-framework-benchmark), written in plain JavaScript, with [plus-ui](../../packages/plus-ui/README.md) and with five frameworks. A program clicks its buttons in
Chromium, and reads in the trace of the browser how long it took until the page was painted. Linux only.

```bash
benchmarks/web/run.py              # builds what is not built, and measures: about 14 minutes on an idle machine
benchmarks/web/run.py --quick      # about 2 minutes: to see that all of it works, not to compare
benchmarks/web/run.py --only React,Solid --starts 3
```

It prints two tables, and writes them to `build/results.md`, with all single samples in `build/results.json`. Everything that is built or downloaded is in `build/`; for a new build
delete it, or use `--build`.

Needed: Node 22 with npm, Python, and Playwright where `require("playwright")` finds it. Chromium is `/opt/pw-browsers/chromium`, or what `BENCH_CHROMIUM` says.

## The implementations

| | Written like | |
|---|---|---|
| `vanilla` | `vanillajs` | rows cloned from a template, one listener for the table, every change made by hand. The reference |
| `react`, React 19 | `react-hooks` | `useReducer`, rows with `memo` |
| `svelte`, Svelte 5 | `svelte` | runes: `$state.raw` for the list and for each label |
| `vue`, Vue 3 | `vue` | a `shallowRef`, rows with `v-memo` |
| `preact`, Preact 11 | `preact-hooks` | `useState`, rows without `memo` |
| `solid`, Solid 2 | `solid-next` | a signal for the list and one for each label, a store for the selected row |
| `plus-ui` | none yet | one state with the list and the selected row, as in React, and rows with `Cached`. Dafny, built by `dafny-plus build` |

The second column is the entry in `frameworks/keyed` of js-framework-benchmark. Each does what its entry does, in the same way; `vanilla` is
shorter than its entry, and the others are almost the same text. The frameworks are built by Vite for production, with its defaults and the plugin of the framework. The versions are exact, and `package-lock.json` has those of everything else.

`page/` is the same for all: the style sheet, `index.html`, and the words with the generator of random numbers.

## What is measured

`measure.js` has the details. Each sample is a new page in a new profile. The tables have the medians.

| | |
|---|---|
| An operation | from the click until the end of the first commit after the last script and layout: script, style, layout, paint, and the wait for the next frame |
| Script alone, in brackets | the part of it in which JavaScript ran |
| Geometric mean | of how many times as long as Vanilla JS each operation takes, with the weights that js-framework-benchmark gives them |
| The same without the waits | the same mean of script, style, layout and paint, without the time in which the page did nothing |
| Of script alone | the same mean of the values in brackets. Vanilla JS has less than a millisecond in some of them, so the factors are large |
| JavaScript | bytes of all scripts; `gzip` with level 9, `brotli` with level 11 |
| Start with 1,000 rows | from the navigation until the rows are painted, for a page that has them from the beginning |
| Heap | the JavaScript heap after a collection. The DOM is **not** in it; `results.json` has what V8 says about that as `dom` |

The operations, the clicks before them that warm the page up, and the factors for a slower processor are those of js-framework-benchmark. So are the names of the events in the trace
and the rule for the end.

So that the numbers mean what they say:

- After every sample the whole page is compared with that of Vanilla JS: elements, attributes and text. A difference is shown as `failed`. Comments, empty text and `class=""` do
  not count, as some frameworks leave them as marks.
- Before the first sample, it is checked that the rows are keyed: elements stay with their rows, and new rows get new ones.
- All pages make the same rows, as the generator starts with the same number.
- The clicks come from outside of the page, as those of a mouse do. What the runner asks the page, to see whether it is done, is not in the times.
- One operation is measured in all implementations before the next one comes, so that they have the same conditions. Their order changes with each round.
- A sample counts only when the machine was idle before and after it. It waits 10 minutes for that in all, or `--wait`; after that samples count anyway, and the first line says how many.

## What is uneven

- **Vanilla JS** has the head of the page in its HTML, where the others make it with JavaScript. Its HTML is 1.3 KB larger, and that is not in the table.
- **Preact** draws all rows again for each change, because its entry does. With `memo` of `preact/compat`, as React has it, selecting a row needs about a third of the script, and the
  page has 4 KB more.
- **Vue** has a few lines more than a beginner writes: `shallowRef` and `v-memo`. Svelte with `$state.raw` too. Those are in the entries.
- **React** moves almost all rows to swap two. That is how it compares lists, and not a mistake of the page.
- **plus-ui** is built from this checkout, with the same page around it: `files` in its `lemmata.toml` is a copy of `page/`.
- **Style, layout and paint** are the same work for all, and most of the time. Script alone shows more of the framework.
- **There is a frame every 16 ms**, and the wait for it is in the time. For a short operation that can turn the order around: Vanilla JS selects a row with less work than all
  others, and then waits longest for the frame. js-framework-benchmark has that too. The mean without the waits is the better one to compare frameworks.
- **Painting on the screen** is not in it: the trace ends where the page hands its picture over. There was no GPU where this was measured.
- **It is not js-framework-benchmark**: the style sheet is a part of Bootstrap 3 and not all of it, the random numbers are not random, and the mean is relative to Vanilla JS, not to
  the fastest. The numbers cannot be compared with those that are published there.

## One more implementation

An implementation is a line in `implementations` in `run.py`: a function that builds it, and the folder with `index.html` that is there afterwards. For a folder with `package.json`,
`package-lock.json`, `vite.config.js` and `src/main.*` this is enough:

```python
"Lit": vite("lit", "lit"),
```

Anything else has its own function:

```python
"plus-ui": Implementation(build_ours, here + "/ours/dist"),
```

What its page has to do:

- All addresses in it are relative, and nothing comes from the network. Scripts are files that end in `.js` or `.mjs`, so that their bytes are counted.
- The table and the buttons are as in `vanilla/index.html`, in an element with the class `container`. The buttons have the ids `run`, `runlots`, `add`, `update`, `clear` and `swaprows`.
- The rows are as in the template of `vanilla/src/main.js`. The link with the label selects the row, which gets the class `danger`; the other link removes it.
- Ids start with 1, and go on over all rows that are ever made.
- The words are those of `page/data.js`, which can be loaded or written again: the seed is 1, each number is the one before times 16807 modulo 2147483647, and its remainder selects the word.
- With `?rows=1000` in the address, the page has 1000 rows from the beginning.

`run.py --only NAME --quick` says on the first difference what is there and what should be.
