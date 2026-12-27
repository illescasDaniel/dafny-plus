// Plus.Actions: endpoints for a service of your own, a class whose method gets the actions (see Plus.RestServer). An endpoint
// is a method, a path, and how a request becomes an action:
//
//   datatype Action = ListNotes(limit: nat) | CreateNote(note: NewNote) | ReadNote(id: nat)
//
//   Get("/notes", Input1(QueryOr("limit", NatsBetween(1, 100), 20), limit => ListNotes(limit)))
//   Post("/notes", Input1(Body(NewNoteSchema()), note => CreateNote(note)))
//   Get("/notes/{id}", Input1(Path("id", Ids()), id => ReadNote(id)))
//
// For most programs, Plus.Web is less work: its endpoints call your functions, and there are no actions.
module Plus.Actions {
  import opened Http.Message
  import opened Rest

  function Get<Action>(path: string, input: Input<Action>): Endpoint<Action> { At(GET, path, input) }
  function Post<Action>(path: string, input: Input<Action>): Endpoint<Action> { At(POST, path, input) }
  function Put<Action>(path: string, input: Input<Action>): Endpoint<Action> { At(PUT, path, input) }
  function Patch<Action>(path: string, input: Input<Action>): Endpoint<Action> { At(PATCH, path, input) }
  function Delete<Action>(path: string, input: Input<Action>): Endpoint<Action> { At(DELETE, path, input) }
}
