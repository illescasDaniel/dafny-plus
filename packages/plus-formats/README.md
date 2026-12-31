<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-formats</h1>

<p align="center"><b>YAML, XML and Markdown, for texts that anyone may have written.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
</p>

<!-- from packages/plus-formats/tests/ReadmeTests.dfy -->
```dafny
var job :- Yaml.OfText(JobSchema(), settings);              // "line 3: ...", or "name is missing"

var rss :- Xml.Parse(feed);
var titles := rss.Child("channel").GetOr(rss).All("item");

var page := Markdown.ToHtml("# " + job.name);               // safe for a page, whoever wrote it
```

| | | Proved |
|---|---|---|
| [Yaml](src/Yaml.md) | settings, read into your datatypes by a schema, and written | no name is there twice |
| [Xml](src/Xml.md) | feeds, SVG, office files: a tree that is read and written | what is written is read back the same |
| [Markdown](src/Markdown.md) | CommonMark with tables, as values and as HTML | no text gets out of its place in the HTML, and no link runs a script |

[TOML](../plus-core/src/Toml.md), [JSON](../plus-core/src/Json.md) and [CSV](../plus-core/src/Csv.md) are in plus-core.

Each of these formats has a way in which reading a text did more than reading: objects made by YAML, files loaded by XML, scripts in Markdown. Here reading only gives a value.
All of them end with a message for any text, need time that grows with its length and not with its square, and work in web pages too, as there is no C#.
How they compare in speed: [benchmarks](../../docs/benchmarks.md#regular-expressions-and-formats).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
