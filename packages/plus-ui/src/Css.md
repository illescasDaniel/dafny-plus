# Plus.Css

How an element looks, as a value. Package `plus-ui`.

<!-- from templates/page/src/Page.dfy -->
```dafny
const Column := Look([MaxWidth("30rem"), Margin("0 auto"), Padding("4rem 1.5rem"), Narrow(480, [Padding("1.5rem 1rem")])])
```

`Body([...]).Style(Column)`. A look belongs to the elements that have it, so there are no names of classes to invent, and none that two parts of a page both use.

| | |
|---|---|
| `Color`, `Background`, `Padding`, `Margin`, `Border`, `Radius`, `Font`, `FontSize`, `Display`, `Gap`, `Width`, ... | the usual properties |
| `Set("accent-color", "red")` | any other one |
| `Hover([...])`, `Active`, `Focused` (reached with the keyboard), `Off` (disabled), `First`, `Last` | for this state of the element |
| `Narrow(600, [...])`, `Wide(900, [...])`, `Dark([...])`, `Still([...])` | for this kind of screen; `Still` is for people who want less motion |
| `Inside("li", [...])` | for all of these inside of the element |
| `When("& > p", [...])`, `When("@media print", [...])` | any other selector, where `&` is the element, or condition |

`.Style(a).Style(b)` has both, and `b` counts where they say the same thing; `Both(a, b)` is a value. For one element out of many, `if` is enough: `.Style(if isOn then Bright else Plain)`.

Colours for light and dark at once: `Color("light-dark(#222, #eee)")`, with `Set("color-scheme", "light dark")` on the outermost element. For a colour behind the whole page, give that element `MinHeight("100vh")`.

A style sheet of your own works too: put it in the folder that [`[page] files`](../../../tools/README.md#page) names, and use `.Class("...")`.

## What is proved

Whatever the values are, also when they come from users, a look stays one: each brace that opens is closed (`WriteWhole`), and names and values that could end a rule, a text or a
bracket, or begin a comment, are left out. That browsers see the same brackets is not proved but [tried](../../../tools/page-live) with thousands of odd values in Chrome. So a colour that someone typed cannot change the rest of the page. It can still load a picture with `url(...)`: check values that come from strangers.

## Limits

- A name or value that is not right is left out without a word. In the browser's tools you see what is there.
- A look that has a new value for each pixel, as in an animation, makes a new rule each time. `Transition`, or the attributes of an `Svg`, are for that.
