// smoke ADDRESS: tries a notes service that runs somewhere, such as the one of templates/service, for example after it was put on a server.
// It needs nothing of the service but its address, so that can be written in any language.
module Smoke {
  import opened Plus.Like
  import opened Plus.Test
  import opened Plus.TestRun
  import Plus.Console
  import Plus.Env
  import Plus.Text

  function AddNote(text: string): Step { PostText("/notes", @"{""text"":""" + text + @"""}") }

  // What the scenarios add stays there, so they remove it.
  function NotesComeAndGo(): Scenario {
    Scenario("a note can be added and removed")
      .When(AddNote("smoke"))
      .Then(Status(201))
      .Then(Has([("id", AnyNumber), ("text", Is("smoke"))]))
      .When(AtLocation(path => Steps([Get(path), Delete(path), Get(path)])))
      .Then(Status(404))
  }

  function RefusesNonsense(): Scenario {
    Scenario("what is no note is refused")
      .When(AddNote(""))
      .Then(Status(422))
      .When(PostText("/notes", "{\"text\":"))
      .Then(Status(400))
  }

  method Main(args: seq<string>)
    decreases *
  {
    if |args| != 2 || !(Text.StartsWith(args[1], "http://") || Text.StartsWith(args[1], "https://")) {
      var _ := Console.WriteErrorLine("usage: smoke http://ADDRESS");
      Env.Exit(64);
      return;
    }
    var failed := TryAll(Remote(args[1]), [NotesComeAndGo(), RefusesNonsense()]);
    if failed > 0 { Env.Exit(1); }
  }
}
