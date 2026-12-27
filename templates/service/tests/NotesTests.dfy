module NotesTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Sqlite
  import Plus.Text
  import Plus.Utf8
  import Plus.Web
  import NotesApi

  // Asks the service without a network.
  method Ask(site: Web.Site, verb: Method, path: string, query: string := "", body: string := "")
    returns (status: nat, text: string)
    decreases *
  {
    var response := site.Handle(Request(verb, path, query, [("Content-Type", "application/json")], Utf8.Encode(body)));
    var decoded := response.BodyText();
    expect decoded.Success?;
    return response.status, decoded.value;
  }

  method {:test} AddAndRemove()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?;
    var site := Web.NewSite(NotesApi.NotesApp, Some(db.value));
    expect site.Success?, site.error;
    var status, text := Ask(site.value, POST, "/notes", "", "{\"text\":\"Buy milk\"}");
    expect status == 201, text;
    status, text := Ask(site.value, GET, "/notes/1");
    expect status == 200 && "{\"id\":1,\"text\":\"Buy milk\"," <= text, text;
    status, text := Ask(site.value, GET, "/notes", "search=tea");
    expect status == 200 && text == "[]\n", text;
    status, text := Ask(site.value, GET, "/notes", "limit=1000");
    expect status == 422, text;
    status, text := Ask(site.value, POST, "/notes", "", "{\"text\":\"\"}");
    expect status == 422, text;
    status, text := Ask(site.value, GET, "/notes/99999999999999999999");      // more than a database can count
    expect status == 422, text;
    status, text := Ask(site.value, DELETE, "/notes/1");
    expect status == 204;
    status, text := Ask(site.value, GET, "/notes/1");
    expect status == 404;
    db.value.Close();
  }

  // What a language model gets when it calls a tool.
  method {:test} ToolsForModels()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?;
    var site := Web.NewSite(NotesApi.NotesApp, Some(db.value));
    expect site.Success?, site.error;
    var calls := [("add_note", "{\"text\":\"Buy milk\"}", "Buy milk"), ("list_notes", "{\"limit\":0}", "\"isError\":true")];
    for i := 0 to |calls| {
      var body := "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" + calls[i].0 + "\",\"arguments\":" + calls[i].1 + "}}";
      var headers := [("Content-Type", "application/json"), ("Accept", "application/json, text/event-stream")];
      var response := site.value.Handle(Request(POST, "/mcp", "", headers, Utf8.Encode(body)));
      var text := response.BodyText();
      expect response.status == 200 && text.Success? && Text.Contains(text.value, calls[i].2), text;
    }
    db.value.Close();
  }
}
