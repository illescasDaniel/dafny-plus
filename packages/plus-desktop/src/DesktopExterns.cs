// Externs of Plus.Desktop (Desktop.dfy): what is the same on all systems. No exception leaves this file.
// window: app
//
// Threads: one thread shows all windows ("the UI thread"): the one that called Run first, and on Windows one of its own. It runs the loop of the system, and nothing of the
// program but the function that decides about addresses. Requests of a page are answered on threads of their own, so a handler can take its
// time, or wait for a dialog. Everything that touches a window is sent to the UI thread with Platform.Post.
namespace Plus {
  public static class DesktopExterns {
    public static Plus.Desktop.Native New(Plus.Desktop._IOptions options) {
      Plus.DesktopNative.Platform.Prefer(options.dtor_webgpu);
      return new Plus.Desktop.Native(options);
    }

    public static void DataFolder(Dafny.ISequence<Dafny.Rune> name, out Dafny.ISequence<Dafny.Rune> folder, out Dafny.ISequence<Dafny.Rune> problem) {
      folder = problem = Dafny.Sequence<Dafny.Rune>.Empty;
      try {
        var path = Plus.DesktopNative.Platform.DataFolder(Interop.ToNet(name));
        System.IO.Directory.CreateDirectory(path);
        folder = Interop.ToDafny(path);
      } catch (System.Exception e) { problem = Interop.ToDafny(e.Message); }
    }

    // The page while somebody works on it: `dafny-plus dev` runs its server, such as Vite, and says here where that is.
    // It compiles nothing natively. In a native program the condition below is a constant, `false`, so the 5 MB of HttpClient are left out of it.
    private static readonly string server = System.Environment.GetEnvironmentVariable("PLUS_DESKTOP_PAGE");
    public static bool HasPageServer() { return System.Runtime.CompilerServices.RuntimeFeature.IsDynamicCodeSupported && !string.IsNullOrEmpty(server); }
    public static void Page(Dafny.ISequence<Dafny.Rune> target, Dafny.ISequence<Dafny.Rune> accept,
                            out bool found, out System.Numerics.BigInteger status, out Dafny.ISequence<Dafny.Rune> contentType, out Dafny.ISequence<byte> body) {
      found = false; status = 0; contentType = Dafny.Sequence<Dafny.Rune>.Empty; body = Dafny.Sequence<byte>.Empty;
      if (!System.Runtime.CompilerServices.RuntimeFeature.IsDynamicCodeSupported || string.IsNullOrEmpty(server)) { return; }
      try {
        using var response = Get(server.TrimEnd('/') + Interop.ToNet(target), Interop.ToNet(accept));
        using var bytes = new System.IO.MemoryStream();
        response.Content.ReadAsStream().CopyTo(bytes);
        status = (int)response.StatusCode;
        contentType = Interop.ToDafny(response.Content.Headers.ContentType?.ToString() ?? "application/octet-stream");
        body = Interop.Own(bytes.ToArray());
        found = true;
      } catch (System.Exception e) { Plus.DesktopNative.Platform.Log("Plus.Desktop: the server of the page does not answer: " + e.Message); }
    }

    private static System.Net.Http.HttpClient client;

    // `dafny-plus dev` starts the server and this program at the same time, so the first requests may be early.
    private static System.Net.Http.HttpResponseMessage Get(string url, string accept) {
      client ??= new System.Net.Http.HttpClient(new System.Net.Http.SocketsHttpHandler { UseProxy = false, AllowAutoRedirect = false });
      for (var clock = System.Diagnostics.Stopwatch.StartNew(); ;) {
        using var request = new System.Net.Http.HttpRequestMessage(System.Net.Http.HttpMethod.Get, url);
        if (accept != "") { request.Headers.TryAddWithoutValidation("Accept", accept); }
        try {
          return client.Send(request);
        } catch (System.Net.Http.HttpRequestException e) when (e.InnerException is System.Net.Sockets.SocketException && clock.ElapsedMilliseconds < 30_000) {
          System.Threading.Thread.Sleep(50);
        }
      }
    }

    public static bool OpenInBrowser(Dafny.ISequence<Dafny.Rune> url) {
      try { return Plus.DesktopNative.Platform.Here.OpenInBrowser(Interop.ToNet(url)); } catch (System.Exception) { return false; }
    }
  }
}

namespace Plus.DesktopNative {
  using System.Collections.Generic;

  // Why no window can be shown.
  internal sealed class Trouble : System.Exception {
    public readonly bool noWebView;
    public Trouble(bool noWebView, string message) : base(message) { this.noWebView = noWebView; }
  }

  internal enum Shape { Normal, Maximized, Fullscreen }
  internal enum Gpu { Auto, Always, Never }
  internal enum Choice { File, Files, Folder, NewFile }

  internal enum Kind { Item, Submenu, Command, Line }
  internal enum Command { Undo, Redo, Cut, Copy, Paste, SelectAll, Minimize, FullScreen, Quit }

  internal sealed class Key { public bool ctrl, shift, alt; public string name; }

  // One item of a menu; those in a submenu come after it, one deeper.
  internal sealed class Entry {
    public int id, depth;
    public Kind kind;
    public Command command;
    public string title, name;
    public Key key;            // or null
    public bool enabled;
    public bool? isTicked;     // null: it has no place for a tick

    public static string TitleOf(Command command) {
      return command switch { Command.SelectAll => "Select All", Command.FullScreen => "Full Screen", _ => command.ToString() };
    }

    // The items from `start` that are `depth` deep, each with where its own begin: right after it.
    public static IEnumerable<int> At(Entry[] all, int start, int depth) {
      for (int i = start; i < all.Length && all[i].depth >= depth; i++) { if (all[i].depth == depth) { yield return i; } }
    }
  }

