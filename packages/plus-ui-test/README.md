<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-ui-test</h1>

<p align="center"><b>Tests of web pages as given, when, then: in milliseconds without a browser, and the same ones in a real one.</b></p>

<p align="center">
  <img alt="Dafny, with a script for Playwright" src="https://img.shields.io/badge/Dafny-with%20a%20Playwright%20script-c9552a">
  <img alt="Needs plus-ui, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--ui%2C%20plus--sys%2C%20plus--core-4d6b65">
  <img alt="Tested in Chromium" src="https://img.shields.io/badge/tested%20in-Chromium-4d6b65">
</p>

<p align="center"><img src="../../assets/plus-ui-test.svg" alt="A scenario is a value made of given, when and then. The same scenario is tried on the elements that the view returns, or in a browser that Playwright drives. Finding things and checking them is the same Dafny for both." width="880"></p>

These are from the [template for pages](../../templates/page):

<!-- from templates/page/tests/PageTests.dfy -->
```dafny
method {:site} Open() returns (site: Site) { site := PageOf(App); }

function Added(text: string): Step { Steps([Type("What is to do?", text), Click("Add")]) }

function {:scenario} TicksOff(): Scenario {
  Scenario("ticking lowers the count")
    .Given(Added("Water the plants"))
    .Given(Added("Call Ana"))
    .Then(Shows("2 of 2 left"))
    .When(Click("Water the plants"))
    .Then(IsTicked("Water the plants"))
    .Then(Shows("1 of 2 left"))
    .When(Click("Clear what is done"))
    .Then(DoesNotShow("Water the plants"))
    .Then(Shows("1 of 1 left"))
}
```

Everything is found as people find it: by its label, its words, its hint. Without a browser, for every change:

```bash
dafny-plus test
```

And in one, which clicks, types and looks for real:

```bash
dafny-plus test --browser chromium      # or firefox, webkit
```

A failure tells the story until then, and what the page says instead:

```text
TodoTestsScenarios.TicksOff:
  FAILED  ticking lowers the count
            given type "Water the plants" into "What is to do?"
            given click "Add"
            given type "Call Ana" into "What is to do?"
            given click "Add"
            when  click "Water the plants"
            then  shows "2 of 2 left"
                  the page at / says: To do Add Water the plants Call Ana 1 of 2 left Clear what is done
          ! it is not there
FAILED
```

**Servers and programs** answer what the scenario says, and the clock goes on when it says so:

<!-- from examples/jars/tests/PageTests.dfy -->
```dafny
function {:scenario} TakesOutOfAJar(): Scenario {
  Scenario("something is taken out of a jar")
    .Given(Opened)
    .Given(Click("Food 387.50"))
    .Then(DoesNotShow("Train"))
    .When(TakenOut("Cheese", "4,20"))
    .Then(Called("add", [("day", Like.Is("2026-03-09")), ("jar", Like.Is("food")), ("cents", Like.IsNumber(420)), ("what", Like.Is("Cheese"))]))
}
```

[PageTest](src/PageTest.md) has all steps and checks, and the rules for how things are found.

## With or without a browser

| | Without | With |
|---|---|---|
| what is tried | the elements that your view returns, and what its events do to its state | the page as `dafny-plus build` makes it |
| time for one scenario | a few milliseconds | about 0.5 s, a new window for each |
| needs | nothing | Node.js, and Playwright with a browser |
| layout, looks, focus, the mouse over something, the size of the window, a dark system, time zones | refused, with a message that says so | yes |

Nothing imitates layout or CSS: `IsVisible`, `IsHidden`, `HasFocus`, `HasStyle`, `PointAt`, `WindowIs`, `PrefersDark`, `PrefersLight` and `InTimeZone` need a browser, and fail without one. A scenario that is only about these says `.OnlyInBrowser()`, and the run without one
prints that it was not tried.

Playwright is looked for in `e2e/`, then in the project, then among what is installed for all:

```bash
npm install --prefix e2e @playwright/test && npx --prefix e2e playwright install chromium
```

For Chromium an installed Chrome will do as well, and `PLUS_BROWSER_PATH` names a browser that is somewhere else. **Only Chromium is tried** in the checks of this repository; Firefox and WebKit go the same way through Playwright, and nobody has run them here yet.

## Why it is like this

- **As the tests of services are:** [plus-test](../plus-test/README.md) has the same `{:scenario}`, `{:cases ...}`, `{:site}`, own steps as functions, and the same report. The two are apart, since a page needs no server.
- **What "Add" means is said once,** in Dafny: a browser and the run without one both give a tree of elements, and one function finds things in it. So a scenario cannot find one button here and another one there.
- **One, or it fails.** When nothing or more than one thing is called so, the message shows what there is.
- **Tests with [Playwright](../plus-ui/src/Ui.md#tests) itself** work as with any page, for those who like JavaScript, and for screenshots, which are not here.

---

Part of [dafny-plus](../../README.md) · [Why tests are like this](../../docs/decisions/scenarios.md) · [All documents](../../docs/INDEX.md)
