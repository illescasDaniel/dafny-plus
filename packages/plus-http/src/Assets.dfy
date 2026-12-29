// Plus.Http.Assets: the files of a page (HTML, scripts, styles, pictures) as part of the program. Externs in AssetsExterns.cs.
//
//   var files :- Assets.Load("web");              // from the executable, or from the folder while you work on it
//   var site := new Assets.Folder(files, api);    // "/" is web/index.html; what is no file goes to `api`
module Plus.Http.Assets {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Message
  import Handling
  import Text

  // The bytes of each file by its name, such as "css/app.css". Names have no '/' in front.
  type Files = map<string, seq<uint8>>

  // ---------------------------------------------------------------- answers

  // The name of the file that a path is for: "/" and "/help/" are for the index.html there. None: not a path.
  function NameOf(request: Request): Option<string> {
    match request.Segments()
    case Failure(_) => None
    case Success(segments) =>
      var name := Text.Join(segments, "/");
      if name == "" then Some("index.html")
      else if request.path != "" && request.path[|request.path| - 1] == '/' then Some(name + "/index.html")
      else Some(name)
  }

  // By the end of the name; in lower case, as browsers write them.
  const Types: map<string, string> := map[
    "html" := "text/html; charset=utf-8", "htm" := "text/html; charset=utf-8", "css" := "text/css; charset=utf-8",
    "js" := "text/javascript; charset=utf-8", "mjs" := "text/javascript; charset=utf-8", "json" := "application/json",
    "map" := "application/json", "txt" := "text/plain; charset=utf-8", "md" := "text/plain; charset=utf-8", "xml" := "application/xml",
    "webmanifest" := "application/manifest+json", "wasm" := "application/wasm", "wgsl" := "text/wgsl; charset=utf-8", "pdf" := "application/pdf",
    "svg" := "image/svg+xml", "png" := "image/png", "jpg" := "image/jpeg", "jpeg" := "image/jpeg", "gif" := "image/gif",
    "webp" := "image/webp", "avif" := "image/avif", "ico" := "image/x-icon", "woff" := "font/woff", "woff2" := "font/woff2",
    "ttf" := "font/ttf", "otf" := "font/otf", "mp3" := "audio/mpeg", "ogg" := "audio/ogg", "wav" := "audio/wav",
    "mp4" := "video/mp4", "webm" := "video/webm"]

  function TypeOf(name: string): string {
    var parts := Text.Split(name, '.');
    var ending := if |parts| == 0 then "" else Text.ToLowerAscii(parts[|parts| - 1]);
    if ending in Types then Types[ending] else "application/octet-stream"
  }

  // The file that a GET or HEAD asks for. None: there is no such file, or it is another method.
  // Only what is in `files` can come out, whatever the path looks like: there is no way to other files of the machine.
  function Answer(files: Files, request: Request): (r: Option<Response>)
    ensures r.Some? ==> r.value.status == 200 && r.value.body in files.Values
    ensures r.Some? ==> request.verb in [GET, HEAD]
  {
    if request.verb !in [GET, HEAD] then None
    else
      var name :- NameOf(request);
      if name !in files then None
      else Some(Response(200, [("Content-Type", TypeOf(name)), ("X-Content-Type-Options", "nosniff"), ("Cache-Control", "no-cache")],
                         files[name]))
  }

  // The files, and `next` for everything else: 404 without one.
  class Folder extends Handling.Handler {
    const files: Files
    const next: Option<Handling.Handler>

    constructor (files: Files, next: Option<Handling.Handler> := None) { this.files, this.next := files, next; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      var file := Answer(files, request);
      if file.Some? { return file.value; }
      if next.None? { return NotFoundResponse(); }
      response := next.value.Handle(request);
    }
  }

  // ---------------------------------------------------------------- loading

  // Every file of a folder and of those in it. When `[embed] folders = ["web"]` is in lemmata.toml, `dafny-plus build` puts them into the
  // executable, and they come from there; otherwise from the folder of this name, beginning at the current one.
  method Load(folder: string) returns (r: Result<Files, string>)
  {
    var problem, all := LoadRaw(folder);
    if problem != "" { return Failure(problem); }
    var files: Files := map[];
    for i := 0 to |all| {
      files := files[all[i].0 := all[i].1];
    }
    return Success(files);
  }

  method {:extern "Plus.Http.AssetsExterns", "Load"} LoadRaw(folder: string) returns (problem: string, files: seq<(string, seq<uint8>)>)
}