  // Next to the clock.
  internal sealed class Sign { public byte[] icon; public string tooltip; public Entry[] menu; public int clicked; }

  internal sealed class Settings {
    public Entry[] menu;
    public Sign sign;              // or null
    public string title, data, url, start;
    public byte[] picture;
    public int width, height, minWidth, minHeight;
    public bool resizable, devTools;
    public bool hasHandler;        // or else a server answers
    public bool hasStrangers;      // pages of other sites can be in the window
    public Shape shape;
    public Gpu gpu;
    public System.Action<int, int> fit;   // makes width and height right for a screen with so much room, in the units of the page; for a system that knows how much there is
  }

  internal abstract class Message {
    public List<KeyValuePair<string, string>> headers = new();
    public byte[] body = System.Array.Empty<byte>();

    // The value of a header that comes once, or null.
    public string Header(string name) {
      foreach (var header in headers) { if (header.Key.Equals(name, System.StringComparison.OrdinalIgnoreCase)) { return header.Value; } }
      return null;
    }
  }

  internal sealed class Request : Message {
    public string verb, url;
    public int room = -1;   // how many bytes the page says its body has, or -1. A page can say anything
  }
  internal sealed class Answer : Message { public int status; }

  // What pages send, on Linux and macOS.
  internal static class Bodies {
    // WebKitGTK (2.52) crashes, and this program with it, in webkit_uri_scheme_request_get_http_body when the body is a Blob, or a FormData
    // with a file. So the page sends all bodies as bytes, and says so in a header, with how many there are where it knows: for a text that
    // is how many it has at least. Without it, a body is only read for a <form>.
    private const string Mark = "Plus-Body";
    public const string Script =
      "(()=>{const mark='" + Mark + "',here=self.origin,own=url=>new URL(url,document.baseURI).origin===here,send=window.fetch,"
      + "X=XMLHttpRequest.prototype,open=X.open,put=X.send,set=X.setRequestHeader;"
      + "if(!here.startsWith('app:')&&here!=='https://app.localhost')return;"   // frames without an address of their own have the origin of their page
      // Most bodies are texts or bytes already. What a `Request` was made from cannot be seen, so that is read, and then sent.
      // Nothing to do for what has no body, which is most of what a page asks.
      + "window.fetch=async(input,init)=>{const body=init?.body,verb=init?.method;"
      + "if(!(input instanceof Request)&&body==null&&(verb===undefined||verb==='GET'||verb==='HEAD'))return send(input,init);"
      + "if(!(input instanceof Request)&&(typeof body==='string'||body instanceof ArrayBuffer||ArrayBuffer.isView(body))&&own(input)){"
      + "const headers=new Headers(init.headers);headers.set(mark,typeof body==='string'?body.length:body.byteLength);return send(input,{...init,headers})}"
      + "const request=new Request(input,init);"
      + "if(!own(request.url)||request.method==='GET'||request.method==='HEAD')return send(request);"
      + "const bytes=await request.arrayBuffer(),headers=new Headers(request.headers);headers.set(mark,bytes.byteLength);"
      + "return send(request.url,{method:request.method,headers,body:bytes,signal:request.signal,cache:request.cache,redirect:request.redirect})};"
      + "X.open=function(verb,url,...rest){this.__plusOwn=own(url)&&!/^(get|head)$/i.test(verb);this.__plusWait=rest[0]??true;this.__plusType=false;"
      + "return open.call(this,verb,url,...rest)};"
      + "X.setRequestHeader=function(name,value){if(/^content-type$/i.test(name))this.__plusType=true;return set.call(this,name,value)};"
      + "X.send=function(body){if(!this.__plusOwn)return put.call(this,body);set.call(this,mark,'1');"
      + "if(!(body instanceof Blob||body instanceof FormData))return put.call(this,body);"
      + "if(!this.__plusWait)throw new DOMException('a file cannot be sent this way','NotSupportedError');"
      + "const made=new Response(body),type=made.headers.get('Content-Type');"
      + "made.arrayBuffer().then(bytes=>{if(type&&!this.__plusType)set.call(this,'Content-Type',type);put.call(this,bytes)})};"
      + "navigator.sendBeacon=(url,body)=>{window.fetch(url,{method:'POST',body,keepalive:true}).catch(()=>{});return true};"
      // The browser sends a <form> itself. A file that the user chose is fine there, and one that a script made is a Blob.
      + "const made=new WeakSet(),input=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'files'),form=HTMLFormElement.prototype,submit=form.submit,"
      + "isBad=(it,button)=>(button?.hasAttribute('formenctype')?button.formEnctype:it.enctype)==='multipart/form-data'&&[...it.elements].some(each=>made.has(each)&&each.files.length>0)"
      + "&&(console.error('WebKitGTK cannot send a form with a file that a script made. Use fetch(url, { method: \"POST\", body: new FormData(form) }).'),true);"
      + "Object.defineProperty(HTMLInputElement.prototype,'files',{...input,set(files){made.add(this);input.set.call(this,files)}});"
      + "addEventListener('change',event=>{if(event.isTrusted)made.delete(event.target)},true);"
      + "addEventListener('submit',event=>{if(isBad(event.target,event.submitter))event.preventDefault()},true);"
      + "form.submit=function(){if(!isBad(this))submit.call(this)}})()";

