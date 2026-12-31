<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-s3</h1>

<p align="center"><b>Files in buckets: Amazon S3 and all that speak like it.</b></p>

<p align="center">
  <img alt="Dafny, without C#" src="https://img.shields.io/badge/Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-http, plus-formats, plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--http%2C%20plus--formats%2C%20plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-s3/tests/ReadmeTests.dfy -->
```dafny
var _ :- photos.Upload("ana/1.png", path, "image/png");
var bytes :- photos.Get("ana/1.png");                          // None when it is not there
var link :- photos.Link("ana/1.png", now, seconds := 600);     // for a browser, without the keys
```

`photos` is `S3.Bucket("photos", Aws.Keys(id, secret), "eu-west-1")`.

MinIO, Cloudflare R2, Backblaze B2, Google Cloud Storage and others have an address: `endpoint := Some("http://localhost:9000")`.

## Good to know

- **Proved: a signature is for one request.** Nobody can take it and send another one.
- **Large files** go piece by piece, up to 5 GB, and a file that came only by half is never there.
- **What can be done twice is tried again** when the network or the service fails.
- **The clock has to be right** within 15 minutes, or the service refuses everything.

All details: [S3](src/S3.md), [Aws](src/Aws.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
