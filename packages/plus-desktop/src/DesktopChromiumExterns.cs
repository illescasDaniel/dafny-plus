// Plus.Desktop on Linux for pages that need WebGPU: the Chrome, Chromium or Edge that the user has, in a window without tabs and address.
// https://chromedevtools.github.io/devtools-protocol/.
//
// The browser is a process of this program, with a folder of its own: nothing of what the user does in it elsewhere is there. It is driven
// over two pipes that only the two of them have; no port is open. The requests of a page for the program never leave the browser either: it
// asks here for the answers. Dialogs, icons and notifications are those of GTK.
namespace Plus.DesktopNative {
  using System.Collections.Generic;
  using System.Runtime.InteropServices;
  using System.Text.Json;
  using Ptr = System.IntPtr;

  internal sealed class ChromiumPlatform : GtkPlatform {
    private static readonly string[] names = {
      "google-chrome-stable", "google-chrome", "chromium", "chromium-browser", "microsoft-edge-stable", "microsoft-edge", "brave-browser" };
    private static readonly Dictionary<string, Chromium> running = new();   // by the name of the data

    public override string Origin => "https://app.localhost";   // the host is never looked up: see Chromium

    public static bool IsThere => Find() != null;

    // Where the browser is, or null.
    private static string Find() {
      var wanted = System.Environment.GetEnvironmentVariable("PLUS_DESKTOP_CHROMIUM");
      if (!string.IsNullOrEmpty(wanted)) { return wanted; }
      foreach (var name in names) {
        foreach (var folder in (System.Environment.GetEnvironmentVariable("PATH") ?? "").Split(':')) {
          var path = System.IO.Path.Combine(folder, name);
          if (folder != "" && System.IO.File.Exists(path)) { return path; }
        }
      }
      return null;
    }

    public override void Start(Settings first) {
      if (IsReady()) { return; }
      if (Find() == null) {
        throw new Trouble(true, "a page with WebGPU needs Chrome, Chromium or Edge on Linux, and none is installed. For example: https://www.google.com/chrome/");
      }
      try { Open(first); } catch (System.DllNotFoundException) { throw new Trouble(true, "GTK 3 is not installed. Debian and Ubuntu: apt install libgtk-3-0"); }
    }

    public override ISurface Open(Settings settings, IOwner owner) {
      if (!running.TryGetValue(settings.data, out var browser) || browser.IsGone) {
        running[settings.data] = browser = new Chromium(Find(), settings);
      }
      return new ChromiumSurface(browser, settings, owner);
    }

    public override void Loop(System.Action open) {
      try { base.Loop(open); } finally {
        foreach (var each in running.Values) { each.Stop(); }
        running.Clear();
      }
    }

    public override void FindRenderer(System.Action<string> done) { done(""); }   // the page is told that itself
  }

  // One browser, for all windows with the same data.
  internal sealed class Chromium {
    [DllImport("libc", SetLastError = true)] private static extern int pipe2(int[] ends, int flags);
    [DllImport("libc", SetLastError = true)] private static extern int fcntl(int file, int what, int value);
    [DllImport("libc")] private static extern int close(int file);
    [DllImport("libc")] private static extern int waitpid(int id, out int status, int options);
    [DllImport("libc")] private static extern int kill(int id, int signal);
    [DllImport("libc")] private static extern int posix_spawn_file_actions_init(Ptr actions);
    [DllImport("libc")] private static extern int posix_spawn_file_actions_destroy(Ptr actions);
    [DllImport("libc")] private static extern int posix_spawn_file_actions_adddup2(Ptr actions, int from, int to);
    [DllImport("libc")] private static extern int posix_spawn_file_actions_addopen(Ptr actions, int file, string path, int flags, uint mode);
    [DllImport("libc")] private static extern int posix_spawn(out int id, string path, Ptr actions, Ptr attributes, string[] arguments, string[] environment);
    private const int CloseOnExec = 0x80000, DuplicateFrom = 1030;   // O_CLOEXEC, F_DUPFD_CLOEXEC