    // Can the body be read? Takes the mark away, and keeps what it says in `room`.
    public static bool IsBytes(Request request) {
      var said = request.Header(Mark);
      if (said != null) {
        request.headers.RemoveAll(header => header.Key.Equals(Mark, System.StringComparison.OrdinalIgnoreCase));
        if (int.TryParse(said, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out int room) && room > 1) { request.room = room; }
        return true;
      }
      string accept = request.Header("Accept") ?? "", type = request.Header("Content-Type") ?? "";
      return accept.StartsWith("text/html", System.StringComparison.Ordinal)
        && (type.StartsWith("application/x-www-form-urlencoded", System.StringComparison.Ordinal)
            || type.StartsWith("multipart/form-data", System.StringComparison.Ordinal) || type.StartsWith("text/plain", System.StringComparison.Ordinal));
    }
  }

  // Threads for the program, which wait a while for the next work: to start one takes longer than most calls.
  internal static class Threads {
    // Dafny functions recurse where C# would loop. The memory is only used when the stack grows. As in plus-http-server.
    private const int StackBytes = 64 * 1024 * 1024;
    private const int Patience = 10_000;   // milliseconds

    private static readonly System.Collections.Generic.Queue<System.Action> todo = new();
    private static int idle;               // both under `todo`

    // `work` throws nothing.
    public static void Run(System.Action work) {
      lock (todo) {
        if (idle > todo.Count) { todo.Enqueue(work); System.Threading.Monitor.Pulse(todo); return; }
      }
      new System.Threading.Thread(() => Go(work), StackBytes) { IsBackground = true }.Start();
    }

    private static void Go(System.Action work) {
      while (work != null) {
        work();
        work = null;   // not kept while this waits
        lock (todo) {
          idle++;
          while (todo.Count == 0 && System.Threading.Monitor.Wait(todo, Patience)) { }
          idle--;
          todo.TryDequeue(out work);
        }
      }
    }
  }

  internal sealed class Dialog {
    public Choice what;
    public string title, folder, name;
    public List<KeyValuePair<string, string[]>> filters = new();
    public System.Action<string[]> done;   // on the UI thread, once; empty when the user changed their mind
  }

  // What a system does with one window. All of it on the UI thread.
  internal interface ISurface {
    void Close();
    void SetTitle(string title);
    void Resize(int width, int height);
    void Reshape(Shape shape);
    void Minimize();
    void Focus();                  // also shows it
    void Hide();
    bool HasSign { get; }          // is there something that the user can click to get a hidden window back?
    void Mark(string name, bool enabled, bool ticked);
    void Run(string script);
    void Load(string url);
    void Choose(Dialog dialog);
  }

  // What a window tells the program. All of it on the UI thread.
  internal interface IOwner {
    // `answer` can be called on any thread, once. Without a handler it says 404.
    void Ask(Request request, System.Action<Answer> answer);
    // Is the request from a page of the handler? To be asked before anything is done with the body.
    bool MayAsk(Request request);
    // May the window go there? What is for the browser is opened there.
    bool MayGo(string url, bool byUser);
    void Chosen(int id);           // an item of the menu, or the sign
    void Wanted(bool quits);       // the user wants to close the window, or to end the program
    // `reply` is for a web view that gives messages an answer: true and a value in JSON, or false and what went wrong.
    void Said(string text, System.Action<bool, string> reply = null);
    void Loaded();
    void Closed(string problem);   // null: the user or the program closed it
  }

  internal abstract class Platform {
    public static Platform Here { get; private set; } =
      System.OperatingSystem.IsWindows() ? new WindowsPlatform()
      : System.OperatingSystem.IsMacOS() ? new MacPlatform()
      : new GtkPlatform();

    // WebKitGTK has no WebGPU. All windows of a program are shown by the same browser, so this is for before the first one opens. Without
    // such a browser it is WebKitGTK all the same: a page can do without WebGPU, and it asks whether there is some.
    public static void Prefer(bool webgpu) {
      if (webgpu && System.OperatingSystem.IsLinux() && Here is not ChromiumPlatform && !GtkPlatform.IsUsed && ChromiumPlatform.IsThere) { Here = new ChromiumPlatform(); }
    }

    // The origin of the pages of a handler. "localhost" makes it one that browsers trust like https, which WebGPU needs.
    public virtual string Origin => "app://localhost";
    public abstract void Start(Settings first);      // before the first window; throws Trouble
    public abstract void Post(System.Action action); // any thread. Actions run on the UI thread in this order
    public abstract void Loop(System.Action open);   // runs `open` on the UI thread, and then shows windows until Quit. What `open` throws comes out
    public abstract void Quit();                     // on the UI thread
    public abstract ISurface Open(Settings settings, IOwner owner);   // may throw Trouble
    public abstract bool OpenInBrowser(string url);  // any thread
    public abstract string Notify(string title, string text, string program);   // any thread; what went wrong, or ""
    // On the UI thread; what draws the pages, or "" when the page is told that itself. Calls `done` once, on any thread.
    public virtual void FindRenderer(System.Action<string> done) { done(""); }

    // One name of a folder on all systems. Windows drops dots and spaces at the end, so "..." and ".. " would lead out of the folder there,
    // and keeps some names for devices.
    private static bool IsName(string name) {
      if (name == "" || name != name.Trim() || name.EndsWith('.')) { return false; }
      foreach (char c in name) { if (c < ' ' || "/\\:*?\"<>|".Contains(c)) { return false; } }
      var first = name.Split('.')[0].TrimEnd().ToUpperInvariant();
      return !(first is "CON" or "PRN" or "AUX" or "NUL"
               || (first.Length == 4 && (first.StartsWith("COM") || first.StartsWith("LPT")) && !char.IsAsciiLetter(first[3])));
    }

