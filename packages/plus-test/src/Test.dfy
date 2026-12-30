// Plus.Test: tests of a service made with Plus.Web, as given, when, then.
//
//   function {:scenario} AddsANote(): Scenario {
//     Scenario("Ana adds a note")
//       .Given(LoggedIn("ana"))
//       .When(Post("/notes", NewNoteSchema(), NewNote("milk")))
//       .Then(Status(201))
//       .Then(Has([("id", AnyNumber), ("text", Is("milk"))]))
//   }
//
// A scenario is a value and does nothing by itself. `dafny-plus derive tests` writes the {:test} methods that try them.
module Plus.Test {
  import opened Std.Wrappers
  import opened Plans
  import Db
  import Format
  import Values = Json
  import Like
  import Rest
  import S = Schema
  import TestExplore
  import Text
  import Url
  import Web
  import Http.Client
  import Message = Http.Message

  // ---------------------------------------------------------------- scenarios

  // `parts` in the order in which they happen. `asked`: there is an answer to look at.
  datatype Scenario = Scenario(title: string, parts: seq<Moment> := [], asked: bool := false)
  {
    // What is there before. It has to go well: a request that is answered with 400 or more ends the scenario.
    function Given(step: Step): Scenario { this.(parts := parts + [Before(step)]) }

    // What is tried. It may be refused; that is for Then.
    function When(step: Step): Scenario { this.(parts := parts + [Tried(step)], asked := true) }

    // What is true of the last answer. After it, there can be another When.
    function Then(check: Check): Scenario
      requires asked
    {
      this.(parts := parts + [After(check)])
    }
  }

  datatype Moment = Before(step: Step) | Tried(step: Step) | After(check: Check)

  // ---------------------------------------------------------------- steps

  // What somebody does. Steps are values, so a function can make one of others: function LoggedIn(name: string): Step.
  datatype Step =
    // `known`: the endpoint, when the scenario names it.
    | Send(verb: Message.Method, path: string, query: seq<(string, string)>, headers: Message.Headers, body: string,
           known: Option<TestExplore.Known>)
    | InDatabase(plan: Plan<()>)
    // One after the other.
    | Steps(steps: seq<Step>)
    // A step made of the last answer, or why there is none.
    | Next(make: Web.Answer -> Result<Step, string>)
    // From now on `name` is the one who asks, and has this token. It sends nothing.
    | HasToken(name: string, token: string)
    // This step only, as somebody who has a token; "" is nobody, see AsNobody.
    | By(name: string, step: Step)
    // Many requests, made from what the endpoints say. The same `seed` makes the same ones.
    | Wander(endpoints: seq<TestExplore.Known>, requests: nat, seed: nat)
    // A step that cannot be: a mistake in the test.
    | Impossible(why: string)
  {
    // A parameter: for {name} in the path, or in the query.
    function With(name: string, value: string): Step {
      if !Send? then Impossible("With is for a request, right after it")
      else if known.Some? && name !in ParameterNames(known.value.parameters) then
        var names := ParameterNames(known.value.parameters);
        Impossible(known.value.Name() + " has no parameter \"" + name + "\"" + if names == [] then "" else ", but " + Text.Join(names, ", "))
      else if Text.Contains(path, "{" + name + "}") && value in ["", ".", ".."] then
        Impossible("\"" + value + "\" cannot be in a path: it would be another one")
      else if Text.Contains(path, "{" + name + "}") then this.(path := Text.Replace(path, "{" + name + "}", Url.PercentEncode(value)))
      else this.(query := query + [(name, value)])
    }

    // The body, written with its schema: Call(AddNote).Json(NewNoteSchema(), NewNote("milk")).
    function Json<T>(schema: S.Schema<T>, value: T): Step {
      if !Send? then Impossible("Json is for a request, right after it")
      else if known.Some? && !known.value.body.JsonBody? then Impossible(known.value.Name() + " takes no JSON")
      else if known.Some? && known.value.body.shape != schema.shape then Impossible(known.value.Name() + " takes JSON of another schema")
      else this.(headers := headers + [("Content-Type", "application/json")], body := S.ToText(schema, value))
    }

    function WithHeader(name: string, value: string): Step {
      if Send? then this.(headers := headers + [(name, value)]) else Impossible("WithHeader is for a request, right after it")
    }

    // For Explore: leaves an endpoint alone, such as Without("DELETE /session"), after which nobody is logged in.
    function Without(name: string): Step {
      if !Wander? then Impossible("Without is for Explore, right after it")
      else if !(exists e <- endpoints :: e.Name() == name) then Impossible("there is no endpoint " + name + " to leave out")
      else this.(endpoints := Others(endpoints, name))
    }

    // Goes on with what was answered, read with its schema:
    //   Post("/accounts", NewAccountSchema(), NewAccount(name)).AndThen(AccountSchema(), (a: Account) => HasToken(name, a.token))
    function AndThen<T>(schema: S.Schema<T>, next: T -> Step): Step { Steps([this, Answered(schema, next)]) }
  }

