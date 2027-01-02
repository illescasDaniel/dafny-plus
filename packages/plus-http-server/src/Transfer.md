# Plus.Http.Transfer

Files that are larger than memory, up and down, in a `StreamHandler` of [`Plus.Http.Server`](Server.md). Package `plus-http-server`.

```dafny
// An upload: a form with files. In a method that returns Result<_, Transfer.Error>; Transfer.Refusal(error) is the answer for a failure.
var form :- Transfer.FormReader.Open(request, stream);
while true invariant form.Valid() invariant fresh(form) decreases * {
  var part :- form.NextPart();                              // name, fileName, contentType; the body is still to come
  if part.None? { break; }
  if part.value.IsFile() {
    var size :- form.SaveTo("uploads/" + id, 5_000_000_000);
  } else {
    var text :- form.ReadAll(1000);                         // a small field, as bytes
  }
}

// A download: all of the file, or the part that the request asks for.
var head := EmptyResponse(200).WithHeader("Content-Type", "application/pdf");
var r := Transfer.ServeFile(stream, request, "report.pdf", head);
return match r case Success(_) => None case Failure(NotSaved(_)) => Some(NotFoundResponse()) case _ => Some(EmptyResponse(500));
```

- A form with more than 1000 parts is refused (`NotRead(TooManyFields)`, which `Refusal` answers with 413). For uploads of very many
  files, `FormReader.Open(request, stream, mostParts := 20_000)`: each part takes the same time, however many came before.
- `form.Read()` gives the body of a part piece by piece, `[]` at its end. `NextPart` skips what you did not read.
- `SaveTo(path, limit)` writes into a file of the same folder, and moves it to `path` when it is complete: it **replaces** a file that is there. When something goes wrong, also when
  it is larger than the limit, nothing is left of it, and an older file at `path` stays.
  Choose the path yourself: the file name of a part can be anything.
- The whole request still has the limit of `Server.Streaming(verb, path, handler, maxBodyBytes)`: set it there.
- `Attachment(fileName)` is the header that makes a browser save a download instead of showing it. A name
  that is not ASCII goes there twice, once for old clients.
- `ServeFile(stream, request, path, head)` answers `Range` with 206 or 416, so that a download that broke off goes on (`curl -C -`) and a video
  can be started in the middle, and `If-None-Match` with 304. It adds `Content-Length`, `Accept-Ranges`, `ETag` (made of time and size, unless
  `head` has one) and `Last-Modified`. The rules are those of [`Plus.Http.Ranges`](../../plus-http/src/Ranges.md). Give it a route for `GET`;
  `HEAD` goes there too.
- `SendFile(stream, path, head)` sends all of the file, whatever the request says.
- Both send the file without bringing it into the program (`stream.SendFrom`), 256 KiB at a time, so its size does not matter: 1 GB over
  loopback takes about half a second, with 30 to 100 MB of memory for the process. A file that becomes shorter breaks the connection.

Proved: `CutIsRight`, that a body is cut at the same places however its bytes arrive. The format is that of
[`Plus.Http.Forms`](../../plus-http/src/Forms.md).

Downloads are tested by `tests/DownloadTests.dfy`, and uploads by `tests/SessionTests.dfy`: files full of beginnings of boundaries, sent in pieces of 1 to 7 bytes, limits, bodies that end too early.
