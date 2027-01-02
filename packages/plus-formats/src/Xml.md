# Plus.Xml

Reads and writes XML 1.0: feeds, maps, SVG, SOAP, office files, settings of older programs. Pure Dafny, no externs.

```dafny
import opened Plus.Xml

var feed :- Parse(text);                               // Failure("line 2: expected </b>")
var channel :- feed.Child("channel").ToResult("this is no feed");

channel.All("item")                                    // seq<Xml>: the elements with this name, directly in it
channel.Elements()                                     // all elements directly in it
item.Attribute("id")                                   // Option<string>
item.Content()                                         // all text in it, also that of the elements inside

var link := Element("a", [("href", "/?a=1&b=2")], [Text("Fish & chips")]);
Write(link)                                            // Success("<a href=\"/?a=1&amp;b=2\">Fish &amp; chips</a>")
Document(link)                                         // with <?xml version="1.0" ...?> before it
```

A document is `Element(name, attributes, children)`, and a text in it `Text(text)`. Nothing has to be escaped by hand, and nothing can be forgotten. `Write` and `Document` fail for what XML cannot say: a name with a space or a `<` in it, the same attribute twice, a character such as `\0`. So names may come from others too. Names are as they are written: `svg:rect` is the name `"svg:rect"`.
Comments and `<?...?>` are skipped, and `<![CDATA[...]]>` is a text like others. White space between elements stays, as `Text`; `All`, `Child` and `Elements` pass over it.

**Safe with texts from others.** A `<!DOCTYPE>` that declares anything is refused, and nothing is ever loaded: that is how XML reads files of the server (XXE), or fills its memory. Elements go into each other at most 500 times, and an element has at most 250 attributes; what is more is refused, in reading and in writing.
What a declaration says of the `encoding` is passed over: `Parse` gets a text, so the bytes are decoded already. A file that is not in UTF-8 has to be decoded by whoever reads it.

`Write(x, isHtml := true)` writes `<p></p>` and `<br/>`, as a page needs it. It refuses what a page would read as something else: children in a `<br>`, and `<`, `>`, `&` or `\r` in a `<script>` or `<style>`. A browser leaves out the first line end in a `<pre>` or `<textarea>`, so a text that begins with one gets one more. Reading HTML is something else, with tags that are never closed: `Parse` refuses it, and [Dom](Dom.md) reads it.
For writing HTML from a text of a user there is [Markdown](Markdown.md), and for HTML of a user [SafeHtml](SafeHtml.md).

For what depends on the order of things, `Walk` goes through a document from its start to its end with what is known so far. Here, the paragraphs below the heading "Notes", up to the next heading:

```dafny
datatype Reader = Reader(isIn: bool, found: seq<string>)

Walk(page, Reader(false, []),
  (x: Xml, r: Reader) =>                                  // each element and text; with `true`, what is in it comes next
    if x.Text? then (r, false)
    else if x.name == "h2" then (r.(isIn := x.Content() == "Notes"), false)
    else if x.name == "p" && r.isIn then (r.(found := r.found + [x.Content()]), false)
    else (r, true),
  (x: Xml, r: Reader) => r).found                         // after all that is in an element
```

CSS selectors find things in XML too: `Dom.Find(feed, "channel > item title")`.

## Proved

| | Statement |
|---|---|
| `ParseWrite` | what `Write` gives is read by `Parse` as the same element: `Parse(Write(x).value) == Success(x)`, when no two texts stand next to each other and none is empty (`IsRight`). With `isHtml` that is so when no line end was added. So no text can become a tag, whatever is in it |
| `Write` | succeeds only when all names are names and all characters are some that XML has (`IsPossible`) |
| `Attribute`, `All`, `Child`, `Elements` | give elements of this name |

Tested: 5000 random texts, most with a mistake in them, next to expat, the reader of Python and Firefox. Both read the same, except that this one says nothing about the inside of an XML declaration, and refuses names such as `&foo;` that only a file elsewhere would explain. Names follow the fifth edition of XML, which has more letters than the fourth, that of expat.
