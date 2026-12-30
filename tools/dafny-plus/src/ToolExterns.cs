// What the commands of dafny-plus need from .NET beyond the packages. Contracts are in Machine.dfy.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;

  public static class ToolExterns {
    static string Text(DString s) { return Interop.ToNet(s); }

    public static Std.Wrappers._IOption<DString> Entry(DString archive, DString name) {
      try {
        using var zip = System.IO.Compression.ZipFile.OpenRead(Text(archive));
        using var reader = new System.IO.StreamReader(zip.GetEntry(Text(name)).Open());
        return Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(reader.ReadToEnd()));
      } catch (System.Exception) { return Std.Wrappers.Option<DString>.create_None(); }
    }

    public static DString Resolved(DString path) {
      try {
        var file = new System.IO.FileInfo(Text(path));
        return Interop.ToDafny((file.ResolveLinkTarget(true) ?? file).FullName);
      } catch (System.Exception) { return path; }
    }

    // A file that is not there, or not any more, has a stamp as well.
    public static DString Stamp(Dafny.ISequence<DString> files) {
      var all = new System.Text.StringBuilder();
      foreach (var name in files.Elements) {
        try {
          var file = new System.IO.FileInfo(Text(name));
          all.Append(file.Exists ? file.LastWriteTimeUtc.Ticks : 0).Append(' ').Append(file.Exists ? file.Length : 0).Append(' ');
        } catch (System.Exception) { all.Append("- "); }
      }
      return Interop.ToDafny(all.ToString());
    }

    public static Std.Wrappers._IOption<ToolMachine.Site> Serve(DString folder, System.Numerics.BigInteger port) {
      for (int i = 0; i < 20; i++) {
        var listener = new System.Net.HttpListener();
        try {
          listener.Prefixes.Add("http://localhost:" + (int)(port + i) + "/");
          listener.Start();
          return Std.Wrappers.Option<ToolMachine.Site>.create_Some(new ToolMachine.Site(listener, Text(folder), (int)(port + i)));
        } catch (System.Exception) { listener.Close(); }
      }
      return Std.Wrappers.Option<ToolMachine.Site>.create_None();
    }
  }
}

namespace ToolMachine {
  using Plus;
  using DString = Dafny.ISequence<Dafny.Rune>;

  // Shows a folder to the browsers of this machine while a page is written, and tells them when it is new. The address that is only for them
  // answers when there is something to say, or after a while.
  public sealed class Site {
    const string News = "/~dafny-plus";
    const string Script = "<script>(async () => { for (let last = ''; ;) try {"
      + " const news = await (await fetch('" + News + "?' + last)).json();"
      + " if (last !== '' && news.version !== last && news.problem === '') location.reload();"
      + " last = news.version; let box = document.getElementById('~problem');"
      + " if (news.problem === '') box?.remove(); else { if (!box) { box = document.createElement('pre'); box.id = '~problem';"
      + " box.style = 'position:fixed;inset:auto 0 0 0;max-height:60vh;overflow:auto;margin:0;padding:16px;background:#300;color:#fdd;font:13px/1.5 monospace;white-space:pre-wrap;z-index:2147483647';"
      + " document.body.append(box); } box.textContent = news.problem; } } catch { await new Promise(done => setTimeout(done, 1000)); } })()</script>";

    readonly System.Net.HttpListener listener;
    readonly string folder;
    readonly int port;
    readonly object turn = new();
    int version = 1;
    string problem = "";

    internal Site(System.Net.HttpListener listener, string folder, int port) {
      this.listener = listener; this.folder = System.IO.Path.GetFullPath(folder); this.port = port;
      new System.Threading.Thread(Listen) { IsBackground = true }.Start();
    }

    public DString Address() { return Interop.ToDafny("http://localhost:" + port + "/"); }

    public void Tell(DString problem) { lock (turn) { version++; this.problem = Interop.ToNet(problem); System.Threading.Monitor.PulseAll(turn); } }

    public void Close() { try { listener.Close(); } catch (System.Exception) { } }

    void Listen() {
      while (true) {
        System.Net.HttpListenerContext one;
        try { one = listener.GetContext(); } catch (System.Exception) { return; }
        new System.Threading.Thread(() => { try { Answer(one); } catch (System.Exception) { } finally { try { one.Response.Close(); } catch (System.Exception) { } } }) { IsBackground = true }.Start();
      }
    }

    void Answer(System.Net.HttpListenerContext one) {
      // A page of another site could ask for this address under a name of its own.
      if (!one.Request.IsLocal || one.Request.UserHostName != "localhost:" + port) { one.Response.StatusCode = 403; return; }
      one.Response.Headers["Cache-Control"] = "no-store";
      string path = System.Uri.UnescapeDataString(one.Request.Url.AbsolutePath);
      if (path == News) {
        string last = one.Request.Url.Query;
        string news;
        lock (turn) {
          if (last == "?" + version) { System.Threading.Monitor.Wait(turn, 20_000); }
          news = "{\"version\":" + version + ",\"problem\":\"" + System.Text.Encodings.Web.JavaScriptEncoder.Default.Encode(problem) + "\"}";
        }
        Send(one, "application/json", System.Text.Encoding.UTF8.GetBytes(news));
        return;
      }
      string file = System.IO.Path.GetFullPath(folder + "/" + path.TrimStart('/'));
      bool isInside = file == folder || file.StartsWith(folder + System.IO.Path.DirectorySeparatorChar);
      // An address of the page itself, such as /notes/3.
      if (!isInside || !System.IO.File.Exists(file)) {
        if (System.IO.Path.HasExtension(path)) { one.Response.StatusCode = 404; return; }
        file = folder + "/index.html";
        if (!System.IO.File.Exists(file)) {   // the first build has failed
          Send(one, "text/html; charset=utf-8", System.Text.Encoding.UTF8.GetBytes("<!doctype html><title>dafny-plus dev</title><body>" + Script));
          return;
        }
      }
      var bytes = System.IO.File.ReadAllBytes(file);
      string ending = System.IO.Path.GetExtension(file).ToLowerInvariant();
      if (ending == ".html") { bytes = System.Text.Encoding.UTF8.GetBytes(System.Text.Encoding.UTF8.GetString(bytes) + Script + "\n"); }
      Send(one, ending switch {
        ".html" => "text/html; charset=utf-8", ".js" or ".mjs" => "text/javascript; charset=utf-8", ".css" => "text/css; charset=utf-8", ".json" => "application/json",
        ".svg" => "image/svg+xml", ".png" => "image/png", ".jpg" or ".jpeg" => "image/jpeg", ".gif" => "image/gif", ".webp" => "image/webp", ".ico" => "image/x-icon",
        ".woff2" => "font/woff2", ".wasm" => "application/wasm", ".txt" => "text/plain; charset=utf-8", _ => "application/octet-stream" }, bytes);
    }

    static void Send(System.Net.HttpListenerContext one, string type, byte[] bytes) {
      one.Response.ContentType = type;
      one.Response.ContentLength64 = bytes.Length;
      if (one.Request.HttpMethod != "HEAD") { one.Response.OutputStream.Write(bytes); }
    }
  }
}