  function Request(verb: Message.Method, path: string, body: string := "", contentType: string := "application/json"): Step {
    var at := Text.IndexOf(path, '?');
    var query := if at.Some? then Url.ParseQuery(path[at.value + 1..]) else Success([]);
    if query.Failure? then Impossible("the query of " + path + " is not written well; for that, make a Send yourself")
    else Send(verb, if at.Some? then path[..at.value] else path, query.value, if body == "" then [] else [("Content-Type", contentType)], body, None)
  }

  // A path begins with /. It can have a query, "/notes?limit=3", and places for With: "/notes/{id}". A whole address is fine as well, as long as it is
  // that of the service: some say so in Location.
  function Get(path: string): Step { Request(Message.GET, path) }
  function Delete(path: string): Step { Request(Message.DELETE, path) }
  function Post<T>(path: string, schema: S.Schema<T>, value: T): Step { Request(Message.POST, path, S.ToText(schema, value)) }
  function Put<T>(path: string, schema: S.Schema<T>, value: T): Step { Request(Message.PUT, path, S.ToText(schema, value)) }
  function Patch<T>(path: string, schema: S.Schema<T>, value: T): Step { Request(Message.PATCH, path, S.ToText(schema, value)) }

  // A body as it is, also one that is no JSON: PostText("/notes", "{\"text\":").
  function PostText(path: string, body: string, contentType: string := "application/json"): Step { Request(Message.POST, path, body, contentType) }
  function PutText(path: string, body: string, contentType: string := "application/json"): Step { Request(Message.PUT, path, body, contentType) }
  function PatchText(path: string, body: string, contentType: string := "application/json"): Step { Request(Message.PATCH, path, body, contentType) }

  // A request to an endpoint of the API itself, so that its path is in one place only: Call(ReadNote).With("id", "1").
  function Call<A>(endpoint: Rest.Endpoint<A>): Step {
    var known := TestExplore.KnownOf([endpoint])[0];
    Send(endpoint.verb, endpoint.path, [], [], "", Some(known))
  }

  function Others(endpoints: seq<TestExplore.Known>, name: string): seq<TestExplore.Known> {
    if endpoints == [] then [] else (if endpoints[0].Name() == name then [] else [endpoints[0]]) + Others(endpoints[1..], name)
  }

  // Asks every endpoint, with values that its schemas take and with some that they refuse. The scenario fails when one answers 500 or a status that it
  // does not say, when an answer does not follow its schema, and when something is accepted that a schema refuses. Endpoints with files are left out.
  //   Scenario("nothing breaks").Given(LoggedIn("ana")).When(Explore(TasksApp))
  function Explore(app: Web.App, requests: nat := 300, seed: nat := 1): Step { Wander(TestExplore.KnownOf(app.endpoints), requests, seed) }

  // This step only, without a token.
  function AsNobody(step: Step): Step { By("", step) }

  function ParameterNames(parameters: seq<Rest.Parameter>): seq<string> {
    if parameters == [] then []
    else (if parameters[0].place in {Rest.InPath, Rest.InQuery} then [parameters[0].name] else []) + ParameterNames(parameters[1..])
  }

  // What a function of the store says, done right in the database. Not for a service somewhere else.
  function Stored<T>(plan: Plan<T>): Step { InDatabase(plan.As(())) }

  // A step made of the last answer: Answered(NoteSchema(), (note: Note) => Get("/notes/" + Str(note.id))).
  function Answered<T>(schema: S.Schema<T>, next: T -> Step): Step {
    Next((answer: Web.Answer) =>
      match S.OfText(schema, answer.text)
      case Success(value) => Success(next(value))
      case Failure(error) => Failure("the last answer cannot be read: " + S.DescribeReadError(error)))
  }

  // A step for the path that the last answer has in its header Location: after a POST, AtLocation(Get) reads what was made.
  function AtLocation(next: string -> Step): Step {
    Next((answer: Web.Answer) =>
      match answer.Header("Location")
      case Some(path) => Success(next(path))
      case None => Failure("the last answer has no Location"))
  }

