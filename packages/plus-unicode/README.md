<p align="center"><img src="../../assets/icon.svg" alt="dafny-plus icon" width="64" height="64"></p>

<h1 align="center">plus-unicode</h1>

<p align="center"><b>Normal forms, case folding and the kinds of characters, for texts in all scripts.</b></p>

<p align="center">
  <img alt="Pure Dafny" src="https://img.shields.io/badge/pure%20Dafny-no%20C%23-0d7c6b">
  <img alt="Needs plus-core" src="https://img.shields.io/badge/needs-plus--core-4d6b65">
</p>

`é` can be one character, or an `e` and an accent: two texts that look the same and are not equal. This package makes them equal, compares without capital letters in every script, and says which characters are marks or punctuation. A key for a search:

<!-- from packages/plus-unicode/tests/ReadmeTests.dfy -->
```dafny
function Key(word: string): string {
  var letters := Unicode.Fold(Unicode.Nfd(word));
  Unicode.Nfc(Without(letters))
}

function Without(s: string): string {
  if |s| == 0 then "" else
    var c := s[|s| - 1];
    Without(s[..|s| - 1]) + (if Unicode.IsMark(c) || Unicode.IsPunctuation(c) then "" else [c])
}
```

`Key("Café")`, `Key("CAFE\U{301}")` and `Key("cafe")` are all `"cafe"`, and `Key("Straße")` is `"strasse"`.

`Nfd`, `Nfc`, `Fold`, `Lower`, `SameFold`, `IsMark`, `IsPunctuation`, `IsLetter` and more: [all of it](src/Unicode.md).

- **Unicode 17.0**, the same as Go 1.27 and `golang.org/x/text`: compared for each of the 1,112,064 characters and for 200,000 texts made at random, and next to all of the official test.
- **Proved**: both normal forms of a text say the same, and making them twice changes nothing; no mark is lost or overtakes another one of its kind; ASCII stays as it is.
- **Fast**: a text that is already in its form is given back as it is, 2 ns for each character of ASCII, and what has to be changed takes 5 to 65 ns.
- Programs and pages alike. In a page it is 35 KB more, compressed.

---

Part of [dafny-plus](../../README.md) · [What is proved and what is trusted](../../docs/proofs-and-trust.md) · [All documents](../../docs/INDEX.md)
