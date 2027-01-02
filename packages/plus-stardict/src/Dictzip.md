# Plus.Dictzip

`.dict.dz` files: gzip files in chunks, each of which can be unpacked without those before it. So one article is read out of 100 MB in less than a millisecond. Pure Dafny; the unpacking is `Compress.Inflate`, and [StarDict](StarDict.md) puts both together.

| | |
|---|---|
| `ReadHead(bytes)` | the sizes of the chunks, from the first `MostOfHead` bytes of the file, as `Head(chunk, sizes, start, sum)` |
| `Starts(head)` | where each chunk begins in the file, and at the end where the last one ends |
| `PartFor(offset, size, chunk)` | which chunks have these bytes of the text: `Part(first, count, skip)` |
| `WriteHead(chunk, sizes)` | the head of a new file. Behind it come the chunks, `[3, 0]`, and the sum and the size as in every gzip file, which nothing here reads |

A file that `gzip` made is `Failure(NoDictzip)`: it has no such chunks. Files have at most 65,535 of them, and new ones 32,762, for which the format has room: with the usual 58,315 bytes in each that is 1.9 GB.

## Proved

| Lemma | Statement |
|---|---|
| `HeadBack` | the head is read as it was written, whatever is behind it |
| `PartIsRight` | in the chunks that `PartFor` names, behind `skip` bytes, are exactly the bytes that were asked for, and each of these chunks is needed |

Tested with files that were made for it, and with four dictionaries of up to 128 MB.
