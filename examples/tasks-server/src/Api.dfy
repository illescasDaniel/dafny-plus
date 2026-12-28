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

  const ForTasks: Endpoints := [
    Get("/tasks", Account.And(QueryOf(Json.FilterSchema())).And(QueryOr("page", Positives(1_000_000), 1)).And(QueryOr("size", Positives(100), 20)).To(Store.ListTasks))
      .Returns(Schemas.TaskPages()).Summary("Your tasks, page by page")
      .Tool("list_tasks", "Lists or searches the tasks of the user. Without arguments: the oldest 20, done or not."),
    Post("/tasks", Account.And(Body(Json.NewTaskSchema())).To(Store.AddTask))
      .Creates(Json.TaskSchema(), PlaceOfTask).Summary("Add a task").Tool("add_task"),
    Get("/tasks/{id}", Account.And(Id).To(Store.ReadTask))
      .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("One task").Tool("read_task"),
    Patch("/tasks/{id}", Account.And(Id).And(Body(Json.TaskChangeSchema())).To(Store.ChangeTask))
      .Returns(Json.TaskSchema()).AnswersOnly(404).Summary("Change some of a task")
      .Tool("change_task", "Changes a task, for example whether it is done. What is left out stays as it is."),
    Delete("/tasks/{id}", Account.And(Id).To(Store.RemoveTask))
      .ReturnsNothing().AnswersOnly(404).Summary("Remove a task")
      .Tool("remove_task", "Removes a task for good. To say that it is done, use change_task."),
    Post("/import", Account.And(Body(Schemas.ManyNewTasks())).To(Store.ImportTasks))
      .Returns(Schemas.Counts(), 201).Summary("Add many tasks, all or none"),
    Get("/projects", Account.To(Store.ListProjects))
      .Returns(ListOf(Json.ProjectSchema())).Summary("Your projects").Tool("list_projects"),
    Get("/statistics", Account.To(Store.ReadStatistics))
      .Returns(Json.StatisticsSchema()).Summary("Your tasks and files in numbers").Tool("read_statistics")]

  const ForFiles: Endpoints := [
    Post("/tasks/{id}/files", Account.And(Id).And(FormFile("file")).To(Store.AttachFile))
      .Creates(Json.AttachmentSchema(), PlaceOfFile).AnswersOnly(404).Summary("Add a file to a task"),
    Get("/tasks/{id}/files", Account.And(Id).To(Store.ListFiles))
      .Returns(ListOf(Json.AttachmentSchema())).Summary("The files of a task").Tool("list_files"),
    Get("/tasks/{id}/files/{file}", Account.And(Id).And(Path("file", Ids())).To(Store.ReadFile))
      .Responds(200, "application/octet-stream", FileResponse).AnswersOnly(404).Summary("What is in a file")]

  const ForAnybody: Endpoints := [
    Get("/", Pure(NoInput(Page.Html))).Responds(200, "text/html; charset=utf-8", PageResponse).Summary("The page for browsers"),
    Get("/health", NoInput(Store.Health)).ReturnsNothing().AnswersOnly(503).Summary("Is the database there?"),
    Post("/accounts", Body(Schemas.NewAccounts()).To(Store.Register))
      .Returns(Json.AccountSchema(), 201).AnswersOnly(409)
      // One address can make a hundred at once, and then one more every six seconds.
      .Limited(RateLimit.Limit(100, 600_000)).Summary("Make an account, and get its token"),
    Post("/session", Body(Schemas.Tokens()).And(Logins.TokenInput(Store.Policy)).To(Store.LogIn))
      .Responds(204, "", Logins.WithCookie(Store.Policy)).AnswersOnly(401).Summary("Log a browser in: gives it a cookie"),
    Delete("/session", Account.And(Logins.TokenInput(Store.Policy)).To(Store.LogOut))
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
    feed := Some(Feed("/live", ToText(Json.HappeningSchema(), Model.Ready))))
}
