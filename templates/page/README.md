# plus-page

A list of things to do, as one HTML file. A start for web pages with [dafny-plus](../../README.md): all of it is Dafny, and there is no JavaScript to write.

```bash
../../scripts/dafny-plus.sh dev        # shows the page, and shows it again after each change of a file
```

| | |
|-|-|
| `src/Model.dfy` | what there is to do, and what can happen to it, with proofs |
| `src/Page.dfy` | the page: a function of its state, and how it looks |
| `tests/PageTests.dfy` | does what a user does, without a browser |
| `e2e/page.spec.js` | does it in a real browser, with [Playwright](https://playwright.dev) |

## Change it

A view is a function that returns HTML, and its state comes from `use`, as with the hooks of React:

```dafny
function Counter(use: Hooks): Html {
  var count := use.State("count", 0);
  Button("Clicked " + Str(count.value) + " times").OnClick(count.Set(count.value + 1))
}
```

Everything that a view can have and do, requests to a server included, is in [Ui.md](../../packages/plus-ui/src/Ui.md). For looks:
[Css.md](../../packages/plus-ui/src/Css.md).

`Model.derived.dfy` reads and writes the things as JSON. After a change of the datatype, let `dafny-plus` write it again:

```bash
../../scripts/dafny-plus.sh derive src
```

## Ship it

```bash
../../scripts/dafny-plus.sh verify     # proves your files; `test` runs the tests
```

Tests in a browser need Node.js and Chrome, and try the page that `build` made. If you do not want them, delete `e2e`.

```bash
cd e2e && npm install && npm test
```

```bash
lem lock && ../../scripts/dafny-plus.sh build    # proves everything, and makes the page: bin/index.html
```

That file has all that it needs. Put it on any web server, or open it.
