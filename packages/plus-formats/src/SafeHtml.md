# Plus.SafeHtml

Takes HTML that somebody else wrote, the comment of a user, a mail, a feed, and gives HTML for a page of yours: only the elements and attributes that you allow, and nothing that runs. Pure Dafny, no externs.

```dafny
import Plus.SafeHtml

var html := SafeHtml.Clean(article);                           // links, images, lists, tables, headings, ...
var html := SafeHtml.Clean(comment, SafeHtml.Simple);          // <p>, <b>, <a>, <code>, <ul> and the like

SafeHtml.Clean("<b onclick=steal()>Hi<script>steal()</script>")   // "<b>Hi</b>"
SafeHtml.Clean("<a href='java&Tab;script:x()'>x</a>")             // "<a>x</a>"
```

`Clean` is a function, so endpoints and pages can call it, and there are no errors: what is not allowed is left out. Of a `<script>`, `<style>`, `<iframe>`, `<svg>`, `<video>` and the like everything goes, of other elements only the tags, and the words stay. An `<li>` that is in no list, a cell without a table and a link in a link lose their tags too, as they would change what is around them.

For a text that is not HTML nothing has to be cleaned: escape it (pages of [plus-ui](../../plus-ui/README.md) do), or let people write [Markdown](Markdown.md), which is safe as it is.

## Rules

```dafny
SafeHtml.Usual.Without({"img"})                                // nothing is loaded from elsewhere
SafeHtml.Simple.With({"h2", "h3"})
SafeHtml.Usual.Allow("a", "target").Allow("*", "data-id")      // more attributes; "*": of all elements
SafeHtml.Usual.(classes := ["note", "hl-*"])                   // classes, and how they may begin
SafeHtml.Usual.(rel := "")                                     // what each link gets as rel
SafeHtml.NoTags                                                // only the words, still as HTML; as a text: Dom.TextOf
SafeHtml.Rules({"p", "br"})                                    // from nothing
```

| | Without rules of your own |
|---|---|
| `href`, `src`, `cite` | `http`, `https`, `mailto`, `tel`, or a place without a scheme, as `/notes` |
| a `\` in the path of an address | becomes `/`, as browsers read it |
| `class` | only `language-*`, for code |
| `rel` | always `nofollow noopener noreferrer`, whatever was there |
| `width`, `height`, `colspan`, `start`, `align`, `lang`, `datetime` and others | where they belong, and only with values that they can have, in small or capital letters |
| `id`, `name`, `target`, `data-*` | left out |

**Some things no rules allow,** also when you write them down: `<script>`, `<style>`, `<iframe>`, `<object>`, `<svg>`, `<math>`, `<form>`, `<textarea>`, `<select>`, `<template>`, `<base>`, `<meta>`, `<link>`; attributes that begin with `on`; `style`, `srcdoc`, `srcset`, `action`; and addresses with other schemes, in any attribute that has one.

What you should think about before you allow it: with `id` and `name`, a text can take the place of something that a script of your page looks for by its id; with `class`, it can look like a part of your page. An image is loaded from where the text says, so its server learns who reads it.

`<button>` and `<input>`, when you allow them, are part of a form of your page if the text is put into one, and `popovertarget` or `commandfor` open and close things in it. Which classes stay is only up to `classes`: `["*"]` for all. Attributes that a library of your page acts on, `data-*`, `hx-*` or `x-*`, are for you to judge, and so are elements that your page defines itself, with a `-` in the name.

## Where to put it

**Into a `<div>`, `<section>`, `<td>`, `<li>` or another block, and nowhere else.** Not into a `<p>`, a heading, a `<button>` or an `<a>`: a browser ends these when a `<div>` or a link comes in them, so a part would be next to it. Not into a `<script>`, a `<style>`, an attribute or a comment, which are read in another way.

Not into a template that is worked on later, such as the page of Vue, Alpine or Angular: `{{ ... }}` is only a text here, and code there. Put the finished text in when the page is made (`v-html`, `innerHTML`).

## Trees

```dafny
var tree := SafeHtml.Filter(Dom.Fragment(html));               // only what is allowed, as a tree
var html := SafeHtml.Write([Element("p", [], tree)]);          // filters it (again), and writes it, with what Clean ensures
```

After you changed a tree, write it with `SafeHtml.Write` and not with `Dom.ToHtml`: then what you added goes through the rules too.

## Proved

Cleaners were broken again and again in one way: the cleaner read the text as one thing, and the browser as another. So the statement is about the result, as a browser reads it, and `Clean` ensures it for every text and all rules:

| | Statement |
|---|---|
| Harmless | when the result is cut into tags and texts, as a browser does it, each tag is one of an element that the rules allow (`IsElement`), with attributes that they allow (`IsAttribute`), and there is no comment, no `<!...>` and nothing of a script |
| Complete | the tags are those of a tree (`TokensOf(tree)`), so each has its end |
| Settled | read again, as a part of a page, the result is exactly that tree (`Dom.Fragment(r) == tree`), and that has only what the rules allow (`AreGood`). So nothing moves to another place |

How a browser reads a text is `HtmlTokens.Next` and `Dom.Fragment`, which are taken on trust, as is the list of what is harmless. They are tested with the official cases, html5lib-tests: 7026 for tags, 1692 for trees.

The last statement costs time: the result is read again before it is given. HTML can be written so that a browser moves parts of it whatever one writes, and then `Clean` writes and reads until nothing moves, at most ten times, and gives only the words if that is not enough.

## Tested

140,000 random texts, made of parts of attacks, and the known ones on DOMPurify and others: put into a page in Chrome, no element, attribute or address was there that should not be, and nothing ran. Cleaned twice, all were the same. Put into a `<div>` of a page, 2,000 more stayed in it.

A page of 1 MB takes [a fifth of a second](../../../docs/benchmarks.md#regular-expressions-and-formats), a comment of 1 KB a quarter of a millisecond, and 1 MB that is made to be slow about three seconds. The result is at most about six times as long as the text. Limit how long a text may be.