    // The folder of a program with this name. Pages are kept in "webview" in it.
    public static string DataFolder(string name) {
      if (!IsName(name)) {
        throw new System.ArgumentException("`data` has to be a name, and not a path: " + name);
      }
      var root = System.Environment.GetFolderPath(System.Environment.SpecialFolder.LocalApplicationData, System.Environment.SpecialFolderOption.Create);
      return System.IO.Path.Combine(root, name);
    }

    public static void Refused(Request request) { Log("Plus.Desktop: refused, as a page of another site asks: " + request.verb + " " + request.url); }

    public static void Log(string message) {
      try { System.Console.Error.WriteLine(message); } catch (System.Exception) { }
    }
  }
}

namespace Plus.Desktop {
  using Plus.DesktopNative;
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DHeader = _System._ITuple2<Dafny.ISequence<Dafny.Rune>, Dafny.ISequence<Dafny.Rune>>;
  using Done = Std.Wrappers._IResult<_System._ITuple0, _IError>;
  using Monitor = System.Threading.Monitor;

  public partial class Native : IOwner {
    private const int MostHandlers = 64;   // at the same time; the other requests wait

    private static readonly object starting = new();
    private static bool isLooping;                    // under `starting`
    private static readonly System.Collections.Generic.HashSet<Native> open = new();   // on the UI thread
    private static readonly System.Collections.Generic.HashSet<Native> coming = new(); // under `starting`: will open when the UI thread gets to it

    private readonly _IOptions options;

    // All of this is under `state`.
    private readonly object state = new();
    private bool wasRun, isClosed;
    private bool isMain;                              // its end is that of the others
    private ISurface surface;                         // null before it opens, and after it was closed
    private System.Exception refusal;                 // why it did not open
    private string problem;                           // why it was closed, when nobody wanted that
    private int busy;                                 // threads that answer requests, or will
    private readonly System.Collections.Generic.Queue<System.Action> waiting = new();   // requests above MostHandlers
    private System.Collections.Generic.List<System.Action<ISurface>> before = new();    // for when it opens
    private System.Collections.Generic.List<string> scripts = new();                    // for when the first page is there; then null
    private readonly System.Collections.Generic.Dictionary<string, System.Threading.Tasks.TaskCompletionSource<string>> asked = new();
    private readonly System.Collections.Generic.HashSet<System.Threading.Tasks.TaskCompletionSource<string[]>> choosing = new();

    private Plus.Http.Handling.Handler handler;
    private System.Func<DString, bool, Plus.DesktopRules._IDecision> decide;
    private Events events;
    private string key = "";                          // what the calls of the page begin with
    private bool asks, isAsking;                      // may the window be closed? isAsking is under `state`

    public Native() { isClosed = true; }              // for `new Native` in a program
    internal Native(_IOptions options) { this.options = options; }

    public DString Origin() { return Plus.Interop.ToDafny(Platform.Here.Origin); }

    public DString Address(DString url) {
      return Plus.Interop.ToDafny(System.Uri.TryCreate(Plus.Interop.ToNet(url), System.UriKind.Absolute, out var address)
        && address.Scheme is "http" or "https" ? address.AbsoluteUri : "");
    }

    private static Done Fail(_IError error) { return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(error); }
    private static readonly Done Fine = Std.Wrappers.Result<_System._ITuple0, _IError>.create_Success(_System.Tuple0.create());

    private static int Size(System.Numerics.BigInteger n) { return n < 1 ? 1 : n > 16384 ? 16384 : (int)n; }

    private static Entry[] Read(Dafny.ISequence<Plus.DesktopRules._IEntry> menu, int first) {
      var all = Plus.Interop.Read(menu);
      var read = new Entry[all.Length];
      for (int i = 0; i < all.Length; i++) {
        var it = all[i];
        var command = it.dtor_kind.is_IsCommand ? it.dtor_kind.dtor_command : null;
        read[i] = new Entry {
          id = first + i, depth = (int)it.dtor_depth, title = Plus.Interop.ToNet(it.dtor_title), name = Plus.Interop.ToNet(it.dtor_name), enabled = it.dtor_enabled,
          kind = it.dtor_kind.is_IsItem ? Kind.Item : it.dtor_kind.is_IsSubmenu ? Kind.Submenu : it.dtor_kind.is_IsLine ? Kind.Line : Kind.Command,
          isTicked = it.dtor_checked.is_Some ? it.dtor_checked.dtor_value : null,
          key = it.dtor_key.is_Key ? new Key { ctrl = it.dtor_key.dtor_ctrl, shift = it.dtor_key.dtor_shift, alt = it.dtor_key.dtor_alt, name = Plus.Interop.ToNet(it.dtor_key.dtor_name) } : null
        };
        if (command != null) {
          read[i].command = command.is_Undo ? Command.Undo : command.is_Redo ? Command.Redo : command.is_Cut ? Command.Cut : command.is_Copy ? Command.Copy
            : command.is_Paste ? Command.Paste : command.is_SelectAll ? Command.SelectAll : command.is_Minimize ? Command.Minimize
            : command.is_FullScreen ? Command.FullScreen : Command.Quit;
          read[i].title = Entry.TitleOf(read[i].command);
        }
      }
      return read;
    }

    private static Sign Read(Std.Wrappers._IOption<Plus.DesktopRules._ISign> sign, int first) {
      if (sign.is_None) { return null; }
      var menu = Read(sign.dtor_value.dtor_menu, first);
      return new Sign { icon = Plus.Interop.Read(sign.dtor_value.dtor_icon), tooltip = Plus.Interop.ToNet(sign.dtor_value.dtor_tooltip), menu = menu, clicked = first + menu.Length };
    }

