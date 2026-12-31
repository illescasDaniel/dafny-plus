// What README.md shows.
module PlusRedisReadme {
  import opened Std.Wrappers
  import opened Plus.Schema
  import Plus.Env
  import Plus.Redis

  datatype Note = Note(id: nat, text: string)
  function NoteSchema(): Schema<Note> {
    Object2("Note", Required("id", Nats(), from := (n: Note) => n.id), Required("text", Strings(), from := (n: Note) => n.text), make := (id, text) => Note(id, text))
  }

  method Notes(cache: Redis.Database, note: Note, address: string, name: string) returns (r: Result<Option<Note>, Redis.Error>) {
    var _ :- Redis.Store(cache, "note:7", NoteSchema(), note, seconds := Some(60));   // any type with a schema
    var there :- Redis.Load(cache, "note:7", NoteSchema());                           // None when it is not there any more

    var allowed :- Redis.Allow(cache, "login:" + address, 10, 60);                    // 10 times in a minute, for all programs together
    var reply :- cache.Do(["ZADD", "scores", "5", name]);                             // every other command
    return Success(if allowed && reply.Number? then there else None);
  }

  method {:test} IsAsShown() {
    var server := Env.Get("PLUS_TEST_REDIS");
    if server.None? { print "SKIPPED: PLUS_TEST_REDIS is not set\n"; return; }
    var cache :- expect Redis.Open(server.value);
    var r := Notes(cache, Note(7, "a \"b\"\r\nFLUSHALL"), "127.0.0.1", "Ana\r\n$3");
    expect r == Success(Some(Note(7, "a \"b\"\r\nFLUSHALL"))), r;
    var _ := cache.Delete(["note:7", "login:127.0.0.1", "scores"]);
    cache.Close();
  }
}
