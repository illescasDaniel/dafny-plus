// The four jobs of ../README.md, in C# as one writes it by hand: minimal API, System.Text.Json with generated code, Native AOT. It has
// the same .NET, the same Kestrel and the same settings as the Dafny programs.
using System.Collections.Concurrent;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Data.Sqlite;

switch (args[0]) {
  case "words": Words(args[1]); break;
  case "filter": Filter(args[1], args[2]); break;
  case "csv2json": CsvToJson(); break;
  case "serve": Serve(args[1], args[2]); break;
}

static void Words(string path) {
  var bytes = File.ReadAllBytes(path);
  var text = new UTF8Encoding(false, true).GetString(bytes);
  int lines = 0, words = 0;
  var inside = false;
  foreach (var c in text) {
    if (c == '\n') { lines++; }
    var space = char.IsWhiteSpace(c);
    if (!space && !inside) { words++; }
    inside = !space;
  }
  Console.WriteLine($"{lines} {words} {bytes.Length} {path}");
}

static void Filter(string key, string argument) {
  JsonElement? expected = null;
  try { expected = JsonDocument.Parse(argument).RootElement; } catch (JsonException) { }
  using var input = new StreamReader(Console.OpenStandardInput());
  using var output = new StreamWriter(Console.OpenStandardOutput());
  while (input.ReadLine() is { } line) {
    try {
      using var document = JsonDocument.Parse(line);
      if (document.RootElement.ValueKind == JsonValueKind.Object && document.RootElement.TryGetProperty(key, out var found)
          && (expected is { } e ? found.ToString() == e.ToString() && found.ValueKind == e.ValueKind
                                : found.ValueKind == JsonValueKind.String && found.ValueEquals(argument))) {
        output.WriteLine(line);
      }
    } catch (JsonException) { }
  }
}

static void CsvToJson() {
  var text = new StreamReader(Console.OpenStandardInput()).ReadToEnd();
  using var output = new StreamWriter(Console.OpenStandardOutput());
  var at = 0;
  List<string>? Row() {
    if (at >= text.Length) { return null; }
    var row = new List<string>();
    while (true) {
      if (at < text.Length && text[at] == '"') {
        var field = new StringBuilder();
        at++;
        while (true) {
          var quote = text.IndexOf('"', at);
          field.Append(text, at, quote - at);
          at = quote + 1;
          if (at < text.Length && text[at] == '"') { field.Append('"'); at++; } else { break; }
        }
        row.Add(field.ToString());
      } else {
        var end = text.AsSpan(at).IndexOfAny(',', '\n');
        end = end < 0 ? text.Length : at + end;
        row.Add(text[at..end].TrimEnd('\r'));
        at = end;
      }
      if (at < text.Length && text[at] == ',') { at++; } else { at++; return row; }
    }
  }
  var header = Row();
  if (header == null) { return; }
  while (Row() is { } row) {
    var item = new Dictionary<string, string>();
    for (var i = 0; i < header.Count; i++) { item[header[i]] = row[i]; }
    output.WriteLine(JsonSerializer.Serialize(item, Texts.Default.DictionaryStringString));
  }
}

static void Serve(string port, string file) {
  var builder = WebApplication.CreateSlimBuilder();
  builder.Logging.ClearProviders();
  builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.TypeInfoResolverChain.Insert(0, Texts.Default));
  var app = builder.Build();
  // Connections are kept, with their settings. SQLite lets one write at a time: with a lock, the others do not have to ask again and again.
  var idle = new ConcurrentBag<SqliteConnection>();
  var writing = new object();
  T With<T>(Func<SqliteConnection, T> work) {
    if (!idle.TryTake(out var connection)) {
      connection = new SqliteConnection($"Data Source={file};Default Timeout=5;Pooling=False");
      connection.Open();
      using var command = connection.CreateCommand();
      command.CommandText = "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL";
      command.ExecuteNonQuery();
    }
    var result = work(connection);
    idle.Add(connection);
    return result;
  }
  With(connection => {
    using var make = connection.CreateCommand();
    make.CommandText = "CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, text TEXT NOT NULL, created INTEGER NOT NULL)";
    return make.ExecuteNonQuery();
  });
  static Note NoteOf(SqliteDataReader r) => new(r.GetInt64(0), r.GetString(1), DateTimeOffset.FromUnixTimeMilliseconds(r.GetInt64(2)).UtcDateTime);
  app.MapGet("/notes/{id:long}", (long id) => With(connection => {
    using var command = connection.CreateCommand();
    command.CommandText = "SELECT id, text, created FROM notes WHERE id = $id";
    command.Parameters.AddWithValue("$id", id);
    using var reader = command.ExecuteReader();
    return reader.Read() ? Results.Ok(NoteOf(reader)) : Results.Problem("There is no such note.", statusCode: 404);
  }));
  app.MapGet("/notes", (int limit = 20) => {
    if (limit is < 1 or > 100) { return Results.Problem("limit is not between 1 and 100", statusCode: 422); }
    return With(connection => {
      using var command = connection.CreateCommand();
      command.CommandText = "SELECT id, text, created FROM notes ORDER BY id DESC LIMIT $limit";
      command.Parameters.AddWithValue("$limit", limit);
      using var reader = command.ExecuteReader();
      var notes = new List<Note>();
      while (reader.Read()) { notes.Add(NoteOf(reader)); }
      return Results.Ok(notes);
    });
  });
  app.MapPost("/notes", (NewNote note) => {
    if (note.Text is null || note.Text.Length is 0 or > 1000) { return Results.Problem("text has to have 1 to 1000 characters", statusCode: 422); }
    var now = DateTimeOffset.UtcNow;
    var id = With(connection => {
      using var command = connection.CreateCommand();
      command.CommandText = "INSERT INTO notes (text, created) VALUES ($text, $created) RETURNING id";
      command.Parameters.AddWithValue("$text", note.Text);
      command.Parameters.AddWithValue("$created", now.ToUnixTimeMilliseconds());
      lock (writing) { return (long)command.ExecuteScalar()!; }
    });
    return Results.Created($"/notes/{id}", new Note(id, note.Text, now.UtcDateTime));
  });
  app.Run($"http://127.0.0.1:{port}");
}

record Note(long Id, string Text, DateTime Created);
record NewNote(string? Text);

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web)]
[JsonSerializable(typeof(Note)), JsonSerializable(typeof(List<Note>)), JsonSerializable(typeof(NewNote)), JsonSerializable(typeof(Dictionary<string, string>))]
[JsonSerializable(typeof(Microsoft.AspNetCore.Mvc.ProblemDetails))]
partial class Texts : JsonSerializerContext { }