    private Settings Read(string url, string start, _IExtras extras) {
      var settings = new Settings {
        menu = Read(extras.dtor_menu, 0), sign = Read(extras.dtor_tray, extras.dtor_menu.Count),
        title = Plus.Interop.ToNet(options.dtor_title), url = url, start = start,
        data = Plus.Interop.ToNet(options.dtor_data), picture = Plus.Interop.Read(options.dtor_icon),
        width = System.Math.Max(Size(options.dtor_width), Size(options.dtor_minWidth)),
        height = System.Math.Max(Size(options.dtor_height), Size(options.dtor_minHeight)),
        minWidth = Size(options.dtor_minWidth), minHeight = Size(options.dtor_minHeight),
        resizable = options.dtor_resizable, devTools = options.dtor_devTools, shape = Read(options.dtor_shape),
        hasHandler = handler != null, hasStrangers = handler == null || options.dtor_origins.Count > 0,
        gpu = options.dtor_gpu.is_Always ? DesktopNative.Gpu.Always : options.dtor_gpu.is_Never ? DesktopNative.Gpu.Never : DesktopNative.Gpu.Auto
      };
      settings.fit = (width, height) => {
        if (options.dtor_screen.is_None) { return; }
        var size = Plus.DesktopRules.__default.Fitted(options.dtor_width, options.dtor_height, options.dtor_screen.dtor_value, _System.Tuple2<System.Numerics.BigInteger, System.Numerics.BigInteger>.create(width, height));
        settings.width = System.Math.Max(Size(size.dtor__0), settings.minWidth);
        settings.height = System.Math.Max(Size(size.dtor__1), settings.minHeight);
      };
      return settings;
    }

    private static DesktopNative.Shape Read(_IShape shape) {
      return shape.is_Maximized ? DesktopNative.Shape.Maximized : shape.is_Fullscreen ? DesktopNative.Shape.Fullscreen : DesktopNative.Shape.Normal;
    }

    // ---- from the beginning to the end

    public Done Run(DString url, Std.Wrappers._IOption<Plus.Http.Handling.Handler> handler, DString start,
                    System.Func<DString, bool, Plus.DesktopRules._IDecision> decide, _IExtras extras) {
      bool isFirst;
      lock (state) {
        if (wasRun || isClosed) { return Fail(Error.create_NotOpen()); }
        wasRun = true;
        this.handler = handler.is_Some ? handler.dtor_value : null;
        this.decide = decide;
        events = extras.dtor_events;
        asks = extras.dtor_asks;
        key = Plus.Interop.ToNet(extras.dtor_key);
      }
      lock (starting) {
        isMain = isFirst = !isLooping;
        isLooping = true;
        coming.Add(this);
      }
      try {
        var settings = Read(Plus.Interop.ToNet(url), Plus.Interop.ToNet(start), extras);
        if (settings.data != "") { Platform.DataFolder(settings.data); }   // is it a name?
        if (isFirst) {
          Platform.Here.Start(settings);
          Platform.Here.Loop(() => Open(settings));
        } else {
          Platform.Here.Post(() => { try { Open(settings); } catch (System.Exception e) { Refuse(e); } });
          lock (state) { while (!isClosed) { Monitor.Wait(state); } }
          if (refusal != null) { throw refusal; }
        }
      } catch (System.Exception e) {
        Closed(null);
        if (e is Trouble trouble) {
          var why = Plus.Interop.ToDafny(trouble.Message);
          return Fail(trouble.noWebView ? Error.create_NoWebView(why) : Error.create_NoDisplay(why));
        }
        return Fail(Error.create_Other(Plus.Interop.ToDafny(e.Message)));
      } finally {
        if (isFirst) {   // nobody opens those that came too late
          Native[] late;
          lock (starting) {
            isLooping = false;
            coming.Remove(this);
            late = new Native[coming.Count];
            coming.CopyTo(late);
            coming.Clear();
          }
          foreach (var each in late) { each.Refuse(new System.OperationCanceledException(Ending)); }
        }
      }
      return problem == null ? Fine : Fail(Error.create_Other(Plus.Interop.ToDafny(problem)));
    }

    // Until no handler is running any more: the caller may go on and change objects that a handler reads.
    public bool WaitForHandlers(Std.Wrappers._IOption<System.Numerics.BigInteger> atMost) {
      bool hasLimit = isMain && atMost.is_Some && atMost.dtor_value < int.MaxValue;   // that is 25 days
      var clock = System.Diagnostics.Stopwatch.StartNew();
      lock (state) {
        while (busy > 0) {
          long left = hasLimit ? (long)atMost.dtor_value - clock.ElapsedMilliseconds : System.Threading.Timeout.Infinite;
          if (hasLimit && left <= 0) { return false; }
          Monitor.Wait(state, (int)left);
        }
      }
      return true;
    }

    private const string Ending = "the program is closing its windows";

    private void Refuse(System.Exception why) {
      lock (state) { if (!isClosed) { refusal = why; } }
      Closed(null);
    }

    private void Open(Settings settings) {   // UI thread
      lock (starting) { if (!coming.Remove(this) || !isLooping) { throw new System.OperationCanceledException(Ending); } }
      var made = Platform.Here.Open(settings, this);
      open.Add(this);
      lock (state) {
        surface = made;
        foreach (var action in before) { Post(action); }   // later, as one of them may close the window
        before = null;
      }
    }

    // UI thread, or no window was made.
    void IOwner.Closed(string why) { Closed(why); }

