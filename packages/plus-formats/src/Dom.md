# Plus.Dom

Reads HTML as browsers do, however wrong it is, and finds things in it with CSS selectors: prices on a page of a shop, links of a site, tables of a report, the answer of your own service in a test. Pure Dafny, no externs.

```dafny
import Plus.Dom

var page := Dom.Parse(html);                                   // it never fails, as any text is a page

var title :- Dom.First(page, "h1");                            // Failure("nothing is like \"h1\"")
var links :- Dom.Find(page, "nav a[href^='https:']");          // seq<Xml>, in the order of the page
if links != [] { print links[0].Attribute("href"); }            // Some("https://..."), or None

Dom.TextOf(page)                                               // the words, as a person sees them
Dom.Rows(table)                                                // [["Tea", "2.50"], ["Coffee", "3.00"]]
Dom.ToHtml(title)                                              // "<h1>Tea &amp; more</h1>"
```

A link of a page leads to `Url.Link(address, href)`, where `address` is the `Url` of the page ([Url.md](../../plus-core/src/Url.md)). Follow or show that, and not the text of the link.

All of these are functions, so an endpoint of [plus-web](../../plus-web/README.md) or a page of [plus-ui](../../plus-ui/README.md) can call them.

An element is the same `Element(name, attributes, children)` as in [Xml](Xml.md), with `Attribute`, `All`, `Child` and `Content`. So `Find` works on feeds and SVG too. `Find(x, ...)` looks at `x` and at everything in it, and `x` is the root for it: `"ul li"` finds nothing in an `<li>`, whatever that was taken from.

## Reading

Tags that are never closed, tables without rows, `<b><i></b></i>`, `&copy` without `;`: the standard says for each what a browser makes of it, and this follows it. `Parse` gives the `<html>` element, always with a `<head>`, and a `<body>` or `<frameset>`. `Fragment(text)` gives a part of a page,
as it is read in a `<div>`, and `Fragment("<td>1<td>2", "tr")` in another element.

Names are small letters, except in `<svg>`, where some have large ones: `viewBox`. What is in a `<template>` is under it, as other children are.

| Not kept | |
|---|---|
| comments, `<!doctype>`, `<?...?>` | they are skipped. As in browsers, a page without `<!doctype html>` is read a little differently: a `<table>` in a `<p>` stays in it |
| which elements belong to SVG or MathML | they have only their names |
| more than 250 attributes, more than 500 elements in each other, more than 100 of `<b>`, `<a>`, ... open at once | what is deeper goes next to each other. It is what keeps hostile texts quick |
| `<b title="...">` and the like that are opened again and again, when that makes the page more than four times as long as the text | then they are not opened again, or without their attributes |

No script runs, so what a page makes with JavaScript is not there: ask the service behind it, or use a browser. `<noscript>` is read as without scripts. In a `<select>` only options are read, as the standard said until 2025.

The text has to be decoded already: `Utf8.Decode(response.body)` for a page in UTF-8.

## Selectors

| | |
|---|---|
| `p`, `*`, `#id`, `.class`, `a.button.big` | names, ids, classes, and several at once |
| `ul li`, `ul > li`, `h2 + p`, `h2 ~ p`, `h1, h2` | in it, directly in it, right after it, somewhere after it, or |
| `[href]`, `[href="/"]`, `[href^=http]`, `[src$=".png" i]`, `[title*=new]`, `[class~=big]`, `[lang\|=en]` | attributes; `i`: in any case |
| `:first-child`, `:last-child`, `:only-child`, `:nth-child(2n+1)`, `:nth-last-child(2)`, and the same with `-of-type` | places; the first is 1 |
| `:not(.old, .sold)`, `:is(h1, h2)`, `:where(...)`, `:empty`, `:root` | |

Whatever else CSS has, `:has()`, `:hover`, `::before`, is a mistake with a message, and so is a selector with something wrong in it: `the selector "td >" has something else than the name of an element, #, ., [ or : at its end`. A name with other characters needs a `\`, as in CSS: `.a\:b`.
Not yet: `:not()` with spaces or `>` in it. A selector may have 1,000 characters. Comments in a selector are not read, and `:is()` and `:where()` take the same as `:not()`: names, classes and the like, without spaces or `>`.

For many pages, read the selector once: `var price :- Dom.Select("td.price");` and then `Dom.FindAll(page, price)` or `Dom.FirstOf(page, price)`.

## Text

`TextOf` gives what a person sees: spaces and line ends are one space, a paragraph has an empty line around it, other blocks a line of their own, cells have tabs between them, also empty ones, and `<pre>` stays as it is. Scripts, styles, the `<title>`, elements with `hidden`, and what is only for browsers that cannot show a `<video>` or run scripts are left out. What CSS hides is not known here, and what is in closed `<details>` is given. `x.Content()` gives all text as it is written.
The result is a text and not HTML: `&lt;b&gt;` in the page is `<b>` in it. To put it into a page, escape it.

`Rows(table)` gives the text of the cells, row by row, of hidden ones too. A cell with `colspan` is one cell.

`ToHtml` writes the tree again, and `ToHtmlAll` several next to each other, as `Fragment` gives them. It writes as browsers do, but a `<pre>` that begins with an empty line gets one more, as reading leaves the first out, a no-break space stays that character, and in SVG and MathML every text is escaped, also in a `<style>`, but for their parts that have HTML. An `<input>` or `<link>` in these has an end, as every element there. `<!doctype html>` is not written.
It is for pages of your own or those you trust: a `<script>` stays one. For all others there is [SafeHtml](SafeHtml.md).

## Proved

| | Statement |
|---|---|
| `Find`, `First`, `FindAll` | they give exactly the elements for which the selector holds, all of them, in the order of the page. What it means that it holds is written down as in the standard, without a word on how to search (`Selectors.Holds`, `Selectors.Found`). The search goes over the page once |
| `ToHtml` | a text in the tree never becomes a tag, and tags are read as they were. For trees of usual elements (`HtmlWrite.IsNormal`): names in small letters, no names or attributes with spaces, `<` and the like, and without `<script>`, `<style>`, `<textarea>`, `<title>`, `<svg>` and others that switch to another way of reading (`HtmlWrite.WritesTokens`) |
| `Parse` | ends for any text, and gives an element; it is a function, so the same text gives the same tree |

That `Parse` gives the tree of the standard is tested and not proved: the standard is a long list of cases, and a copy of it would prove nothing.

## Tested

Reading: the official tests of the readers in browsers, html5lib-tests, 1692 pages, all as they should be when comments and the kind of each element are left out; and 400,000 random pages, with all elements that HTML has, next to parse5, the reader of jsdom. In about one of 100,000 a `\0` or `<![CDATA[` inside of SVG or MathML is read in another way.
Finding: 204,000 random selectors next to jsdom and cheerio, no difference.
Pages of 1 MB that are made to be slow, such as only `<b>`, `<form>` or `<`, take at most two seconds, and twice as much text takes twice the time. How quick usual pages are read: [benchmarks](../../../docs/benchmarks.md#regular-expressions-and-formats).
