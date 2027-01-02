# Plus.Qr

QR codes (ISO/IEC 18004, model 2) in byte mode. Pure Dafny, no externs. Package `plus-formats`.

```dafny
import Plus.Qr
import Plus.Utf8

var code := Qr.Encode(Utf8.Encode("http://10.0.0.5:8080"));     // None: too long for a QR code
if code.Some? {
  var svg := Qr.ToSvg(code.value);                             // black on white, 8 pixels to a module
}
```

| | |
|---|---|
| `Encode(bytes, level := Medium)` | `Option<Code>`: the smallest version that holds the bytes, with the mask that is easiest to read |
| `EncodeAs(bytes, level, version, forced := None)` | a given version (1 to 40), and a given mask (0 to 7) if you like. `\|bytes\| <= Capacity(version, level)` |
| `Code(size, dark)` | `size * size` modules, row by row; 21 to 177 |
| `Level` | `Low`, `Medium`, `Quartile`, `High`: about 7, 15, 25 and 30 percent of the code can be lost |
| `Capacity(version, level)`, `VersionFor(length, level)` | how many bytes fit; version 40 holds 2953, 2331, 1663 and 1273 |
| `ToSvg(code, quiet := 4, scale := 8)` | an SVG picture with a margin of `quiet` modules |

- Byte mode only: digits and capitals would fit into smaller codes with the numeric and alphanumeric modes. No ECI: a reader takes the
  bytes as it likes, and most take them for UTF-8.
- To show a code in a page or a terminal, read `code.dark[y * code.size + x]`, and keep a light margin of 4 modules.
- About 0.7 ms for 100 bytes and 10 ms for 2000, most of it to try the 8 masks. With `forced`, that part is left out.

Proved: no index out of range; `Encode` gives `None` exactly when no version holds the bytes, and else a code of the smallest one that does;
the error correction codewords of each block are the remainder of the division by which Reed-Solomon defines them (`Remainder`). The tables of
the standard, the places of the modules and the choice of the mask are not proved: tests compare whole codes with those of another writer,
which ZXing reads.

Tested by `tests/QrTests.dfy`.
