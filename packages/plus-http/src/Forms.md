# Plus.Http.Forms

Bodies of web forms, with files (`multipart/form-data`) and without (`application/x-www-form-urlencoded`). Pure.

```dafny
import Plus.Http.Forms

match Forms.FieldsOf(request)                     // Result<seq<Part>, Error>
case Failure(error) => BadRequestResponse("not a form")
case Success(parts) =>
  var title := Forms.TextOf(parts, "title");      // Option<string>
  var photo := Forms.FileOf(parts, "photo");      // Option<Part>: name, fileName, contentType, body
```

- With `Plus.Rest`, `FormField` and `FormFile` do this and say what is wrong.
- **The file name and the type are what the client says.** Do not use the name as a path: save under a name of your own.
- `FileOf` is `None` when the user chose no file. `FilesOf` gives all of `<input type="file" multiple>`; `PartsNamed` all fields of
  a name.
- The body is in memory, so `Config.maxBodyBytes` is the limit for all files together. For larger ones, see
  [`Plus.Http.Transfer`](../../plus-http-server/src/Transfer.md), which reads the same format piece by piece.
- At most 1000 fields, and 8 KiB of headers for each.
- `Error = NotAForm | Malformed | WrongHeader | TooManyFields`.

- Names and file names are read as browsers, curl and most libraries write them: `%22` is a quote, `%0D%0A` a line break, `\"` a quote too, and
  any other `\` is one. Nobody escapes `%`, so a file that is really called `a%22.txt` arrives as `a".txt`. `Write` writes the same way.

For clients: `Write(parts, boundary)` makes a body from `TextPart(name, text)` and `FilePart(name, fileName, contentType, bytes)`,
`ContentTypeOf(boundary)` its header. The boundary must be in none of the parts, so take a new `Random.Uuid()` each time.
`JsonClient.AskWithForm` sends it.

Proved: `PiecesOfJoined`, that cutting a body gives back the parts it was made of, whatever bytes they have, as long as the
boundary is in none of them; `FindInMore`, what may be given out before the rest of the bytes is there. The headers of the
parts are tested, not proved.

`Find`, which looks for the boundary, steps over long bodies by as many bytes as the boundary has where it can (Boyer, Moore and Horspool),
so a large upload is not looked at byte by byte. Proved: it finds the same first place.

Tested by `tests/FormsTests.dfy`.
