# Jars

Money in six jars, as a desktop program. Each month fills them, and what you take out lowers the level. **Every line of it is Dafny, also the page in the window.**

<p align="center"><img src="../../assets/jars.webp" alt="Jars: a shelf with six glass jars, each filled as high as money is left for home, food, travel, health, fun and gifts, and below it what was taken out for food." width="880"></p>

```bash
scripts/dafny-plus.sh build examples/jars
```

```bash
examples/jars/bin/jars
```

One file of 5.5 MB. On Linux it needs `libwebkit2gtk-4.1-0`. To change it, run `dafny-plus dev` in this folder: the window shows each change of the page after some seconds.

| In | |
|---|---|
| [Model.dfy](src/Model.dfy) | the entries and the sums. The page and the program both use it |
| [Page.dfy](src/Page.dfy) | what the window shows, with [plus-ui](../../packages/plus-ui/README.md) |
| [Calls.dfy](src/Calls.dfy) | what only a program can do, with [plus-desktop](../../packages/plus-desktop/README.md): its file, dialogs, the menu, messages |
| [Main.dfy](src/Main.dfy) | opens the window |

## How the page calls the program

A function of the program has `{:call}`:

<!-- from examples/jars/src/Calls.dfy -->
```dafny
function {:call} Remove(id: nat): Task<Book> { Keep((book: Book) => book.(entries := Removed(book.entries, id))) }
```

`dafny-plus derive src` writes a function with the same name and types for the page, and the page has it in a click:

<!-- from examples/jars/src/Page.dfy -->
```dafny
        Button("Put back").Says("Put back " + entry.what).OnClick(Ask(use, problem, Program.Remove(entry.id))).Style(L.Small)
```

No text and no number goes from one to the other without its type: change `Remove`, and the page does not compile until it fits.

## What is proved

- **The jars add up** to all that was spent, for every list of entries and every month (`JarsAddUp`).
- **A new entry lowers its own jar by its amount, and no other one** (`Added`).
- **A jar never flows over, and is empty when nothing is left** (`Level`). This is the height of the drawing.
- **Importing what was exported changes nothing** (`KnownEntriesStay`), and each amount that the page writes is read as the same amount (`MoneyIsRead`).

[The tests of the page](tests/PageTests.dfy) say what somebody does and sees, without the program, and run [without a browser or in one](../../packages/plus-ui-test/README.md). [Those of the program](tests/JarsTests.dfy) need no window and no
disk.
