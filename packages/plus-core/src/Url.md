# Plus.Url

Whole URLs, percent-encoding, query strings and path segments (RFC 3986; `[` and `]` are also taken after the host, as browsers do). Pure Dafny, no externs.

```dafny
import Plus.Url

Url.PercentEncode("a b/ñ")              // "a%20b%2F%C3%B1"
Url.PercentDecode("a%20b")              // Success("a b")
Url.PercentDecode("100%")               // Failure(InvalidEscape)
Url.PathSegments("/users//a%20b/")      // Success(["users", "a b"])
Url.FormatPath(["users", "a/b"])        // "/users/a%2Fb": no text in a segment can add another one
Url.ParseQuery("q=a+b&lang=es&flag")    // Success([("q", "a b"), ("lang", "es"), ("flag", "")])
Url.Parameter(parameters, "q")          // Some("a b"): the first parameter with that name
Url.FormatQuery([("q", "a b")])         // "q=a%20b"

Url.ParseUrl("https://ana@example.com:8443/a?x=1#top")
// Success(Url("https", Some("ana"), "example.com", Some(8443), "/a", Some("x=1"), Some("top")))
Url.FormatUrl(url)

Url.Resolve(url, "../b?x=2")            // where that leads from there: https://ana@example.com:8443/b?x=2
Url.Link(url, " /a b\n")                // the same for a link in a page of others: https://ana@example.com:8443/a%20b
```

- `ParseUrl` reads absolute URLs with a host (`scheme://...`). The parts stay percent-encoded, to be decoded with
  the functions above. Scheme and host are put in lower case. No path is `""`, not `"/"`, and no port is `None`.
  `mailto:` is not read, and `Resolve` reads relative references.
- It checks the characters, that every `%` starts an escape, the scheme, the port, and that the host is not empty.
  It does **not** check that a host is a name that can exist or that `[...]` is a correct IPv6 address (`[:]` passes).
- `Resolve(base, reference)` says where a reference leads (RFC 3986, section 5.2): a redirect, a map of a site, your own data. It is as strict as `ParseUrl`. The result is valid, and has no `.` or `..` in its path, also
  not as `%2e`. URLs without a host, such as `mailto:a@b.c`, are failures. All other schemes are not, and `javascript://a/%0Aalert(1)` is a script: look at `scheme`.
- `Link(page, href)` is `Resolve` for links in pages of others. People and attackers write `/\evil.com` or `java<TAB>script:`, and browsers forgive that. So does this: the result has the scheme, host, port and path to which a
  browser would go, or it is a failure. It is always `http` or `https`. That was compared with the URLs of Node for 40,000 generated pairs of a page and a link: only numbers as hosts differ, which stay as they
  are written. What is proved is the form of the result.
  **Go on with the result, never with the text of the link:** what you checked is `FormatUrl(result)`, whole, and not its `path`, which can start with `//`.
- Neither says whether a host is a good one. `http://2130706433/` and `http://0x7f.1/` are this machine too, for browsers and .NET, and so is any name whose owner wants it. A service that fetches addresses of
  strangers needs a list of hosts that it may ask, or a network that keeps it from the others.
- Do two links lead to the same page? Compare what `Link` gives for them, with `fragment := None`: it has `/` for no path, and leaves out `:80` and `:443` where they are usual. Only `%7e` and `%7E` stay different.
- `PercentEncode` escapes every byte of the UTF-8 form except `A-Z a-z 0-9 - . _ ~`.
- `PercentDecode` is lenient about what was *not* escaped (plain text passes through) and strict
  about what was: a `%` needs two hexadecimal digits, and the decoded bytes must be UTF-8.
- In query strings `+` means a space; `FormatQuery` writes `%20` and never `+`.
- `datatype Error = InvalidEscape | InvalidText`, and from `ParseUrl` `InvalidCharacter(position) | InvalidScheme |
  InvalidHost | InvalidPort`. `Describe(error)` is a text for people.

Proved lemmas:

| Lemma | Statement |
|---|---|
| `DecodeEncodeBytes` | `DecodeBytes(EncodeBytes(bytes)) == Success(bytes)` |
| `PercentDecodeEncode` | `PercentDecode(PercentEncode(s)) == Success(s)` |
| `DecodeQueryComponentOfEncode` | an encoded value also survives decoding as a query component |
| `ParseQueryFormatQuery` | `ParseQuery(FormatQuery(p)) == Success(p)` |
| `PathSegmentsFormatPath` | `PathSegments(FormatPath(s)) == Success(s)` when no segment is empty |
| `ParseUrlFormatUrl` | `ParseUrl(FormatUrl(url)) == Success(url)` for every `url.Valid()` |
| `ResolveFormatUrl` | `Resolve(base, FormatUrl(url)) == Success(url)`: a whole URL leads to itself, when its path has no `.` or `..` |

Also proved: every URL that `ParseUrl`, `Resolve` and `Link` return is `Valid()`, and one of `Link` is `http` or `https`, with no dots in its path and no escape in its host.

Not here: more normalization than that, and international domain names.
