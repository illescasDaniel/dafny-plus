# Plus.UiPage

What shows a view and does what the user does to it. `dafny-plus build` starts it; you need it only for a page in a page of your own. Package `plus-ui`.

`Start(view, "#app")` shows the view in the element that this selects.

## What is proved

`Page.Valid()` holds after each event, answer and change: **`browser.dom == Shown(shown)`**, and `Refresh` sets `shown` to the view of the state that there is then. So what is on the page is always what the view
says about one state; changes that come together are shown at once, in the next moment.

Not proved: that a page comes to rest. A view that changes its own state each time it is shown is stopped after 100 times, and the console says so.

A `Browser` is what shows a page: the real one in `UiExterns.js`, or the one that [`Plus.PageTest`](../../plus-ui-test/src/PageTest.md) has for tests. Its contract says that `Change(patch)` does what `Apply` says.
