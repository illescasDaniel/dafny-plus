# Plus.TypeScript

The types of a [schema](Schema.md) in TypeScript, so that a page or a program in TypeScript and one in Dafny agree on what they send.

```dafny
TypeScript.Declarations([NoteSchema().shape])
```

```ts
export type Note = {
  /** What it is about */
  title: string;
  tags?: string[];
  due: number | null;
};
```

| | |
|---|---|
| `Declarations(shapes)` | `export type` for each object and union in these shapes, each name once |
| `TypeOf(shape)` | the type of one value: `string`, `Note[]`, `"red" \| "blue"` |
| `CanBeConstant(name)` | whether it can name a constant or a function; `export` cannot |
| `NameOf(name)` | a name that TypeScript takes: `Page_of_notes` for "Page of notes" |

A property that can be left out has a `?`. Several constructors with fields are a union with the tag in each, so TypeScript narrows it in an `if`. Limits, such as at most 80
characters, have no type in TypeScript: Dafny checks them when it reads the value.

Windows use this by themselves: [`[embed] types`](../../../tools/README.md#embed-a-page-in-the-program). It is text, so nothing is proved about what TypeScript makes of it; the compiler of
TypeScript reads it in the checks of the templates.
