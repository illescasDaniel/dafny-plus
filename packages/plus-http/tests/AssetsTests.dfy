module AssetsTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Http.Assets
  import Plus.Http.Handling
  import Plus.Text

  function Get(path: string): Request { Request(GET, path, "", [], []) }

  const Page: Assets.Files := map["index.html" := [1], "css/app.css" := [2], "help/index.html" := [3], "a b.PNG" := [4], "none" := [5]]

  method {:test} FindsFiles() {
    var found := [("/", 1, "text/html; charset=utf-8"), ("/index.html", 1, "text/html; charset=utf-8"), ("/css/app.css", 2, "text/css; charset=utf-8"),
                  ("/help/", 3, "text/html; charset=utf-8"), ("/a%20b.PNG", 4, "image/png"), ("/none", 5, "application/octet-stream")];
    for i := 0 to |found| {
      var answer := Assets.Answer(Page, Get(found[i].0));
      expect answer.Some? && answer.value.status == 200 && |answer.value.body| == 1 && answer.value.body[0] as int == found[i].1, found[i].0;
      expect answer.value.Header("Content-Type") == Some(found[i].2), found[i].0;
    }
    var missing := ["/help", "/css", "/css/", "/../index.html", "/%2e%2e/index.html", "/INDEX.html", "/%zz", "/%2fetc/passwd"];
    for i := 0 to |missing| { expect Assets.Answer(Page, Get(missing[i])).None?, missing[i]; }
    expect Assets.Answer(Page, Get("/").(verb := HEAD)).Some? && Assets.Answer(Page, Get("/").(verb := POST)).None?;
  }

  class Teapot extends Handling.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response) decreases * { return EmptyResponse(418); }
  }

  method {:test} AsksTheNextHandler()
    decreases *
  {
    var next := new Teapot();
    var folder := new Assets.Folder(Page, Some(next));
    var response := folder.Handle(Get("/"));
    expect response.status == 200;
    response := folder.Handle(Get("/api"));
    expect response.status == 418;
    var alone := new Assets.Folder(Page);
    response := alone.Handle(Get("/api"));
    expect response.status == 404;
  }

  method {:test} LoadsNothingFromNowhere() {
    var files := Assets.Load("no-such-folder");
    expect files.Failure? && Text.Contains(files.error, "no-such-folder");
  }
}
