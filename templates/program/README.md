# plus-program

Adds the numbers on standard input. A start for command-line programs with
[dafny-plus](../../README.md): the logic in `src/Total.dfy` is pure and proved, `src/Main.dfy` has the effects.

```bash
../../scripts/dafny-plus.sh verify     # proves your files; `test` instead runs the {:test} methods
```

```bash
../../scripts/dafny-plus.sh build      # proves them, and makes one native executable: bin/plus-program
```

```bash
printf '1\n2\n' | bin/plus-program
```

The packages were proved before their release. `lem lock && lem build` proves them again, on your machine, in some minutes.
