// The API of the task list: for every endpoint, what it reads from the request, and the function of the Store that gets it.
// `Me` is the account that asks. An endpoint with it needs a token, and no function can be called for somebody else.
module TasksApi {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import opened Plus.Rest
  import opened Plus.Schema
  import opened Plus.Web
  import Model = TasksModel
  import Json = TasksModelDerived
  import Schemas = TasksSchemas
  import Store = TasksStore
  import Page = TasksPage
  import Plus.Format
  import Plus.Http.Forms
  import Plus.Http.RateLimit
  import Plus.Http.Transfer
  import Plus.Logins
  import Plus.Utf8

  const Account: Input<nat> := Me(Ids())
  const Id: Input<nat> := Path("id", Ids())

  const FilterInput: Input<Store.Filter> :=
    Input5(OptionalQuery("done", Bools()), OptionalQuery("project", Strings()),
           OptionalQuery("search", StringsBetween(1, 100), "Part of the title"), OptionalQuery("dueBefore", Times()),
           QueryOr("sort", Choice([("age", Store.ByAge), ("due", Store.ByDue), ("priority", Store.ByPriority)]), Store.ByAge),
           MakeFilter)

  function MakeFilter(done: Option<bool>, project: Option<string>, search: Option<string>, due: Option<int>, sorting: Store.Sorting)
    : Store.Filter
  {
    Store.Filter(done, project, search, due, sorting)
  }

  const ForTasks: Endpoints := [
    Get("/tasks", Input4(Account, FilterInput, QueryOr("page", Positives(1_000_000), 1), QueryOr("size", Positives(100), 20), Store.ListTasks))
      .Returns(Schemas.TaskPages()).Summary("Your tasks, page by page")
      .Tool("list_tasks", "Lists or searches the tasks of the user. Without arguments: the oldest 20, done or not."),
    Post("/tasks", Input2(Account, Body(Json.NewTaskSchema()), Store.AddTask))
      .Creates(Json.TaskSchema(), PlaceOfTask).Summary("Add a task").Tool("add_task"),
    Get("/tasks/{id}", Input2(Account, Id, Store.ReadTask))
      .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("One task").Tool("read_task"),
    Patch("/tasks/{id}", Input3(Account, Id, Body(Json.TaskChangeSchema()), Store.ChangeTask))
      .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("Change some of a task")
      .Tool("change_task", "Changes a task, for example whether it is done. What is left out stays as it is."),
    Delete("/tasks/{id}", Input2(Account, Id, Store.RemoveTask))
      .ReturnsNothing().AnswersOnly(404).Summary("Remove a task")
      .Tool("remove_task", "Removes a task for good. To say that it is done, use change_task."),
    Post("/import", Input2(Account, Body(Schemas.ManyNewTasks()), Store.ImportTasks))
      .Returns(Schemas.Counts(), 201).Summary("Add many tasks, all or none"),
    Get("/projects", Input1(Account, Store.ListProjects))
      .Returns(ListOf(Json.ProjectSchema())).Summary("Your projects").Tool("list_projects"),
    Get("/statistics", Input1(Account, Store.ReadStatistics))
      .Returns(Json.StatisticsSchema()).Summary("Your tasks and files in numbers").Tool("read_statistics")]

  const ForFiles: Endpoints := [
    Post("/tasks/{id}/files", Input3(Account, Id, FormFile("file"), Store.AttachFile))
      .Creates(Json.AttachmentSchema(), PlaceOfFile).AnswersOnly(404).Summary("Add a file to a task"),
    Get("/tasks/{id}/files", Input2(Account, Id, Store.ListFiles))
      .Returns(ListOf(Json.AttachmentSchema())).Summary("The files of a task").Tool("list_files"),
    Get("/tasks/{id}/files/{file}", Input3(Account, Id, Path("file", Ids()), Store.ReadFile))
      .Responds(200, "application/octet-stream", FileResponse).AnswersOnly(404).Summary("What is in a file")]

  const ForAnybody: Endpoints := [
    Get("/", Pure(NoInput(Page.Html))).Responds(200, "text/html; charset=utf-8", PageResponse).Summary("The page for browsers"),
    Get("/health", NoInput(Store.Health)).ReturnsNothing().AnswersOnly(503).Summary("Is the database there?"),
    Post("/accounts", Input1(Body(Schemas.NewAccounts()), Store.Register))
      .Returns(Json.AccountSchema(), 201).AnswersOnly(409)
      // One address can make a hundred at once, and then one more every six seconds.
      .Limited(RateLimit.Limit(100, 600_000)).Summary("Make an account, and get its token"),
    Post("/session", Input2(Body(Schemas.Tokens()), Logins.TokenInput(Store.Policy), Store.LogIn))
      .Responds(204, "", Logins.WithCookie(Store.Policy)).AnswersOnly(401).Summary("Log a browser in: gives it a cookie"),
    Delete("/session", Input2(Account, Logins.TokenInput(Store.Policy), Store.LogOut))
      .Responds(204, "", Logins.WithoutCookie(Store.Policy)).Summary("Log a browser out")]

  function PlaceOfTask(task: Model.Task): string { "/tasks/" + Format.Nat(task.id) }

  // Below the path of the request: /tasks/7/files/12.
  function PlaceOfFile(file: Model.Attachment): string { Format.Nat(file.id) }

  function PageResponse(html: string): Response { BytesResponse(200, "", Utf8.Encode(html)) }

  // Somebody sent this file. A browser saves it, and does not take it for a page of this server.
  function FileResponse(file: Store.FileRow): Response {
    BytesResponse(200, "", file.content).AddHeader("Content-Disposition", Transfer.Attachment(file.about.name).1)
      .WithHeader("X-Content-Type-Options", "nosniff")
  }

  const TaskApp := App("Tasks", "1.0", ForAnybody + ForTasks + ForFiles, Store.Migrations,
    login := Some(Store.WhoIs), cookie := Some(Logins.CookieName(Store.Policy)),
    instructions := "The to-do list of the user. Times are in ISO 8601, in UTC.",
    // A WebSocket that tells what happens to the tasks of an account.
    feed := Some(Feed("/live", ToText(Schemas.Happenings(), Model.Ready))))
}
