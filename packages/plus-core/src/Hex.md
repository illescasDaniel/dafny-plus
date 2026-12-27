# Plus.Hex

Bytes as hexadecimal text. Pure Dafny, no externs.

```dafny
import Plus.Hex

Hex.OfBytes([0x00, 0xFF])   // "00ff"
Hex.ToBytes("00FF")         // Success([0x00, 0xFF])
```

`ToBytes` accepts both cases and fails on an odd number of digits and on anything that is not a digit;
`Describe(error)` says it for people.

Proved: `ToBytes(OfBytes(bytes)) == Success(bytes)` (`ToBytesOfBytes`).
