# Plus.Http.Compression

Smaller responses for clients that understand them, and requests that come compressed. Package `plus-http-server`.

```dafny
var app := new Compression.Compressed(api);                      // Brotli or gzip, as Accept-Encoding says
var both := new Compression.Decompressed(app, 10 * 1024 * 1024);     // unpacks bodies with a Content-Encoding
```

- `Compressed(next, leastBytes)` compresses text (`text/*`, JSON, XML, JavaScript, ...) from 1 KiB on, with the fast setting. Pictures and
  archives are left alone, as is what has a `Content-Encoding` already, and what says `Cache-Control: no-transform`.
- It sets `Vary: Accept-Encoding`, and makes an `ETag` a weak one, as caches need it.
- **Not for pages that show a secret next to something a stranger chose**: over HTTPS, the size of the compressed page tells about the secret
  (the BREACH attack). Give those `no-transform`.
- `Decompressed(next, maxBodyBytes)` has a limit for what comes out: 413 above it. 415 for a coding it does not know, 400 for bytes that are not
  what they say.
- Live handlers (`Server.Streaming`) are not compressed.

Proved: `ChoiceIsLiked`, that a client never gets a coding it refused. Compressing itself is [`Plus.Compress`](../../plus-sys/src/Compress.md).

Tested by `tests/SessionTests.dfy`.
