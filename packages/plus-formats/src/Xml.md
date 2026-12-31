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
Write(link)                                            // <a href="/?a=1&amp;b=2">Fish &amp; chips</a>
Document(link)                                         // with <?xml version="1.0" ...?> before it
```

A document is `Element(name, attributes, children)`, and a text in it `Text(text)`. Nothing has to be escaped by hand, and nothing can be forgotten. Names are as they are written: `svg:rect` is the name `"svg:rect"`.
Comments and `<?...?>` are skipped, and `<![CDATA[...]]>` is a text like others. White space between elements stays, as `Text`; `All`, `Child` and `Elements` pass over it.

**Safe with texts from others.** A `<!DOCTYPE>` that declares anything is refused, and nothing is ever loaded: that is how XML reads files of the server (XXE), or fills its memory. Elements go into each other at most 500 times.

`Write(x, isHtml := true)` writes `<p></p>` and `<br/>`, as a page needs it. Reading HTML is something else, with tags that are never closed: `Parse` refuses it. For writing HTML from a text of a user there is [Markdown](Markdown.md).

## Proved

| | Statement |
|---|---|
| `ParseWrite` | `Parse(Write(x)) == Success(x)`, for every element whose names are names and whose texts have only characters that XML has (`IsRight`). So no text can become a tag, whatever is in it |
| `Attribute`, `All`, `Child`, `Elements` | give elements of this name |

Tested: 5000 random texts, most with a mistake in them, next to expat, the reader of Python and Firefox. Both read the same, except that this one says nothing about the inside of an XML declaration, and refuses names such as `&foo;` that only a file elsewhere would explain.