    private void Closed(string why) {
      bool wasOpen;
      lock (state) {
        if (isClosed) { return; }
        isClosed = true;
        wasOpen = surface != null;
        surface = null; before = null; scripts = null; problem = why;
        waiting.Clear();
        foreach (var answer in asked.Values) { answer.TrySetResult(null); }
        asked.Clear();
        foreach (var answer in choosing) { answer.TrySetResult(null); }
        choosing.Clear();
        Monitor.PulseAll(state);
      }
      if (!wasOpen) { return; }
      open.Remove(this);
      if (isMain) {
        foreach (var other in new System.Collections.Generic.List<Native>(open)) {
          other.surface?.Close();
          other.Closed(null);   // not every web view says so at once, and nobody listens after Quit
        }
        lock (starting) { isLooping = false; }
        Platform.Here.Quit();
      }
    }

    // ---- requests

    void IOwner.Ask(Request request, System.Action<Answer> answer) {   // UI thread
      if (handler == null) { answer(Plain(404, "Not Found\n")); return; }
      if (!Start(() => answer(Handle(request)))) { answer(Plain(503, "Service Unavailable\n")); }
    }

    // On another thread, when there is one of the MostHandlers. False: there is no memory for it.
    private bool Start(System.Action work) {   // UI thread
      lock (state) {
        if (isClosed) { return true; }
        if (busy >= MostHandlers) { waiting.Enqueue(work); return true; }
        busy++;
      }
      try {
        Threads.Run(() => Work(work));
        return true;
      } catch (System.Exception e) {
        lock (state) { busy--; Monitor.PulseAll(state); }
        Platform.Log("Plus.Desktop: " + e.Message);
        return false;
      }
    }

