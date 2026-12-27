# plus-program

Adds the numbers on standard input. A start for command-line programs with
[dafny-plus](../../README.md): the logic in `src/Total.dfy` is pure and proved, `src/Main.dfy` has the effects.

```bash
lem lock && lem build                  # prove it (lock again when the dependencies change)
```

```bash
lem test                               # run the {:test} methods
```

```bash
../../scripts/dafny-native.sh .        # one native executable: bin/plus-program
```

```bash
printf '1\n2\n' | bin/plus-program
```