    private readonly string path, folder;
    private readonly bool isTemporary;
    private readonly List<string> common;
    private readonly System.IO.FileStream toBrowser;
    private readonly int process;
    private readonly System.Threading.ManualResetEventSlim ended = new(false);
    private int last;                                                                          // the number of the newest question
    private readonly Dictionary<int, System.Action<JsonElement, string>> asked = new();        // an answer, or what went wrong
    private readonly Dictionary<string, ChromiumSurface> bySession = new();
    private readonly Queue<(ChromiumSurface surface, string url)> opening = new();             // one after the other: the first gets the next window
    public bool IsGone { get; private set; }                                                   // all of this on the UI thread

    public Chromium(string path, Settings settings) {
      this.path = path;
      isTemporary = settings.data == "";
      folder = isTemporary ? System.IO.Directory.CreateTempSubdirectory("plus-chromium-").FullName
                           : System.IO.Path.Combine(Platform.DataFolder(settings.data), "chromium");
      if (!System.OperatingSystem.IsWindows()) { System.IO.Directory.CreateDirectory(System.IO.Path.Combine(folder, "Default"), (System.IO.UnixFileMode)0b111_000_000); }
      var preferences = System.IO.Path.Combine(folder, "Default", "Preferences");
      if (!System.IO.File.Exists(preferences)) {   // the user is asked where a file goes, and nothing about passwords and languages
        System.IO.File.WriteAllText(preferences, "{\"download\":{\"prompt_for_download\":true},\"credentials_enable_service\":false,"
          + "\"profile\":{\"password_manager_enabled\":false},\"translate\":{\"enabled\":false}}");
      }
      common = new List<string> { path, "--user-data-dir=" + folder };
      common.AddRange((System.Environment.GetEnvironmentVariable("PLUS_DESKTOP_CHROMIUM_FLAGS") ?? "").Split(' ', System.StringSplitOptions.RemoveEmptyEntries));
      var all = new List<string>(common) {
        "--remote-debugging-pipe", "--no-startup-window", "--no-first-run", "--no-default-browser-check", "--disable-extensions", "--disable-sync",
        "--disable-background-networking", "--disable-component-update", "--password-store=basic", "--host-resolver-rules=MAP app.localhost ~NOTFOUND",
        "--class=" + (settings.data != "" ? settings.data : "window"),
        // The last one asks the user whether a page may reach this computer, for frames of a server on it. Here the program decides about frames.
        "--disable-domain-reliability", "--disable-features=OptimizationHints,OptimizationGuideModelDownloading,Translate,MediaRouter,LocalNetworkAccessChecks",
        "--enable-unsafe-webgpu",        // on Linux WebGPU is only on without it for the GPUs that Google has tried
        "--enable-unsafe-swiftshader",   // both also without a GPU
        "--test-type"                    // no bar in the window about these flags
      };
      if (settings.gpu == Gpu.Never) {
        all.Add("--use-angle=swiftshader");
        all.Add("--use-webgpu-adapter=swiftshader");
      } else {
        all.Add("--enable-features=Vulkan");
        all.Add("--ignore-gpu-blocklist");   // or there is no WebGL without a GPU
      }

      int[] there = new int[2], back = new int[2];
      if (pipe2(there, CloseOnExec) != 0 || pipe2(back, CloseOnExec) != 0) { throw new System.ComponentModel.Win32Exception(Marshal.GetLastPInvokeError()); }
      try {
        process = Spawn(all, there[0], back[1]);
      } catch (System.Exception) { close(there[0]); close(there[1]); close(back[0]); close(back[1]); throw; }
      close(there[0]);
      close(back[1]);
      toBrowser = new System.IO.FileStream(new Microsoft.Win32.SafeHandles.SafeFileHandle(there[1], true), System.IO.FileAccess.Write, 0);
      var fromBrowser = new System.IO.FileStream(new Microsoft.Win32.SafeHandles.SafeFileHandle(back[0], true), System.IO.FileAccess.Read, 0);
      new System.Threading.Thread(() => Listen(fromBrowser)) { IsBackground = true }.Start();
      new System.Threading.Thread(() => { waitpid(process, out _, 0); ended.Set(); }) { IsBackground = true }.Start();
      Ask("", "Target.setAutoAttach", w => { w.WriteBoolean("autoAttach", true); w.WriteBoolean("waitForDebuggerOnStart", true); w.WriteBoolean("flatten", true); });
    }