  function Mapped<A, B>(all: seq<A>, f: A -> B): seq<B> { seq(|all|, i requires 0 <= i < |all| => f(all[i])) }

  // The number as a text, for a path: "/notes/" + Str(note.id).
  function Str(n: int): string { Format.Int(n) }

  // ---------------------------------------------------------------- checks

  // What should be true of an answer, in words, and what is wrong with this one: [] when nothing is.
  datatype Check = Check(what: string, problems: Web.Answer -> seq<string>)

  function Status(status: nat): Check {
    Check("status " + Format.Nat(status), (answer: Web.Answer) => if answer.status == status then [] else ["the status is " + Format.Nat(answer.status)])
  }

  // The body, read with its schema. `words` are for when it is not so.
  function Body<T>(schema: S.Schema<T>, holds: T -> bool, words: string := "a body for which this is true"): Check {
    Check(words, (answer: Web.Answer) =>
      match S.OfText(schema, answer.text)
      case Success(value) => if holds(value) then [] else ["it is not"]
      case Failure(error) => ["the body does not follow its schema: " + S.DescribeReadError(error)])
  }

  // The body is this value.
  function BodyIs<T>(schema: S.Schema<T>, value: T): Check {
    Check("the body", (answer: Web.Answer) =>
      match Values.Parse(answer.text)
      case Success(json) => (match Like.Difference(json, schema.write(value)) case Some(difference) => [difference] case None => [])
      case Failure(error) => ["the body is not JSON: " + Values.Describe(error)])
  }

  // Some places in the body, and nothing about the rest: Has([("id", AnyNumber), ("tags[0]", Is("home"))]).
  function Has(fields: Like.Fields): Check {
    Check(if fields == [] then "a body that has" else "a body that has " + Text.Join(Mapped(fields, (f: (string, Like.Like)) => if f.0 == "" then "it" else f.0), ", "), (answer: Web.Answer) =>
      match Values.Parse(answer.text)
      case Success(json) => if fields == [] then ["Has needs a place to look at"] else Like.Problems(json, fields)
      case Failure(error) => ["the body is not JSON: " + Values.Describe(error)])
  }

  function HasHeader(name: string, value: string): Check {
    Check(name + ": " + value, (answer: Web.Answer) =>
      match answer.Header(name)
      case Some(is_) => if is_ == value then [] else ["it is " + is_]
      case None => ["it is not there"])
  }

  // The body as text, for what is no JSON.
  function BodyContains(part: string): Check {
    Check("a body with \"" + part + "\"", (answer: Web.Answer) => if Text.Contains(answer.text, part) then [] else ["it is not there"])
  }

  // ---------------------------------------------------------------- where it is tried

  // `Here` is a service in this program, with its database; `There` one that runs somewhere, at "http://localhost:8080".
  datatype Site =
    | Here(site: Web.Site, db: Option<Db.Database>)
    | There(address: string, options: Client.Options, isForTests: bool)
    | Nowhere(why: string)

  // The app in this program, without a network: InProcess(NotesApp, Sqlite.OpenMemory()), where the method call needs a line of its own.
  method InProcess(app: Web.App, db: Result<Db.Database, Db.Error>) returns (site: Site)
    decreases *
  {
    match db {
      case Failure(error) => return Site.Nowhere("the database does not open: " + Db.Describe(error));
      case Success(db) =>
        var made := Web.NewSite(app, Some(db), isQuiet := true);
        if made.Failure? {
          db.Close();
          return Site.Nowhere(made.error);
        }
        return Here(made.value, Some(db));
    }
  }

  // For an app that needs no database.
  method WithoutDatabase(app: Web.App) returns (site: Site)
    decreases *
  {
    var made := Web.NewSite(app, isQuiet := true);
    return match made case Success(it) => Here(it, None) case Failure(why) => Site.Nowhere(why);
  }

  // A service that runs somewhere. What the scenarios add stays there, and what they delete is gone. `isForTests`: nobody needs what is there. Without
  // it, Explore is refused, which also calls what deletes.
  function Remote(address: string, isForTests: bool := false): Site {
    if !(Text.StartsWith(address, "http://") || Text.StartsWith(address, "https://")) || exists c <- address :: c <= ' ' || c in "@?#\\" then
      Site.Nowhere("\"" + address + "\" is no address of a service: write it as http://localhost:8080")
    else There(if Text.EndsWith(address, "/") && |address| > 0 then address[..|address| - 1] else address, Client.DefaultOptions.(followRedirects := false), isForTests)
  }
}
