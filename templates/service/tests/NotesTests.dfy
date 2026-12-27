module NotesTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.RestServer
  import Plus.Sqlite
  import Plus.Utf8
  import Notes

  // Asks the service without a network.
  method Ask(app: RestServer.App<Notes.Action, ()>, verb: Method, path: string, query: string := "", body: string := "")
    returns (status: nat, text: string)
    decreases *
  {
    var response := app.Handle(Request(verb, path, query, [("Content-Type", "application/json")], Utf8.Encode(body)));
    var decoded := response.BodyText();
    expect decoded.Success?;
    return response.status, decoded.value;
  }

  method {:test} AddAndRemove()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?;
    var app := Notes.NewApp(db.value);
    expect app.Success?, app.error;
    var status, text := Ask(app.value, POST, "/notes", "", "{\"text\":\"Buy milk\"}");
    expect status == 201, text;
    status, text := Ask(app.value, GET, "/notes/1");
    expect status == 200 && "{\"id\":1,\"text\":\"Buy milk\"," <= text, text;
    status, text := Ask(app.value, GET, "/notes", "search=tea");
    expect status == 200 && text == "[]\n", text;
    status, text := Ask(app.value, GET, "/notes", "limit=1000");
    expect status == 422, text;
    status, text := Ask(app.value, POST, "/notes", "", "{\"text\":\"\"}");
    expect status == 422, text;
    status, text := Ask(app.value, DELETE, "/notes/1");
    expect status == 204;
    status, text := Ask(app.value, GET, "/notes/1");
    expect status == 404;
    db.value.Close();
  }
}
