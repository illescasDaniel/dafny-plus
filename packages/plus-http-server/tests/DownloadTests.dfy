// Downloads with parts and conditions (Transfer.ServeFile).
module PlusDownloadTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Plus.Http.Message
  import Plus.Http.Client
  import Plus.Http.Router
  import Plus.Http.Server
  import Plus.Http.Transfer
  import Plus.Clock
  import Plus.Env
  import Plus.Files
  import Plus.Format
  import Plus.Path

  const Port := 18478
  const Base := "http://127.0.0.1:18478"
  const Patient := Client.Options(20_000, true)

  class Nothing extends Server.Handler {
    constructor () {}
    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      return NotFoundResponse();
    }
  }

  class Give extends Server.StreamHandler {
    const folder: string
    constructor (folder: string) { this.folder := folder; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var path := Path.Join(folder, if "name" in parameters then parameters["name"] else "");
      var head := EmptyResponse(200).WithHeader("Content-Type", "application/x-test");
      var r := Transfer.ServeFile(stream, request, path, head);
      return match r
        case Success(_) => None
        case Failure(NotSaved(_)) => Some(NotFoundResponse())
        case Failure(_) => Some(EmptyResponse(500));
    }
  }

  // Promises more than the file has, as when a file becomes shorter while it is sent.
  class Short extends Server.StreamHandler {
    const path: string
    constructor (path: string) { this.path := path; }

    method Handle(request: Request, parameters: Router.Parameters, stream: Server.Stream) returns (response: Option<Response>)
      decreases *
    {
      var file := Files.OpenBytes(path);
      expect file.Success?;
      var known, changed := Server.ModifiedOf(file.value);
      expect known && changed > 0;
      var started := stream.Start(EmptyResponse(200).WithHeader("Content-Length", "700001"));
      expect started.Success?;
      var unread, sent := stream.SendFrom(file.value, 0, 700_001);
      expect unread == "" && sent == Failure(Server.ConnectionLost);
      var _ := file.value.Close();
      return Some(EmptyResponse(500));
    }
  }

  method Ask(name: string, headers: Headers, verb: Method := GET) returns (response: Response)
    decreases *
  {
    var answer := Client.Send(verb, Base + "/" + name, headers, [], Patient);
    expect answer.Success?, name;
    return answer.value;
  }

  class Downloads extends Server.Program<bool> {
    const content: seq<uint8>
    constructor (content: seq<uint8>) { this.content := content; }

    method Run() returns (result: bool)
      decreases *
    {
      expect |content| == 700_000;
      var all := Ask("file", []);
      expect all.status == 200 && all.body == content && all.Header("Content-Length") == Some("700000");
      expect all.Header("Accept-Ranges") == Some("bytes") && all.Header("Content-Type") == Some("application/x-test");
      expect all.Header("ETag").Some? && all.Header("Last-Modified").Some?;
      var tag := all.Header("ETag").value;

      // A part that is longer than the server reads at once.
      var part := Ask("file", [("Range", "bytes=1000-600999")]);
      expect part.status == 206 && part.body == content[1000..601000], "part";
      expect part.Header("Content-Range") == Some("bytes 1000-600999/700000") && part.Header("Content-Length") == Some("600000");
      var tail := Ask("file", [("Range", "bytes=-10"), ("If-Range", tag)]);
      expect tail.status == 206 && tail.body == content[699990..];
      var changed := Ask("file", [("Range", "bytes=-10"), ("If-Range", "\"old\"")]);
      expect changed.status == 200 && changed.body == content;
      var beyond := Ask("file", [("Range", "bytes=700000-")]);
      expect beyond.status == 416 && beyond.body == [] && beyond.Header("Content-Range") == Some("bytes */700000");
      var known := Ask("file", [("If-None-Match", tag)]);
      expect known.status == 304 && known.body == [] && known.Header("ETag") == Some(tag);
      var head := Ask("file", [("Range", "bytes=0-1")], HEAD);
      expect head.status == 200 && head.body == [] && head.Header("Content-Length") == Some("700000");
      var empty := Ask("empty", []);
      expect empty.status == 200 && empty.body == [] && empty.Header("Content-Length") == Some("0");
      var missing := Ask("none", [("Range", "bytes=0-1")]);
      expect missing.status == 404;
      // The client does not take what came for the whole.
      var cut := Client.Send(GET, Base + "/cut/short", [], [], Patient);
      expect cut.Failure?;
      return true;
    }
  }

  method {:test} PartsOfFiles()
    decreases *
  {
    var tmp := Env.Get("TMPDIR");
    var ticks := Clock.Monotonic();
    var folder := Path.Join(tmp.GetOr("/tmp"), "plus-download-" + Format.Nat(ticks.nanoseconds));
    var made := Files.CreateDirectory(folder);
    expect made.Success?;
    var content := seq(700_000, i => ((i + i / 251) % 256) as uint8);
    var wrote := Files.WriteBytes(Path.Join(folder, "file"), content);
    expect wrote.Success?;
    wrote := Files.WriteBytes(Path.Join(folder, "empty"), []);
    expect wrote.Success?;
    var nothing := new Nothing();
    var give := new Give(folder);
    var ask := new Downloads(content);
    var short := new Short(Path.Join(folder, "file"));
    var live := [Server.Streaming(GET, "/{name}", give), Server.Streaming(GET, "/cut/short", short)];
    var r := Server.ServeWhile(Server.Local(Port), nothing, ask, live);
    expect r == Success(true);
    var deleted := Files.Delete(Path.Join(folder, "file"));
    deleted := Files.Delete(Path.Join(folder, "empty"));
    deleted := Files.Delete(folder);
    expect deleted.Success?;
  }
}
