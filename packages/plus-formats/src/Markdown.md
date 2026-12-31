# Plus.Markdown

Reads [CommonMark](https://commonmark.org) with tables and `~~struck~~` text, and makes HTML of it that is safe to put into a page, whoever wrote the text. Pure Dafny, no externs: it works in pages too.

```dafny
import Plus.Markdown

Markdown.ToHtml("# Notes\n\n- *one*\n- [two](/two)")   // <h1>Notes</h1> <ul> <li><em>one</em></li> ...

var blocks := Markdown.Parse(text);                    // the same as values
Markdown.Headings(blocks)                              // [(1, "Notes")], for a table of contents

match blocks[0]
case Heading(level, inside) => Markdown.Words(inside)  // the text without marks
case CodeBlock(language, code) => ...
```

There are no errors: any text is Markdown.

**Safe.** Usually HTML in Markdown goes to the page as it is, and a second library has to clean it. Here a tag in the text is shown as text, and links go to `http`, `https`, `mailto`, `tel` or a place without a scheme, as `/notes` or `//example.com`, or they become plain words.
This is a proof and not a list of known tricks. The lemma `Safe` says for every text: when the HTML is read again, by [Xml](Xml.md), it is exactly the tree of `Tree(text)`, and that has only the elements of Markdown, with `href`, `src`, `alt`, `title`, `align`, `start` and `class`, and such addresses.
An image is loaded from where the text says, so its server learns who reads the page; change the tree if that matters.

To change what comes out, change the tree before it is written. `HtmlOf` checks it as [`Xml.Write`](Xml.md) does, and fails for names that are none; whether your changes are harmless is up to you:

```dafny
Markdown.HtmlOf(seq(|tree|, k requires 0 <= k < |tree| => if tree[k].Element? && tree[k].name == "h1" then tree[k].(name := "h2") else tree[k]))
```

| Read | Left out |
|---|---|
| headings, paragraphs, quotes, lists, code, rules, tables | HTML, which is shown as text |
| `*em*`, `**strong**`, `~~struck~~`, code, links, images, line breaks | addresses without `< >` or `[ ]( )`, lists with boxes to tick |
| links by name, `[a][b]`; 90 names of characters, `&copy;`, and all numbers, `&#169;` | the other 2000 names, which are shown as they are written |

A short text cannot become a huge page: tables with rows that are not written out get at most 10,000 empty cells, and an address that is used by its name again and again is no link any more when all of them together would be much
longer than the text. Quotes and lists go into each other 100 times.

## Tested

Of the 652 examples of CommonMark, 574 come out as it says and 72 more as from markdown-it when HTML is off; the other 6 are the rare names of characters, one title that is escaped in another way, and links with other schemes.
Of 20,000 random texts, 99.4 % come out as from markdown-it, and of the others most as from commonmark.js. Large texts made to be slow, such as 100,000 times `[` or `*a `, take less than 1.3 s: time grows with the text, and not with its square.
