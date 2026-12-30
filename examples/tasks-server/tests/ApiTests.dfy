// What people see of the server, and of each other, as given, when, then.
module TasksApiTests {
  import opened Plus.Like
  import opened Plus.Test
  import opened TasksApi
  import opened TasksModel
  import opened TasksModelDerived
  import Plus.Sqlite

  method {:site} Open() returns (site: Site)
    decreases *
  {
    var db := Sqlite.OpenMemory();
    site := InProcess(TaskApp, db);
  }

  // ---------------------------------------------------------------- steps

  function Register(name: string): Step { PostText("/accounts", "{\"name\":\"" + name + "\"}") }

  // Everybody registers with a name, and is known by the token in the answer.
  function LoggedIn(name: string): Step {
    Register(name).AndThen(AccountSchema(), (account: Account) => HasToken(name, account.token))
  }

  function AddTask(title: string): Step { PostText("/tasks", "{\"title\":\"" + title + "\",\"project\":\"home\"}") }

  function SendFile(path: string, text: string): Step {
    PostText(path, "--frontier\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.txt\"\r\nContent-Type: text/plain\r\n\r\n" + text
      + "\r\n--frontier--\r\n", "multipart/form-data; boundary=frontier")
  }

  // ---------------------------------------------------------------- scenarios

  function {:scenario} NamesAreTaken(): Scenario {
    Scenario("a name belongs to one account")
      .Given(LoggedIn("Ana"))
      .When(Register("Ana"))
      .Then(Status(409))
      .Then(Has([("detail", Is("The name is taken."))]))
  }

  function {:scenario} AddsATask(): Scenario {
    Scenario("Ana adds a task")
      .Given(LoggedIn("Ana"))
      .When(AddTask("Milk"))
      .Then(Status(201))
      .Then(HasHeader("Location", "/tasks/1"))
      .When(Get("/tasks/1"))
      .Then(Has([("id", IsNumber(1)), ("title", Is("Milk")), ("done", IsBool(false))]))
  }

  // Whatever Ben tries, there is no such task.
  function {:scenario} {:cases [Get("/tasks/1"), PatchText("/tasks/1", "{\"done\":true}"), Delete("/tasks/1"), Get("/tasks/1/files/1")]}
    KeepsTasksApart(step: Step): Scenario
  {
    Scenario("the task of somebody else")
      .Given(LoggedIn("Ana"))
      .Given(AddTask("Milk"))
      .Given(LoggedIn("Ben"))
      .When(step)
      .Then(Status(404))
      .When(AsNobody(step))
      .Then(Status(401))
      .When(Get("/tasks"))
      .Then(Has([("items", Count(0))]))
      .When(By("Ana", Get("/tasks/1")))
      .Then(Has([("done", IsBool(false))]))
  }

  function {:scenario} KeepsFiles(): Scenario {
    Scenario("a file for a task")
      .Given(LoggedIn("Ana"))
      .Given(AddTask("Milk"))
      .When(SendFile("/tasks/1/files", "A"))
      .Then(Status(201))
      .Then(HasHeader("Location", "/tasks/1/files/1"))
      .When(Get("/tasks/1/files/1"))
      .Then(BodyContains("A"))
  }

  function {:scenario} KnowsItsTokens(): Scenario {
    Scenario("a token that nobody has")
      .When(PostText("/session", "{\"token\":\"nobody\"}"))
      .Then(Status(401))
      .Then(Has([("detail", Is("This token is not known."))]))
  }

  function {:scenario} NothingBreaks(): Scenario {
    Scenario("whatever is asked, the answer is one that the API describes")
      .Given(LoggedIn("Ana"))
      .When(Explore(TaskApp).Without("DELETE /session"))
  }
}
