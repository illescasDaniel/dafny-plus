# Plus.Http.Ranges

What a request gets of something that has a size, such as a file (RFC 9110): all of it, a part (`Range`), or nothing, because it has it
already (`If-None-Match`). Pure. For files on disk, [`Plus.Http.Transfer.ServeFile`](../../plus-http-server/src/Transfer.md) does all of this.

```dafny
import Plus.Http.Ranges

var download := Ranges.Prepare(request, head, |bytes|, None);     // head: a 200 with its Content-Type
download.head.(body := bytes[download.from..download.from + download.length])
```

| | |
|---|---|
| `Wanted(header, size)` | what a `Range` header asks: `Whole`, `Part(first, last)` (both included) or `Beyond`. `bytes=2-5`, `bytes=2-`, `bytes=-3` |
| `Choose(request, tag, lastModified, size)` | the same with the conditions, and `Unchanged`: the client has this version |
| `Prepare(request, head, size, time)` | a `Download(head, from, length)`: status 200, 206, 304 or 416, the headers, and which bytes are the body |
| `NamesTag(header, tag)`, `IsStill(validator, tag, lastModified)` | `If-None-Match` and `If-Range` on their own |
| `HttpDate(ms)`, `TagOf(size, ms)` | `Sun, 06 Nov 1994 08:49:37 GMT`, and the tag made of time and size |

- Only `GET` gets parts; only `GET` and `HEAD` get `Unchanged`.
- One part at a time: who asks for several gets the whole, which the standard allows. What is not understood is ignored.
- `If-Range` with another tag, or a weak one, gives the whole. A date in it must be exactly the `Last-Modified`.
- `If-Modified-Since`, `If-Match` and `If-Unmodified-Since` are not looked at.
- `Prepare` takes the `ETag` and `Last-Modified` of `head` when it has them. A `head` whose status is not 200 gets everything.
- For a `HEAD` request `length` is the size: send the headers, not the bytes.

Proved: a part is inside (`from + length <= size`), a part or a 416 is only for a `GET` with a `Range` whose `If-Range`, if there is one, is
this version, and `Unchanged` only for a `GET` or `HEAD` with `If-None-Match`. The parsing and the text of the headers are tested, not proved.

Tested by `tests/RangesTests.dfy`.
