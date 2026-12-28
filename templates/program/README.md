# plus-program

Adds the numbers on standard input. A start for command-line programs with
[dafny-plus](../../README.md): the logic in `src/Total.dfy` is pure and proved, `src/Main.dfy` has the effects.

```bash
../../scripts/dafny-plus.sh verify     # while you change it: proves your files and not the packages; `test` instead runs the tests
```

```bash
lem lock && lem build                  # prove everything (lock again when the dependencies change)
```

```bash
lem test                               # run the {:test} methods
```

```bash
../../scripts/dafny-plus.sh build      # one native executable: bin/plus-program
```

```bash
printf '1\n2\n' | bin/plus-program
```
