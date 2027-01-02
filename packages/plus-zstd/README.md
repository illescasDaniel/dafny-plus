<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-zstd</h1>

<p align="center"><b>.zst files: smaller than gzip, and fast to unpack.</b></p>

<p align="center">
  <img alt="Dafny with C# externs" src="https://img.shields.io/badge/Dafny-with%20C%23%20externs-c9552a">
  <img alt="Needs plus-sys, plus-core" src="https://img.shields.io/badge/needs-plus--sys%2C%20plus--core-4d6b65">
</p>

<!-- from packages/plus-zstd/tests/ReadmeTests.dfy -->
```dafny
var packed := Zstd.Compress(bytes);                            // the content of a .zst file
var back :- Zstd.Decompress(packed, 10_000_000);               // never more than this, whatever `packed` says
```

Files of any size, such as some texts out of a large archive:

<!-- from packages/plus-zstd/tests/ReadmeTests.dfy -->
```dafny
var file := Zstd.Open(path);                                   // "words.tar.zst", of any size: it is read in pieces
if file.Failure? { return Failure(Files.Describe(file.error)); }
var wanted := (name: string) => if Archive.EndsWith(name, ".txt") then Some(Text.Replace(name, "/", "-")) else None;
var written := Archive.ExtractSome(file.value, folder, wanted, limit := 2_000_000_000);
```

## Good to know

- **Nothing to install**: zstd in C#, 3 MB of a native executable.
- **Safe with files of strangers**: no more than you accept, for what is in it and for the memory that it needs, and damage is an error.
- **Apart from [plus-sys](../plus-sys/README.md)**, which has gzip, zlib and Brotli without a library.

All details: [Zstd](src/Zstd.md).

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
