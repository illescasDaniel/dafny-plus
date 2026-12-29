// How answers are read. JsonClient against a real server: examples/tasks-client in scripts/sessions.sh.
module Plus.JsonClientTests {
  import opened Std.Wrappers
  import opened Http.Message
  import opened Http.JsonClient
  import Http.Client
  import S = Schema

  method {:test} Answers() {
    expect ReadAnswer(TextResponse(200, "[1, 2]"), S.ListOf(S.Ints())) == Success([1, 2]);
    var wrong := ReadAnswer(TextResponse(200, "[1, true]"), S.ListOf(S.Ints()));
    expect wrong.Failure? && wrong.error.WrongAnswer? && wrong.error.status == 200, wrong;
    wrong := ReadAnswer(TextResponse(200, "<html>"), S.ListOf(S.Ints()));
    expect wrong.Failure? && wrong.error.WrongAnswer?, wrong;
  }

  method {:test} Refusals() {
    var cases := [
      ("{\"detail\":\"No.\",\"errors\":[{\"name\":\"limit\",\"message\":\"is missing\"},{\"pointer\":\"/a\",\"message\":\"must be 1\"}]}",
        "No.", ["limit is missing", "/a must be 1"], "No. limit is missing; /a must be 1"),
      ("{\"detail\":\"No.\"}", "No.", [], "No."),
      ("Not found", "", [], "the server answered with status 404"),
      ("{\"detail\":5,\"errors\":7}", "", [], "the server answered with status 404"),
      ("[]", "", [], "the server answered with status 404")];
    for i := 0 to |cases| {
      var refusal := RefusalOf(TextResponse(404, cases[i].0));
      expect refusal == Refused(404, cases[i].1, cases[i].2), refusal;
      expect Describe(refusal) == cases[i].3, Describe(refusal);
    }
  }

  method {:test} NoServer() {
    var r := Ask(Service("http://127.0.0.1:1"), GET, "/", S.Ints());
    expect r.Failure? && r.error.NoAnswer? && r.error.error.ConnectionFailed?, r;
    r := Ask(Service("nonsense"), GET, "/", S.Ints());
    expect r == Failure(NoAnswer(Client.InvalidUrl("nonsense/"))), r;
  }

  method {:test} Addresses() {
    var paths := ["/n", "n"];
    for i := 0 to |paths| {
      expect Service("http://h/api").Url(paths[i]) == Service("http://h/api/").Url(paths[i]) == "http://h/api/n";
      expect Service("http://localhost").Url(paths[i]) == "http://localhost/n";
    }
    expect Service("http://h/api").Url("?q=1") == "http://h/api?q=1" && Service("http://h/api").Url("") == "http://h/api";
  }
}