    // What the user does with the window, on a thread that is not one of the MostHandlers: it has to work when those are all busy.
    private bool Begin(System.Action work) {   // UI thread
      lock (state) {
        if (isClosed) { return false; }
        busy++;
      }
      try {
        Threads.Run(() => {
          try { work(); } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e.Message); }
          lock (state) { busy--; Monitor.PulseAll(state); }
        });
        return true;
      } catch (System.Exception e) {
        lock (state) { busy--; Monitor.PulseAll(state); }
        Platform.Log("Plus.Desktop: " + e.Message);
        return false;
      }
    }

    void IOwner.Chosen(int id) { Begin(() => events.Chosen(id)); }

    void IOwner.Wanted(bool quits) {   // UI thread
      if (quits && !isMain) {   // the end of the program is that of the main window
        foreach (var each in open) { if (each.isMain) { ((IOwner)each).Wanted(true); return; } }
      }
      if (!asks) { surface?.Close(); return; }
      lock (state) {
        if (isClosed || isAsking) { return; }
        isAsking = true;
      }
      bool isStarted = Begin(() => {
        bool may = true;
        try { may = events.MayClose(quits); } finally {
          lock (state) { isAsking = false; }
          if (may) { Close(); }
        }
      });
      if (!isStarted) { surface?.Close(); }
    }

    private void Work(System.Action work) {
      while (true) {
        try { work(); } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e.Message); }
        lock (state) {
          if (waiting.Count == 0) { busy--; Monitor.PulseAll(state); return; }
          work = waiting.Dequeue();
        }
      }
    }

    private static Answer Plain(int status, string text) {
      var answer = new Answer { status = status, body = System.Text.Encoding.ASCII.GetBytes(text) };
      answer.headers.Add(new("Content-Type", "text/plain"));
      return answer;
    }

    bool IOwner.MayAsk(Request request) {
      try {
        return Plus.DesktopRules.__default.IsOwn(Read(request, "/", ""), Origin());
      } catch (System.Exception e) {
        Platform.Log("Plus.Desktop: " + e.Message);
        return false;
      }
    }

    private static Plus.Http.Message._IRequest Read(Request request, string path, string query) {
      var headers = new DHeader[request.headers.Count];
      for (int i = 0; i < headers.Length; i++) {
        headers[i] = _System.Tuple2<DString, DString>.create(
          Plus.Interop.ToDafny(request.headers[i].Key), Plus.Interop.ToDafny(request.headers[i].Value));
      }
      return Plus.Http.Message.Request.create(
        Plus.Http.Message.__default.ParseMethod(Plus.Interop.ToDafny(request.verb)), Plus.Interop.ToDafny(path), Plus.Interop.ToDafny(query),
        Plus.Interop.Own(headers), Plus.Interop.Own(request.body), Dafny.Sequence<Dafny.Rune>.Empty);
    }

    // As plus-http-server does it: a handler that halts answers 500.
    private Answer Handle(Request request) {
      try {
        var target = request.url.StartsWith(Platform.Here.Origin, System.StringComparison.Ordinal)
          ? request.url.Substring(Platform.Here.Origin.Length) : "/";
        int fragment = target.IndexOf('#');
        if (fragment >= 0) { target = target.Substring(0, fragment); }
        int mark = target.IndexOf('?');
        var path = mark < 0 ? target : target.Substring(0, mark);
        var response = handler.Handle(Read(request, path == "" ? "/" : path, mark < 0 ? "" : target.Substring(mark + 1)));
        if (response.dtor_status < 200 || response.dtor_status > 599) {
          Platform.Log("Plus.Desktop: " + response.dtor_status + " is no status to answer with");
          return Plain(500, "Internal Server Error\n");
        }
        var answer = new Answer { status = (int)response.dtor_status };
        foreach (var header in Plus.Interop.Read(response.dtor_headers)) {
          var name = Plus.Interop.ToNet(header.dtor__0);
          var value = Plus.Interop.ToNet(header.dtor__1);
          if (name == "" || name.IndexOfAny(new[] { ' ', '\t', ':' }) >= 0) { continue; }
          if (name.Equals("Content-Length", System.StringComparison.OrdinalIgnoreCase) || (name + value).IndexOfAny(new[] { '\r', '\n', '\0' }) >= 0) { continue; }
          answer.headers.Add(new(name, value));
        }
        if (request.verb != "HEAD") { answer.body = Plus.Interop.Read(response.dtor_body); }
        return answer;
      } catch (System.Exception e) {
        Platform.Log("Plus.Desktop: a handler failed: " + e.Message + (e is Dafny.HaltException ? "" : "\n" + e.StackTrace));
        return Plain(500, "Internal Server Error\n");
      }
    }

    // ---- where to go

    bool IOwner.MayGo(string url, bool byUser) {   // UI thread
      try {
        var decision = decide(Plus.Interop.ToDafny(url), byUser);
        if (decision.is_Browser) { Platform.Here.OpenInBrowser(url); }
        return decision.is_Stay;
      } catch (System.Exception e) {
        Platform.Log("Plus.Desktop: " + e.Message);
        return false;
      }
    }

    // ---- the page

    void IOwner.Loaded() {   // UI thread
      System.Collections.Generic.List<string> todo;
      ISurface there;
      lock (state) { todo = scripts; scripts = null; there = surface; }
      if (todo != null && there != null) { foreach (var script in todo) { there.Run(script); } }
    }

    // When the page is there; scripts run in the order in which they came.
    private bool Send(params string[] all) {
      lock (state) {
        if (isClosed) { return false; }
        if (scripts != null) { scripts.AddRange(all); return true; }
      }
      Do(surface => { foreach (var script in all) { surface.Run(script); } });
      return true;
    }

    public void Tell(DString script) { Send(Plus.Interop.ToNet(script)); }
    public void TellAll(DString script) {
      lock (state) { if (isClosed || surface == null) { return; } }
      var text = Plus.Interop.ToNet(script);
      Platform.Here.Post(() => { foreach (var each in new System.Collections.Generic.List<Native>(open)) { each.Send(text); } });
    }

    // UI thread. Anything on the page can say something: only a key or an id that we made means something.
    void IOwner.Said(string text, System.Action<bool, string> reply) {
      int space = text.IndexOf(' ');
      if (space > 0 && space == key.Length && text.StartsWith(key, System.StringComparison.Ordinal)) { Called(text, space + 1, reply); return; }
      if (reply != null) { reply(false, "this is not a call"); return; }
      if (space < 0) { return; }
      lock (state) {
        if (asked.Remove(text.Substring(0, space), out var answer)) { answer.TrySetResult(text.Substring(space + 1)); }
      }
    }

    // ---- calls of the page: ID NAME JSON

    private sealed class Said { public string id, text; public bool ok; public System.Action<bool, string> reply; }
    private System.Collections.Generic.List<Said> answers = new();   // that wait for the UI thread; the lock is `giving`
    private readonly object giving = new();

    private void Called(string text, int from, System.Action<bool, string> reply) {
      int first = text.IndexOf(' ', from), second = first < 0 ? -1 : text.IndexOf(' ', first + 1);
      if (second < 0) { reply?.Invoke(false, "this is not a call"); return; }   // our script writes none like that
      var answer = new Said { id = text.Substring(from, first - from), reply = reply };
      bool isStarted = Start(() => {
        try {
          var name = System.Uri.UnescapeDataString(text.Substring(first + 1, second - first - 1));
          events.Called(Plus.Interop.ToDafny(name), Plus.Interop.Own(System.Text.Encoding.UTF8.GetBytes(text, second + 1, text.Length - second - 1)), out answer.ok, out var output);
          answer.text = Plus.Interop.ToNet(output);
        } catch (System.Exception e) {
          Platform.Log("Plus.Desktop: a call failed: " + e.Message + (e is Dafny.HaltException ? "" : "\n" + e.StackTrace));
          answer.ok = false;
          answer.text = "the program failed";
        }
        Give(answer);
      });
      if (!isStarted) { answer.text = "the program has no memory for this"; Give(answer); }
    }

    // All that are ready when the UI thread gets to it go to the page together.
    private void Give(Said answer) {
      lock (giving) {
        answers.Add(answer);
        if (answers.Count > 1) { return; }
      }
      Post(surface => {
        System.Collections.Generic.List<Said> all;
        lock (giving) { all = answers; answers = new(); }
        System.Text.StringBuilder script = null;
        foreach (var each in all) {
          if (each.reply != null) { each.reply(each.ok, each.text); continue; }
          script ??= new("if(window.__plusHere)__plusGot([");
          script.Append("['").Append(each.id).Append(each.ok ? "',1," : "',0,");
          Quote(script, each.text);
          script.Append("],");
        }
        if (script != null) { surface.Run(script.Append("])").ToString()); }
      });
    }

    // A text in JavaScript. It ends at its quote, and a line does not go on in it: these, and what begins an escape, are escaped.
    private static void Quote(System.Text.StringBuilder script, string text) {
      script.Append('"');
      var rest = System.MemoryExtensions.AsSpan(text);
      while (true) {
        int plain = System.MemoryExtensions.IndexOfAny(rest, "\"\\\r\n");
        if (plain < 0) { script.Append(rest).Append('"'); return; }
        script.Append(rest.Slice(0, plain)).Append('\\').Append(rest[plain] switch { '\r' => 'r', '\n' => 'n', var other => other });
        rest = rest.Slice(plain + 1);
      }
    }

    public DString NewId() {
      return Plus.Interop.ToDafny(System.Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(16)));
    }

    private static Std.Wrappers._IResult<DString, _IError> NoText(_IError error) {
      return Std.Wrappers.Result<DString, _IError>.create_Failure(error);
    }

    public Std.Wrappers._IResult<DString, _IError> Ask(DString id, DString script, DString check, System.Numerics.BigInteger milliseconds) {
      var name = Plus.Interop.ToNet(id);
      var answer = new System.Threading.Tasks.TaskCompletionSource<string>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      lock (state) {
        if (isClosed || !wasRun) { return NoText(Error.create_NotOpen()); }   // nobody would open it while this waits
        asked[name] = answer;
      }
      Send(Plus.Interop.ToNet(script), Plus.Interop.ToNet(check));
      bool isThere = answer.Task.Wait(milliseconds > int.MaxValue ? int.MaxValue : (int)milliseconds);
      lock (state) { asked.Remove(name); }
      return !isThere ? NoText(Error.create_Timeout()) : answer.Task.Result == null ? NoText(Error.create_NotOpen())
        : Std.Wrappers.Result<DString, _IError>.create_Success(Plus.Interop.ToDafny(answer.Task.Result));
    }

    public DString Renderer() {
      var answer = new System.Threading.Tasks.TaskCompletionSource<string>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      Do(_ => Platform.Here.FindRenderer(name => answer.TrySetResult(name)));
      return Plus.Interop.ToDafny(answer.Task.Wait(5000) ? answer.Task.Result : "");
    }

    // ---- the window

    private void Do(System.Action<ISurface> action) {
      lock (state) {
        if (isClosed) { return; }
        if (before != null) { before.Add(action); } else { Post(action); }
      }
    }

    private void Post(System.Action<ISurface> action) {
      Platform.Here.Post(() => { if (surface != null) { action(surface); } });
    }

    public void Close() { Do(surface => surface.Close()); }
    public void SetTitle(DString title) { var text = Plus.Interop.ToNet(title); Do(surface => surface.SetTitle(text)); }
    public void Resize(System.Numerics.BigInteger width, System.Numerics.BigInteger height) {
      int w = System.Math.Max(Size(width), Size(options.dtor_minWidth)), h = System.Math.Max(Size(height), Size(options.dtor_minHeight));
      Do(surface => surface.Resize(w, h));
    }
    public void Reshape(_IShape shape) { var wanted = Read(shape); Do(surface => surface.Reshape(wanted)); }
    public void Minimize() { Do(surface => surface.Minimize()); }
    public void Focus() { Do(surface => surface.Focus()); }
    public void Hide() { Do(surface => surface.Hide()); }
    public bool HideInTray() {
      var answer = new System.Threading.Tasks.TaskCompletionSource<bool>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      Do(surface => {
        bool may = surface.HasSign;
        if (may) { surface.Hide(); }
        answer.TrySetResult(may);
      });
      return answer.Task.Wait(5000) && answer.Task.Result;
    }
    public void Mark(DString item, bool enabled, bool ticked) {
      var name = Plus.Interop.ToNet(item);
      if (name != "") { Do(surface => surface.Mark(name, enabled, ticked)); }
    }
    public DString Notify(DString title, DString text) {
      try {
        return Plus.Interop.ToDafny(Platform.Here.Notify(Plus.Interop.ToNet(title), Plus.Interop.ToNet(text), Plus.Interop.ToNet(options.dtor_title)));
      } catch (System.Exception e) { return Plus.Interop.ToDafny(e.Message == "" ? "no notification can be shown" : e.Message); }
    }

    // ---- dialogs

    public Std.Wrappers._IResult<Dafny.ISequence<DString>, _IError> Choose(
        _IChoice what, DString title, DString folder, DString name, Dafny.ISequence<_IFilter> filters) {
      var answer = new System.Threading.Tasks.TaskCompletionSource<string[]>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      var dialog = new Dialog {
        what = what.is_Folder ? DesktopNative.Choice.Folder : what.is_New__ ? DesktopNative.Choice.NewFile
             : what.dtor_several ? DesktopNative.Choice.Files : DesktopNative.Choice.File,
        title = Plus.Interop.ToNet(title), folder = Plus.Interop.ToNet(folder), name = Plus.Interop.ToNet(name),
        done = paths => answer.TrySetResult(paths)
      };
      foreach (var filter in Plus.Interop.Read(filters)) {
        var endings = Plus.Interop.Read(filter.dtor_extensions);
        dialog.filters.Add(new(Plus.Interop.ToNet(filter.dtor_name), System.Array.ConvertAll(endings, e => Plus.Interop.ToNet(e).TrimStart('.'))));
      }
      lock (state) {
        if (isClosed || surface == null) { return NoFiles(Error.create_NotOpen()); }
        choosing.Add(answer);
      }
      Do(surface => {
        try { surface.Choose(dialog); } catch (System.Exception e) { answer.TrySetException(e); }
      });
      try {
        var paths = answer.Task.GetAwaiter().GetResult();
        return paths == null ? NoFiles(Error.create_NotOpen())
          : Std.Wrappers.Result<Dafny.ISequence<DString>, _IError>.create_Success(Plus.Interop.Own(System.Array.ConvertAll(paths, Plus.Interop.ToDafny)));
      } catch (System.Exception e) {
        return NoFiles(Error.create_Other(Plus.Interop.ToDafny(e.Message)));
      } finally {
        lock (state) { choosing.Remove(answer); }
      }
    }

    private static Std.Wrappers._IResult<Dafny.ISequence<DString>, _IError> NoFiles(_IError error) {
      return Std.Wrappers.Result<Dafny.ISequence<DString>, _IError>.create_Failure(error);
    }
  }
}
