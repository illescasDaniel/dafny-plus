# Plus.JsonBytes

JSON as the bytes that go into a file or an answer, without making its text first. Pure Dafny, no externs.

```dafny
import Plus.JsonBytes

JsonBytes.Write(json)        // seq<uint8>, the same as Utf8.Encode(Json.Write(json))
JsonBytes.WriteLine(json)    // and "\n" after it
```

`Plus.Http.Message.JsonResponse` uses it, so services have it already. Use it for large answers of your own, and for files with
`Files.Writer.WriteBytes`. For small programs `Json.Write` is as good.

Proved: the bytes are those of `Utf8.Encode(Json.Write(json))`; that is the definition of the function.

Tested by `tests/JsonBytesTests.dfy`.