    // Starts the browser. With pipes they become its files 3 and 4, where it expects them; its own words go nowhere.
    private static int Spawn(List<string> arguments, int input = -1, int output = -1) {
      var actions = Marshal.AllocHGlobal(1024);   // more than any system needs
      int highIn = -1, highOut = -1;
      try {
        posix_spawn_file_actions_init(actions);
        for (int i = 0; i < 3; i++) { posix_spawn_file_actions_addopen(actions, i, "/dev/null", 2, 0); }
        if (input >= 0) {
          highIn = fcntl(input, DuplicateFrom, 10);    // not 3 or 4 themselves
          highOut = fcntl(output, DuplicateFrom, 10);
          posix_spawn_file_actions_adddup2(actions, highIn, 3);
          posix_spawn_file_actions_adddup2(actions, highOut, 4);
        }
        var variables = new List<string>();
        foreach (System.Collections.DictionaryEntry each in System.Environment.GetEnvironmentVariables()) { variables.Add(each.Key + "=" + each.Value); }
        variables.Add(null);
        int problem = posix_spawn(out int id, arguments[0], actions, Ptr.Zero, new List<string>(arguments) { null }.ToArray(), variables.ToArray());
        if (problem != 0) { throw new Trouble(true, arguments[0] + " does not start: " + new System.ComponentModel.Win32Exception(problem).Message); }
        return id;
      } finally {
        posix_spawn_file_actions_destroy(actions);
        Marshal.FreeHGlobal(actions);
        if (highIn >= 0) { close(highIn); }
        if (highOut >= 0) { close(highOut); }
      }
    }

    // ---- messages: JSON, with a zero after each

