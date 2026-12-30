# Plus.UiChanges

What to do to a page so that it shows another one. [`Plus.UiPage`](UiPage.md) uses it, and programs do not need it. Package `plus-ui`.

`Difference(last, next)` compares two pages and returns a `Patch`. Proved, for all pages:

- **`Apply(patch, Shown(last)) == Shown(next)`**: afterwards the page is the next one, with all texts, attributes and elements in their order.
- `IsPossible`: no element is wanted at two places, and those that are said to stay are in the order in which they already are.

Children with a key are found by it, wherever they are now, and the others by their place. What is the same object as before is not looked at, and when it is where it was, between others that
moved, it needs no key to be found. Of those that change places, as many as possible stay: the longest
run that is in order already (tested, not proved: that it is the longest).

`Apply` says in Dafny what each step does to a page. That the browser does the same is trusted, and tried with 400 random pages in Chrome (`scripts/page-live.sh`).
