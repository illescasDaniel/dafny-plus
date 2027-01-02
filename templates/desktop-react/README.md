# plus-desktop-react-app

A list of notes in a window. A start for desktop programs with [dafny-plus](../../README.md): verified Dafny behind a page in React and TypeScript.

You need Node.js for the page, and on Linux WebKitGTK for the window: `sudo apt install libwebkit2gtk-4.1-0`.

```bash
../../scripts/dafny-plus.sh dev        # opens the window. A change of the page is there at once; for one of the Dafny, start it again
```

| | |
|-|-|
| `src/Model.dfy` | what a note is, and what can happen to a list of them, with proofs |
| `src/Calls.dfy` | what the page can call |
| `src/Main.dfy` | the window and its menu. One second after the window is closed the program ends, also when a call still runs: [`endsWithin`](../../packages/plus-desktop/src/Desktop.md#when-the-window-is-closed) |
| `web/` | the page. `web/src/dafny.ts` has the types of the calls, and is written for you |

## A new call

1. Write a function in `src/Calls.dfy`:

   ```dafny
   function {:call} Remove(id: nat): Task<seq<Note>> { Notes.Change((notes: seq<Note>) => Without(notes, id)) }
   ```

2. Let `dafny-plus` write the rest, a schema for its input included:

   ```bash
   ../../scripts/dafny-plus.sh derive src
   ```

3. Call it: `import { remove } from "./dafny"`, then `await remove(3)`. The types are there after the next `dev`.

What a `Task` can do (files, dialogs, menus, notifications, other windows) is in [Desktop.md](../../packages/plus-desktop/src/Desktop.md).

## Ship it

```bash
../../scripts/dafny-plus.sh verify     # proves your files; `test` runs the tests, without a window
```

```bash
../../scripts/dafny-plus.sh build      # proves your files, builds the page, and makes one executable: bin/plus-desktop-react-app
```

```bash
../../scripts/dafny-plus.sh package    # an installer in bin/: a .deb on Linux, a .dmg on macOS, an .msi for Windows
```

The name, the icon and the maker of the program are in `[app]` of `lemmata.toml`. How to build for another system:
[the tool](../../tools/README.md).
