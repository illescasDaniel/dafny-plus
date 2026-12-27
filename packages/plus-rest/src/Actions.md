# Plus.Actions

`Get`, `Post`, `Put`, `Patch` and `Delete` for a table of endpoints whose inputs make **actions**: values of a datatype of your own, which a class
of yours carries out ([`Plus.RestServer`](RestServer.md)). Package `plus-rest`.

```dafny
Get("/notes/{id}", Input1(Path("id", Ids()), (id: nat) => ReadNote(id)))       // Endpoint<Action>
```

They are a module of their own because [`Plus.Web`](../../plus-web/src/Web.md) has functions with the same names, whose inputs call your functions.
Open one of the two.