    private void Listen(System.IO.Stream from) {
      var message = new System.IO.MemoryStream();
      var buffer = new byte[1 << 16];
      try {
        while (true) {
          int count = from.Read(buffer, 0, buffer.Length);
          if (count <= 0) { break; }
          int start = 0;
          for (int end; (end = System.Array.IndexOf(buffer, (byte)0, start, count - start)) >= 0; start = end + 1) {
            message.Write(buffer, start, end - start);
            var whole = JsonDocument.Parse(message.ToArray());
            message.SetLength(0);
            Platform.Here.Post(() => { using (whole) { Hear(whole.RootElement); } });
          }
          message.Write(buffer, start, count - start);
        }
      } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e.Message); }
      Platform.Here.Post(Lost);
    }

    // The browser has ended.
    private void Lost() {
      if (IsGone) { return; }
      IsGone = true;
      foreach (var each in new List<ChromiumSurface>(bySession.Values)) { each.Gone("the browser ended unexpectedly"); }
      while (opening.Count > 0) { opening.Dequeue().surface.Gone(path + " does not start. Is this program running already? Or see Desktop.md for its flags"); }
    }

    private void Hear(JsonElement message) {
      if (message.TryGetProperty("id", out var id)) {
        if (!asked.Remove(id.GetInt32(), out var answer) || answer == null) { return; }
        bool isFine = message.TryGetProperty("result", out var result);
        answer(result, isFine ? null : message.GetProperty("error").GetProperty("message").GetString());
        return;
      }
      var method = message.GetProperty("method").GetString();
      var about = message.GetProperty("params");
      if (method == "Target.attachedToTarget") {
        Attached(about.GetProperty("sessionId").GetString(), about.GetProperty("targetInfo"));
      } else if (method == "Target.detachedFromTarget") {
        if (bySession.Remove(about.GetProperty("sessionId").GetString(), out var closed)) { closed.Gone(null); }
      } else if (message.TryGetProperty("sessionId", out var session) && bySession.TryGetValue(session.GetString(), out var surface)) {
        surface.Hear(method, about);
      }
    }

    private void Attached(string session, JsonElement target) {
      if (target.GetProperty("type").GetString() != "page") { Ask(session, "Runtime.runIfWaitingForDebugger"); return; }
      var id = target.GetProperty("targetId").GetString();
      if (target.TryGetProperty("openerId", out _) || opening.Count == 0) {   // window.open: the page has said that too
        Ask("", "Target.closeTarget", w => w.WriteString("targetId", id));
        return;
      }
      var surface = opening.Dequeue().surface;
      bySession[session] = surface;
      surface.Attached(session, id);
      OpenNext();
    }

    // A second process tells the first one to open the window, and ends. Only that way does it have no tabs and no address.
    public void Open(ChromiumSurface surface, string url) {
      opening.Enqueue((surface, url));
      if (opening.Count == 1) { OpenNext(); }
    }

    private void OpenNext() {
      if (opening.Count == 0) { return; }
      var url = opening.Peek().url;
      // After the first answer, or that process would be the first one.
      Ask("", "Browser.getVersion", null, (_, _) => {
        int id = Spawn(new List<string>(common) { "--app=" + url });
        new System.Threading.Thread(() => waitpid(id, out _, 0)) { IsBackground = true }.Start();
      });
    }

    public void Ask(string session, string method, System.Action<Utf8JsonWriter> parameters = null, System.Action<JsonElement, string> answer = null) {
      if (IsGone) { return; }
      var message = new System.IO.MemoryStream();
      int id = ++last;
      using (var writer = new Utf8JsonWriter(message)) {
        writer.WriteStartObject();
        writer.WriteNumber("id", id);
        writer.WriteString("method", method);
        if (session != "") { writer.WriteString("sessionId", session); }
        writer.WriteStartObject("params");
        parameters?.Invoke(writer);
        writer.WriteEndObject();
        writer.WriteEndObject();
      }
      message.WriteByte(0);
      if (answer != null) { asked[id] = answer; }
      try { toBrowser.Write(message.GetBuffer(), 0, (int)message.Length); } catch (System.IO.IOException) { }   // it has ended: Listen says so
    }

    // After the last window.
    public void Stop() {
      Ask("", "Browser.close");
      IsGone = true;
      if (!ended.Wait(5000)) { kill(process, 9); ended.Wait(1000); }
      toBrowser.Dispose();
      if (!isTemporary) { return; }
      for (int i = 0; i < 20 && System.IO.Directory.Exists(folder); i++) {   // its other processes need a moment
        try { System.IO.Directory.Delete(folder, true); } catch (System.Exception) { System.Threading.Thread.Sleep(50); }
      }
    }
  }

  internal sealed class ChromiumSurface : ISurface {
    private readonly Chromium browser;
    private readonly Settings settings;
    private readonly IOwner owner;
    private readonly GtkMenus menus;
    private readonly GtkSign sign;
    private readonly GtkDialogs dialogs = new();
    private string session, target;
    private int window = -1;
    private string page = "", frame = "";          // the address in the window, and the frame that it is in
    private readonly string secret = System.Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(16));   // of our scripts in the page
    private long touched = -1;                    // when the user last did something in the page
    private (int width, int height)? size;       // wanted before the page is there: only then the frame of the window is complete
    private bool isReady, isFull, isGone;
    private string problem;

    public ChromiumSurface(Chromium browser, Settings settings, IOwner owner) {
      this.browser = browser;
      this.settings = settings;
      this.owner = owner;
      Gtk.Fit(settings);
      size = (settings.width, settings.height);
      menus = new GtkMenus(settings, owner, Do);
      sign = menus.Sign();
      browser.Open(this, settings.url);
    }

    private void Ask(string method, System.Action<Utf8JsonWriter> parameters = null, System.Action<JsonElement, string> answer = null) {
      if (session != null && !isGone) { browser.Ask(session, method, parameters, answer); }
    }

    // What an expression is, or null.
    private void Evaluate(string expression, System.Action<JsonElement?> answer) {
      Ask("Runtime.evaluate", w => { w.WriteString("expression", expression); w.WriteBoolean("returnByValue", true); },
          (result, problem) => answer(problem == null && result.GetProperty("result").TryGetProperty("value", out var value) ? value : null));
    }

    public void Attached(string session, string target) {
      if (isGone) { browser.Ask("", "Target.closeTarget", w => w.WriteString("targetId", target)); return; }
      this.session = session;
      this.target = target;
      Ask("Fetch.enable", w => {
        w.WriteStartArray("patterns");
        w.WriteStartObject(); w.WriteString("urlPattern", Platform.Here.Origin + "/*"); w.WriteEndObject();
        w.WriteStartObject(); w.WriteString("urlPattern", "*"); w.WriteString("resourceType", "Document"); w.WriteEndObject();
        w.WriteEndArray();
      });
      Ask("Page.enable");
      Ask("Runtime.enable");
      Ask("Runtime.addBinding", w => w.WriteString("name", "__plusTell"));
      // The scripts of the page find WebKit here, as far as they need it.
      AddScript("if(window===top){Object.defineProperty(window,'webkit',{value:{messageHandlers:{plus:{postMessage:window.__plusTell}}}});" + settings.start + Keys() + "}");
      AddScript("if(window===top||self.origin==='" + Platform.Here.Origin + "')(tell=>{for(const each of ['mousedown','pointerup','touchend','keydown'])"
        + "addEventListener(each,event=>{if(event.isTrusted&&event.key!=='Escape')tell('" + secret + " user')},true)})(window.__plusTell);");
      // The page has to wait until all of this is there: another process of the browser hears where to go, and can be faster than the one that gets the scripts.
      AddScript(Bodies.Script, () => {
        Ask("Runtime.runIfWaitingForDebugger");
        Load(settings.url);
      });
      browser.Ask("", "Browser.getWindowForTarget", w => w.WriteString("targetId", target), (result, problem) => {
        if (problem != null) { return; }
        window = result.GetProperty("windowId").GetInt32();
        var (width, height) = size.Value;
        Bounds(w => { w.WriteNumber("width", width); w.WriteNumber("height", height); });
        if (settings.shape != Shape.Normal) { Reshape(settings.shape); }
      });
    }

    private void AddScript(string source, System.Action then = null) {
      Ask("Page.addScriptToEvaluateOnNewDocument", w => w.WriteString("source", source), then == null ? null : (_, _) => then());
    }

    // A window of a browser has no menu of ours, but the keys of the menu work.
    private string Keys() {
      var all = new System.Text.StringBuilder();
      foreach (var entry in settings.menu) {
        var key = entry.kind == Kind.Command ? GtkMenus.KeyOf(entry.command) : entry.key;
        if (key == null || (entry.kind == Kind.Command && entry.command <= Command.SelectAll)) { continue; }   // the page has these already
        var name = key.name switch { "Space" => " ", "Left" or "Right" or "Up" or "Down" => "Arrow" + key.name, _ => key.name.ToLowerInvariant() };
        all.Append(all.Length == 0 ? "" : ",").Append('"').Append(key.ctrl ? 'c' : '-').Append(key.shift ? 's' : '-').Append(key.alt ? 'a' : '-')
          .Append(JsonEncodedText.Encode(name.ToLowerInvariant()).ToString()).Append("\":").Append(entry.id);
      }
      return all.Length == 0 ? "" : "((keys,tell)=>addEventListener('keydown',event=>{const id=keys[(event.ctrlKey?'c':'-')+(event.shiftKey?'s':'-')+(event.altKey?'a':'-')+event.key.toLowerCase()];"
        + "if(id===undefined||!event.isTrusted)return;event.preventDefault();event.stopImmediatePropagation();tell('" + secret + " key '+id)},true))({" + all + "},window.__plusTell);";
    }

    private bool IsOwn(string url) { return url.StartsWith(Platform.Here.Origin + "/", System.StringComparison.Ordinal); }

    public void Hear(string method, JsonElement about) {
      switch (method) {
        case "Page.frameNavigated": {
          var it = about.GetProperty("frame");
          if (it.TryGetProperty("parentId", out _)) { return; }
          frame = it.GetProperty("id").GetString();
          page = it.GetProperty("url").GetString();
          if (!isReady && !it.TryGetProperty("unreachableUrl", out _)) {
            isReady = true;
            Ask("Page.resetNavigationHistory");   // before it was a page without an answer
          }
          break;
        }
        case "Page.loadEventFired":
          if (!isReady) { return; }
          Run("document.title||(document.title=" + "\"" + JsonEncodedText.Encode(settings.title) + "\")");
          if (size != null) {
            var (width, height) = size.Value;
            size = null;
            if (settings.shape == Shape.Normal) { Resize(width, height); }
          }
          owner.Loaded();
          break;
        case "Runtime.bindingCalled": {
          if (about.GetProperty("name").GetString() != "__plusTell") { return; }
          var text = about.GetProperty("payload").GetString();
          if (!text.StartsWith(secret, System.StringComparison.Ordinal)) { owner.Said(text); return; }
          var words = text.Split(' ');
          if (words[1] == "user") { touched = System.Environment.TickCount64; return; }
          if (settings.hasHandler && !IsOwn(page)) { return; }
          foreach (var entry in settings.menu) {
            if (entry.id.ToString() != words[2] || !entry.enabled) { continue; }
            if (entry.kind == Kind.Command) { Do(entry.command); } else { owner.Chosen(entry.id); }
          }
          break;
        }
        case "Page.windowOpen": {   // there is one window: what is for a new one is shown in it, or in the browser of the user
          bool byUser = about.GetProperty("userGesture").GetBoolean();
          var url = about.GetProperty("url").GetString();
          if (owner.MayGo(url, byUser) && byUser) { Load(url); }
          break;
        }
        case "Inspector.targetCrashed":
          problem = "the web view ended unexpectedly";
          Close();
          break;
        case "Fetch.requestPaused": Answer(about); break;
      }
    }

    // ---- requests

    private void Answer(JsonElement about) {
      var id = about.GetProperty("requestId").GetString();
      var asked = about.GetProperty("request");
      string url = asked.GetProperty("url").GetString(), verb = asked.GetProperty("method").GetString();
      bool isWindow = about.GetProperty("resourceType").GetString() == "Document" && (frame == "" || about.GetProperty("frameId").GetString() == frame);
      if (!IsOwn(url)) {   // a page or a frame goes to another site
        if (page == "" || !isWindow) { Go(id, owner.MayGo(url, false)); return; }
        // The page cannot be asked now: until this goes on, it gets no messages. What it said about a click may still be on its way.
        System.Threading.Tasks.Task.Delay(touched >= 0 ? 0 : 50).ContinueWith(_ => Platform.Here.Post(() =>
          Go(id, owner.MayGo(url, touched >= 0 && System.Environment.TickCount64 - touched < 5000))));   // as long as for browsers
        return;
      }
      var read = new Request { verb = verb, url = url };
      foreach (var header in asked.GetProperty("headers").EnumerateObject()) { read.headers.Add(new(header.Name, header.Value.GetString())); }
      // A page of another site that fills the window can come here by a link, as from any other page, and nothing else. Frames of other sites are
      // not ours to answer: for them, this host is not there.
      if ((page != "" && isReady && !IsOwn(page) && !page.StartsWith("about:", System.StringComparison.Ordinal) && !(isWindow && verb == "GET")) || !owner.MayAsk(read)) {
        Platform.Refused(read);
        Finish(id, new Answer { status = 403 });
        return;
      }
      Bodies.IsBytes(read);
      if (asked.TryGetProperty("postDataEntries", out var parts)) {
        var body = new System.IO.MemoryStream();
        foreach (var part in parts.EnumerateArray()) { if (part.TryGetProperty("bytes", out var bytes)) { body.Write(bytes.GetBytesFromBase64()); } }
        read.body = body.ToArray();
      }
      owner.Ask(read, answer => Platform.Here.Post(() => {
        if (answer.status == 404 && settings.picture != null && url == Platform.Here.Origin + "/favicon.ico") {   // the icon of the window
          answer = new Answer { status = 200, body = settings.picture };
        }
        Finish(id, answer);
      }));
    }

    // Goes there, or stays: an answer without a page changes nothing.
    private void Go(string id, bool may) {
      if (may) { Ask("Fetch.continueRequest", w => w.WriteString("requestId", id)); } else { Finish(id, new Answer { status = 204 }); }
    }

    private void Finish(string id, Answer answer) {
      Ask("Fetch.fulfillRequest", w => {
        w.WriteString("requestId", id);
        w.WriteNumber("responseCode", answer.status);
        w.WriteStartArray("responseHeaders");
        foreach (var header in answer.headers) { w.WriteStartObject(); w.WriteString("name", header.Key); w.WriteString("value", header.Value); w.WriteEndObject(); }
        w.WriteEndArray();
        w.WriteBase64String("body", answer.body);
      }, (_, problem) => {
        if (problem == null || answer.status == 500 || isGone || problem == "Invalid InterceptionId.") { return; }   // the last: nobody waits for it now
        Platform.Log("Plus.Desktop: an answer cannot be sent, so it is 500: " + problem);   // a header that the browser does not take
        Finish(id, new Answer { status = 500 });
      });
    }

    // ---- what the program wants

    public void Gone(string why) {
      if (isGone) { return; }
      isGone = true;
      dialogs.Close();
      sign?.Remove();
      owner.Closed(problem ?? why);
    }

    public void Close() {
      if (isGone) { return; }
      if (session == null) { Gone(null); return; }   // Attached closes it
      browser.Ask("", "Target.closeTarget", w => w.WriteString("targetId", target));
    }

    private void Bounds(System.Action<Utf8JsonWriter> bounds) {
      if (window < 0 || isGone) { return; }
      browser.Ask("", "Browser.setWindowBounds", w => {
        w.WriteNumber("windowId", window);
        w.WriteStartObject("bounds");
        bounds(w);
        w.WriteEndObject();
      });
    }

    private void Do(Command command) {
      switch (command) {
        case Command.Quit: owner.Wanted(true); break;
        case Command.Minimize: Minimize(); break;
        case Command.FullScreen: Reshape(isFull ? Shape.Normal : Shape.Fullscreen); break;
        default:
          var name = command.ToString();
          Ask("Input.dispatchKeyEvent", w => {
            w.WriteString("type", "rawKeyDown");
            w.WriteStartArray("commands"); w.WriteStringValue(char.ToLowerInvariant(name[0]) + name.Substring(1)); w.WriteEndArray();
          });
          break;
      }
    }

    public void SetTitle(string title) { Run("document.title=\"" + JsonEncodedText.Encode(title) + "\""); }

    // The size of the window is with its frame, and that is not the same everywhere.
    public void Resize(int width, int height) {
      if (size != null) { size = (width, height); return; }
      Evaluate("[outerWidth-innerWidth,outerHeight-innerHeight]", more => {
        if (more == null) { return; }
        Bounds(w => { w.WriteNumber("width", width + (int)more.Value[0].GetDouble()); w.WriteNumber("height", height + (int)more.Value[1].GetDouble()); });
      });
    }

    public void Reshape(Shape shape) {
      if (isFull && shape != Shape.Fullscreen) { Bounds(w => w.WriteString("windowState", "normal")); }
      isFull = shape == Shape.Fullscreen;
      Bounds(w => w.WriteString("windowState", isFull ? "fullscreen" : shape == Shape.Maximized ? "maximized" : "normal"));
    }

    public void Minimize() { Bounds(w => w.WriteString("windowState", "minimized")); }
    public void Hide() { Minimize(); }     // the browser cannot hide one
    public bool HasSign => false;          // and closes it without asking

    public void Focus() {
      Bounds(w => w.WriteString("windowState", isFull ? "fullscreen" : "normal"));
      Ask("Page.bringToFront");
    }

    public void Mark(string name, bool enabled, bool ticked) { menus.Mark(name, enabled, ticked); }
    public void Run(string script) { Ask("Runtime.evaluate", w => w.WriteString("expression", script)); }
    public void Load(string url) { Ask("Page.navigate", w => w.WriteString("url", url)); }
    public void Choose(Dialog wanted) { dialogs.Choose(wanted, Ptr.Zero, settings.title); }
  }
}
