# Plus.JsonBytes

JSON as the bytes of a file, a request or an answer, without making its text in between. Pure Dafny, no externs.

```dafny
import Plus.JsonBytes

JsonBytes.Write(json)        // seq<uint8>, the same as Utf8.Encode(Json.Write(json))
JsonBytes.WriteLine(json)    // and "\n" after it
JsonBytes.Parse(bytes)       // Result<Json, Error>, the same as Json.Parse(text) of the text that Utf8.Decode(bytes) gives
```

`Plus.Http.Message.JsonResponse` uses it, so services have it already. Use it for large answers of your own, and for files with
`Files.Writer.WriteBytes`. For small programs `Json.Write` is as good.

`Parse` fails with `NotText(error)`, the error of `Utf8.Decode`, or with `NotJson(reason)`, the error of `Json.Parse`: the same error with
the same place, which counts characters and not bytes. `Request.BodyJson` and `Response.BodyJson` of `Plus.Http.Message` use it. For a
datatype with a schema, [`Schema.OfBytes`](Schema.md) is faster still: it does not make the tree either.

Proved: the bytes are those of `Utf8.Encode(Json.Write(json))`, and `Parse(bytes)` is `ParseText(bytes)`, which decodes and then
parses; these are the definitions of the functions. The loops of `Parse` read bytes, and each is proved to return what the function of
`Plus.Json` with its name returns for the text. What they do not read, such as JSON with an error, is read again from the text: so an
error is never a guess, and costs the time that it cost before.

For readers of single values (`Schema` is one): a `Source` is bytes that are text, `Value(s, i, depth)` is the JSON that begins at byte
`i` and the byte after it, and `ScanString`, `ScanBool`, `ReadDecimal` and `ScanTree` find it there.

Tested by `tests/JsonBytesTests.dfy`.
