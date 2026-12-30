# Plus.Html

Pages as values, and as text. [`Plus.Ui`](Ui.md) has the functions to make them; you need this module for proofs about pages, and for HTML that is not in a browser. Package `plus-ui`.

- `Node<D>` is a `Text` or a `Tag` with its attributes, listeners and children. `D` is what a listener answers with.
- `Render(node)` is the page as HTML, with the CSS of its looks.
- `Words(node)` is what can be read on it.

## What is proved

| | |
|---|---|
| `EscapeRight` | a browser reads a text as it was, whatever is in it |
| `Escape` | there is no `<`, `>` or `"` in it afterwards |
| `SafeUrl` | an address has no scheme, or one of `http`, `https`, `mailto`, `tel`, `sms`, `blob`, `app`, or is a picture of points; one in SVG only in an `Img` |
| `With` | an element has each attribute only once |

`IsName` says which names elements and attributes can have, in small or large letters: not `script`, not `onclick`, nothing that a text could get out of. `Render` leaves the others out, and so does
the browser, also when a program makes a `Tag` or an `Attribute` by hand. Not allowed are `animate` and `set` either, which can change an address later: use `Transition` in CSS.

The usual names are proved at once. For another one, `Attr("fetchpriority", ...)`, Dafny looks at each letter, which takes about a second.
