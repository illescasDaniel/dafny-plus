// The service without a network, on a database in memory.
module NotesTests {
  import opened Std.Wrappers
  import opened Plus.Http.Message
  import Plus.Schema
  import Plus.Sqlite
  import Plus.Text
  import Plus.Web
  import NotesApi
  import opened NotesModelDerived

  method {:test} AddAndRemove()
    decreases *
  {
    var db := Sqlite.OpenMemory();
    expect db.Success?;
    var made := Web.NewSite(NotesApi.NotesApp, Some(db.value));
    expect made.Success?, made.error;
    var site := made.value;

    var added := site.Ask(POST, "/notes", "{\"text\":\"Buy milk\"}");
    expect added.status == 201 && added.Header("Location") == Some("/notes/1"), added.text;
    var read := site.Ask(GET, "/notes/1");
    expect read.status == 200 && "{\"id\":1,\"text\":\"Buy milk\"," <= read.text, read.text;
    var found := site.Ask(GET, "/notes?search=tea");
    expect found.status == 200 && found.text == "{\"items\":[],\"next\":null}\n", found.text;

    // Page by page: each answer says where the next one begins.
    var second := site.Ask(POST, "/notes", "{\"text\":\"Drink milk\"}");
    expect second.status == 201, second.text;
    var first := site.Ask(GET, "/notes?limit=1");
    expect Text.Contains(first.text, "Drink milk"), first.text;
    var part := Schema.OfText(Schema.Parts("NotePart", NoteSchema()), first.text);
    expect part.Success? && part.value.next.Some?, first.text;
    var rest := site.Ask(GET, "/notes?limit=1&after=" + part.value.next.value);
    expect Text.Contains(rest.text, "Buy milk") && Text.Contains(rest.text, "\"next\":null"), rest.text;

    var wrong := [(GET, "/notes?limit=1000", ""), (GET, "/notes?after=x", ""), (POST, "/notes", "{\"text\":\"\"}"),
                  (GET, "/notes/99999999999999999999", "")];      // more than a database can count
    for i := 0 to |wrong| {
      var (verb, path, body) := wrong[i];
      var refused := site.Ask(verb, path, body);
      expect refused.status == 422, (path, refused.text);
    }

    var removed := site.Ask(DELETE, "/notes/1");
    expect removed.status == 204, removed.text;
    var gone := site.Ask(GET, "/notes/1");
    expect gone.status == 404, gone.text;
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
      var (tool, arguments, part) := calls[i];
      var answer := site.value.Ask(POST, "/mcp",
        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" + tool + "\",\"arguments\":" + arguments + "}}",
        headers := [("Accept", "application/json, text/event-stream")]);
      expect answer.status == 200 && Text.Contains(answer.text, part), answer.text;
    }
    db.value.Close();
  }
}
