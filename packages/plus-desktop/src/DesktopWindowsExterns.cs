// Plus.Desktop on Windows: Win32 and WebView2, https://learn.microsoft.com/microsoft-edge/webview2/reference/win32/.
//
// The packages of Microsoft for it need a DLL next to the program and parts of .NET that native executables do not have. So this finds the
// runtime itself, as its loader does, and calls the interfaces by the number of their methods, which are those of WebView2.h and never change.
namespace Plus.DesktopNative {
  using System.Collections.Generic;
  using System.Runtime.InteropServices;
  using Ptr = System.IntPtr;

  internal static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int x, y; }
    [StructLayout(LayoutKind.Sequential)] public struct Message { public Ptr window; public uint what; public Ptr w, l; public uint time; public Point point; }
    [StructLayout(LayoutKind.Sequential)] public struct MonitorInfo { public int size; public Rect all, work; public uint flags; }
    [StructLayout(LayoutKind.Sequential)] public struct Placement { public int size, flags, show; public Point min, max; public Rect normal; }
    [StructLayout(LayoutKind.Sequential)] public struct Class {
      public int size, style; public Ptr procedure; public int extra, windowExtra; public Ptr instance, icon, cursor, background, menu, name, smallIcon;
    }

    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate Ptr Procedure(Ptr window, uint message, Ptr w, Ptr l);

    [DllImport("kernel32")] public static extern Ptr GetModuleHandleW(Ptr name);
    [DllImport("user32", SetLastError = true)] public static extern ushort RegisterClassExW(ref Class it);
    [DllImport("user32", SetLastError = true, CharSet = CharSet.Unicode)] public static extern Ptr CreateWindowExW(
      int extended, string type, string title, uint style, int x, int y, int width, int height, Ptr parent, Ptr menu, Ptr instance, Ptr data);
    [DllImport("user32")] public static extern Ptr DefWindowProcW(Ptr window, uint message, Ptr w, Ptr l);
    [DllImport("user32")] public static extern int GetMessageW(out Message message, Ptr window, uint first, uint last);
    [DllImport("user32")] public static extern int TranslateMessage(ref Message message);
    [DllImport("user32")] public static extern Ptr DispatchMessageW(ref Message message);
    [DllImport("user32")] public static extern int PostMessageW(Ptr window, uint message, Ptr w, Ptr l);
    [DllImport("user32")] public static extern Ptr SendMessageW(Ptr window, uint message, Ptr w, Ptr l);
    [DllImport("user32")] public static extern int DestroyWindow(Ptr window);
    [DllImport("user32")] public static extern Ptr GetLastActivePopup(Ptr window);
    [DllImport("user32")] public static extern int ShowWindow(Ptr window, int how);
    [DllImport("user32")] public static extern int UpdateWindow(Ptr window);
    [DllImport("user32")] public static extern int IsIconic(Ptr window);
    [DllImport("user32")] public static extern int SetForegroundWindow(Ptr window);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int SetWindowTextW(Ptr window, string text);
    [DllImport("user32")] public static extern int SetWindowPos(Ptr window, Ptr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32")] public static extern int GetClientRect(Ptr window, out Rect rect);
    [DllImport("user32")] public static extern int GetWindowPlacement(Ptr window, ref Placement placement);
    [DllImport("user32")] public static extern int SetWindowPlacement(Ptr window, ref Placement placement);
    [DllImport("user32")] public static extern Ptr GetWindowLongPtrW(Ptr window, int index);
    [DllImport("user32")] public static extern Ptr SetWindowLongPtrW(Ptr window, int index, Ptr value);
    [DllImport("user32")] public static extern Ptr MonitorFromWindow(Ptr window, uint how);
    [DllImport("user32")] public static extern int GetMonitorInfoW(Ptr monitor, ref MonitorInfo info);
    [DllImport("user32")] public static extern int SetProcessDpiAwarenessContext(Ptr context);
    [DllImport("user32")] public static extern uint GetDpiForWindow(Ptr window);
    [DllImport("user32")] public static extern int AdjustWindowRectExForDpi(ref Rect rect, uint style, int menu, uint extended, uint dpi);
    [DllImport("user32")] public static extern Ptr LoadCursorW(Ptr instance, Ptr name);
    [DllImport("user32")] public static extern Ptr CreateIconFromResourceEx(byte[] bits, int size, int isIcon, int version, int width, int height, uint flags);

    [DllImport("user32")] public static extern Ptr CreateMenu();
    [DllImport("user32")] public static extern Ptr CreatePopupMenu();
    [DllImport("user32")] public static extern int DestroyMenu(Ptr menu);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int AppendMenuW(Ptr menu, uint flags, Ptr id, string text);
    [DllImport("user32")] public static extern int SetMenu(Ptr window, Ptr menu);
    [DllImport("user32")] public static extern int DrawMenuBar(Ptr window);
    [DllImport("user32")] public static extern int EnableMenuItem(Ptr menu, uint id, uint flags);
    [DllImport("user32")] public static extern uint CheckMenuItem(Ptr menu, uint id, uint flags);
    [DllImport("user32")] public static extern int TrackPopupMenu(Ptr menu, uint flags, int x, int y, int reserved, Ptr window, Ptr rect);
    [DllImport("user32")] public static extern int GetCursorPos(out Point point);
    [DllImport("user32")] public static extern short GetKeyState(int key);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern short VkKeyScanW(char letter);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern uint RegisterWindowMessageW(string name);
    [DllImport("user32")] public static extern Ptr LoadIconW(Ptr instance, Ptr name);
    [DllImport("user32")] public static extern int DestroyIcon(Ptr icon);

    // An icon next to the clock.
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct Tray {
      public int size; public Ptr window; public uint id, flags, message; public Ptr icon;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string tip;
      public uint state, mask;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string text;
      public uint version;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string title;
      public uint kind; public System.Guid guid; public Ptr large;
    }
    [DllImport("shell32", CharSet = CharSet.Unicode)] public static extern int Shell_NotifyIconW(uint what, ref Tray tray);

    [DllImport("ole32")] public static extern int OleInitialize(Ptr reserved);
    [DllImport("ole32")] public static extern int CoCreateInstance(ref System.Guid type, Ptr outer, uint context, ref System.Guid what, out Ptr made);
    [DllImport("shlwapi")] public static extern Ptr SHCreateMemStream(byte[] bytes, uint size);
    [DllImport("shell32", CharSet = CharSet.Unicode)] public static extern int SHCreateItemFromParsingName(string path, Ptr context, ref System.Guid what, out Ptr item);
  }

  // Interfaces of COM: a pointer to an object is a pointer to a pointer to a table of functions. The first three are the same for all.
  internal static class Com {
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int AskFor(Ptr self, ref System.Guid what, out Ptr found);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate uint Count(Ptr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Act(Ptr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int GetPointer(Ptr self, out Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int GetInt(Ptr self, out int value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int PutInt(Ptr self, int value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int PutPointer(Ptr self, Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int PutText(Ptr self, [MarshalAs(UnmanagedType.LPWStr)] string value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int PutRect(Ptr self, Win.Rect value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Listen(Ptr self, Ptr handler, out long token);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Script(Ptr self, [MarshalAs(UnmanagedType.LPWStr)] string text, Ptr handler);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int CallTools(
      Ptr self, [MarshalAs(UnmanagedType.LPWStr)] string method, [MarshalAs(UnmanagedType.LPWStr)] string json, Ptr handler);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Filter(Ptr self, [MarshalAs(UnmanagedType.LPWStr)] string url, int context);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int FilterKinds(
      Ptr self, [MarshalAs(UnmanagedType.LPWStr)] string url, int context, uint kinds);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int MakeController(Ptr self, Ptr window, Ptr handler);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int MakeResponse(Ptr self, Ptr content, int status,
      [MarshalAs(UnmanagedType.LPWStr)] string reason, [MarshalAs(UnmanagedType.LPWStr)] string headers, out Ptr response);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int GetPair(Ptr self, out Ptr name, out Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Read(Ptr self, byte[] buffer, int count, out int read);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int GetKind(Ptr self, uint kind, out Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int GetItem(Ptr self, uint index, out Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int PutFilters(Ptr self, int count, Ptr filters);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] public delegate int Create(
      [MarshalAs(UnmanagedType.U1)] bool yes, int kind, [MarshalAs(UnmanagedType.LPWStr)] string folder, Ptr options, Ptr handler);

    public static Ptr Slot(Ptr it, int index) { return Marshal.ReadIntPtr(Marshal.ReadIntPtr(it), index * Ptr.Size); }

    public static void Check(int result) { if (result < 0) { Marshal.ThrowExceptionForHR(result); } }

    public static void Release(Ptr it) { if (it != Ptr.Zero) { Marshal.GetDelegateForFunctionPointer<Count>(Slot(it, 2))(it); } }
    public static void Keep(Ptr it) { Marshal.GetDelegateForFunctionPointer<Count>(Slot(it, 1))(it); }
    public static Ptr As(Ptr it, System.Guid what) {
      return Marshal.GetDelegateForFunctionPointer<AskFor>(Slot(it, 0))(it, ref what, out var found) >= 0 ? found : Ptr.Zero;
    }
    public static int Do(Ptr it, int index) { return Marshal.GetDelegateForFunctionPointer<Act>(Slot(it, index))(it); }
    public static Ptr Get(Ptr it, int index) {
      Check(Marshal.GetDelegateForFunctionPointer<GetPointer>(Slot(it, index))(it, out var value));
      return value;
    }
    public static int Number(Ptr it, int index) {
      Check(Marshal.GetDelegateForFunctionPointer<GetInt>(Slot(it, index))(it, out int value));
      return value;
    }
    public static string Take(Ptr text) {   // the caller of COM frees what it gets
      if (text == Ptr.Zero) { return ""; }
      try { return Marshal.PtrToStringUni(text); } finally { Marshal.FreeCoTaskMem(text); }
    }
    public static string Text(Ptr it, int index) { return Take(Get(it, index)); }
    public static void Put(Ptr it, int index, int value) { Check(Marshal.GetDelegateForFunctionPointer<PutInt>(Slot(it, index))(it, value)); }
    public static void Put(Ptr it, int index, Ptr value) { Check(Marshal.GetDelegateForFunctionPointer<PutPointer>(Slot(it, index))(it, value)); }
    public static void Put(Ptr it, int index, string value) { Check(Marshal.GetDelegateForFunctionPointer<PutText>(Slot(it, index))(it, value)); }

    public static void On(Ptr it, int index, string type, System.Action<Ptr> handler) {
      var made = new Handler(type, (_, arguments) => handler(arguments));
      try { Check(Marshal.GetDelegateForFunctionPointer<Listen>(Slot(it, index))(it, made.pointer, out _)); } finally { Release(made.pointer); }
    }

    public static void Safely(System.Action action) {
      try { action(); } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e); }
    }

    // One of our own objects, for WebView2 to call. It is freed when nobody has it any more.
    public abstract class Made {
      private static readonly Dictionary<Ptr, Made> all = new();
      private static readonly AskFor askFor = (Ptr self, ref System.Guid what, out Ptr found) => {
        found = Ptr.Zero;
        lock (all) {
          if (!all.TryGetValue(self, out var it) || (what != it.type && what != unknown)) { return unchecked((int)0x80004002); }
          it.count++;
        }
        found = self;
        return 0;
      };
      private static readonly Count keep = self => { lock (all) { return ++all[self].count; } };
      private static readonly Count release = self => {
        lock (all) {
          var it = all[self];
          if (--it.count > 0) { return it.count; }
          all.Remove(self);
        }
        Marshal.FreeHGlobal(self);
        return 0;
      };
      private static readonly System.Guid unknown = new("00000000-0000-0000-c000-000000000046");

      public Ptr pointer;     // for one owner, who calls Release
      private readonly System.Guid type;
      private uint count = 1;

      protected Made(string type) { this.type = new System.Guid(type); }

      // The table is in the same piece of memory, right after the pointer to it. Every delegate here has the attribute that makes the native
      // compiler write its code.
      [System.Diagnostics.CodeAnalysis.UnconditionalSuppressMessage("AOT", "IL3050")]
      protected void Build(params System.Delegate[] methods) {
        pointer = Marshal.AllocHGlobal((4 + methods.Length) * Ptr.Size);
        Marshal.WriteIntPtr(pointer, pointer + Ptr.Size);
        Marshal.WriteIntPtr(pointer, 1 * Ptr.Size, Marshal.GetFunctionPointerForDelegate(askFor));
        Marshal.WriteIntPtr(pointer, 2 * Ptr.Size, Marshal.GetFunctionPointerForDelegate(keep));
        Marshal.WriteIntPtr(pointer, 3 * Ptr.Size, Marshal.GetFunctionPointerForDelegate(release));
        for (int i = 0; i < methods.Length; i++) {
          Marshal.WriteIntPtr(pointer, (4 + i) * Ptr.Size, Marshal.GetFunctionPointerForDelegate(methods[i]));
        }
        lock (all) { all[pointer] = this; }
      }

      protected static Made Find(Ptr self) { lock (all) { return all[self]; } }
    }

    // All handlers have one method with two arguments: a result and what was made, or who calls and what happened.
    public sealed class Handler : Made {
      [UnmanagedFunctionPointer(CallingConvention.StdCall)] private delegate int Invoke(Ptr self, Ptr first, Ptr second);
      private static readonly Invoke invoke = (self, first, second) => {
        Safely(() => ((Handler)Find(self)).action(first, second));
        return 0;
      };
      private readonly System.Action<Ptr, Ptr> action;
      public Handler(string type, System.Action<Ptr, Ptr> action) : base(type) { this.action = action; Build(invoke); }
    }

    public sealed class Options : Made {
      private static readonly GetPointer arguments = (Ptr self, out Ptr value) => { value = Marshal.StringToCoTaskMemUni(((Options)Find(self)).text); return 0; };
      private static readonly GetPointer language = (Ptr self, out Ptr value) => { value = Ptr.Zero; return 0; };
      private static readonly GetPointer version = (Ptr self, out Ptr value) => { value = Marshal.StringToCoTaskMemUni("111.0.1661.34"); return 0; };
      private static readonly GetInt signOn = (Ptr self, out int value) => { value = 0; return 0; };
      private static readonly PutPointer putText = (_, _) => 0;
      private static readonly PutInt putInt = (_, _) => 0;
      private readonly string text;
      public Options(string text) : base("2fde08a8-1e9a-4766-8c05-95a9ceb9d1c5") {
        this.text = text;
        Build(arguments, putText, language, putText, version, putText, signOn, putInt);
      }
    }
  }

  internal sealed class WindowsPlatform : Platform {
    private const uint Balloon = 0x8003;
    private const uint Run = 0x8001;   // a message of this program: there is something in `posted`
    private static readonly System.Collections.Concurrent.ConcurrentQueue<System.Action> posted = new();
    private static readonly Win.Procedure onMessage = OnMessage, onWindow = WindowsSurface.OnMessage;   // Windows keeps pointers to them
    private static readonly object starting = new();
    private static Ptr inbox;          // a window that nobody sees, for messages to the UI thread
    private static string trouble;
    private static int firstThread;
    private readonly System.Threading.AutoResetEvent quit = new(false);

    public static void Remember(byte[] icon) {
      if (picture == Ptr.Zero && icon.Length > 0) { picture = Win.CreateIconFromResourceEx(icon, icon.Length, 1, 0x00030000, 32, 32, 0); }
    }

    public override string Origin => "https://app.localhost";   // WebView2 has no other scheme that pages can store things under

    private static Ptr OnMessage(Ptr window, uint message, Ptr w, Ptr l) {
      if (message == Balloon && (uint)(long)l is 0x403 or 0x404 or 0x405) { Com.Safely(ForgetBalloon); return Ptr.Zero; }   // gone, or clicked
      if (message != Run) { return Win.DefWindowProcW(window, message, w, l); }
      if (posted.TryDequeue(out var action)) { Com.Safely(action); }
      return Ptr.Zero;
    }

    public override void Post(System.Action action) {
      posted.Enqueue(action);
      Win.PostMessageW(inbox, Run, Ptr.Zero, Ptr.Zero);
    }

    // WebView2 wants a thread with an apartment of its own, which the first one of a .NET program does not have.
    public override void Start(Settings first) {
      lock (starting) {
        int here = System.Environment.CurrentManagedThreadId;
        if (inbox != Ptr.Zero) {   // as on the other systems; also when a handler opens a window after the first one was closed
          if (here != firstThread) { throw new Trouble(false, "all windows have to be opened by the thread that opened the first one"); }
          return;
        }
        firstThread = here;
        if (WindowsSurface.Library() == null) {
          throw new Trouble(true, "the WebView2 runtime is not installed. Windows 11 has it; for others: https://developer.microsoft.com/microsoft-edge/webview2/");
        }
        var isReady = new System.Threading.ManualResetEvent(false);
        var thread = new System.Threading.Thread(() => {
          try { Prepare(); } catch (System.Exception e) { trouble = e.Message; }
          isReady.Set();
          while (trouble == null && Win.GetMessageW(out var message, Ptr.Zero, 0, 0) > 0) {
            Win.TranslateMessage(ref message);
            Win.DispatchMessageW(ref message);
          }
        }, 16 * 1024 * 1024) { IsBackground = true };
#pragma warning disable CA1416
        thread.SetApartmentState(System.Threading.ApartmentState.STA);
#pragma warning restore CA1416
        thread.Start();
        isReady.WaitOne();
        if (trouble != null) { throw new Trouble(false, trouble); }
      }
    }

    private static void Prepare() {
      Win.OleInitialize(Ptr.Zero);
      Win.SetProcessDpiAwarenessContext((Ptr)(-4));   // sharp on each monitor
      Register("PlusInbox", onMessage);
      Register(WindowsSurface.ClassName, onWindow);
      inbox = Win.CreateWindowExW(0, "PlusInbox", "", 0, 0, 0, 0, 0, (Ptr)(-3), Ptr.Zero, Win.GetModuleHandleW(Ptr.Zero), Ptr.Zero);
      if (inbox == Ptr.Zero) { throw new System.ComponentModel.Win32Exception(); }
    }

    private static void Register(string name, Win.Procedure procedure) {
      var made = new Win.Class {
        size = Marshal.SizeOf<Win.Class>(), procedure = Marshal.GetFunctionPointerForDelegate(procedure), instance = Win.GetModuleHandleW(Ptr.Zero),
        cursor = Win.LoadCursorW(Ptr.Zero, (Ptr)32512), background = (Ptr)6, name = Marshal.StringToHGlobalUni(name)
      };
      if (Win.RegisterClassExW(ref made) == 0) { throw new System.ComponentModel.Win32Exception(); }
    }

    public override void Loop(System.Action open) {
      System.Runtime.ExceptionServices.ExceptionDispatchInfo wrong = null;
      Post(() => {
        try { open(); } catch (System.Exception e) { wrong = System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(e); quit.Set(); }
      });
      quit.WaitOne();
      ForgetBalloon();
      WindowsSurface.Forget();
      wrong?.Throw();
    }

    public override void Quit() { quit.Set(); }
    public override ISurface Open(Settings settings, IOwner owner) { return new WindowsSurface(settings, owner); }

    private static readonly object balloon = new();
    private static bool hasBalloon;
    private static Ptr picture;     // the icon of the first window

    private static Win.Tray Prepared() { return new Win.Tray { size = Marshal.SizeOf<Win.Tray>(), window = inbox, id = 1, tip = "", text = "", title = "" }; }

    private static void ForgetBalloon() {
      lock (balloon) {
        if (!hasBalloon) { return; }
        hasBalloon = false;
        var it = Prepared();
        Win.Shell_NotifyIconW(2, ref it);
      }
    }

    private static string Cut(string text, int most) { return text.Length <= most ? text : text.Substring(0, most - 1) + "\u2026"; }

    // A program without an installer has no toasts of its own, but Windows shows the balloon of an icon as one. The icon is there as long as that is.
    public override string Notify(string title, string text, string program) {
      lock (balloon) {
        var it = Prepared();
        it.flags = 1 | 2 | 4 | 0x10;
        it.message = Balloon;
        it.icon = picture != Ptr.Zero ? picture : Win.LoadIconW(Ptr.Zero, (Ptr)32512);
        it.tip = Cut(program, 127);
        it.title = Cut(title, 63);
        it.text = Cut(text == "" ? " " : text, 255);   // nothing is shown without a text
        if (Win.Shell_NotifyIconW(hasBalloon ? 1u : 0u, ref it) == 0) { return "Windows shows no notifications here: there is no taskbar"; }
        hasBalloon = true;
        return "";
      }
    }

    // The caller has checked that it is an address for a browser or a mail program.
    public override bool OpenInBrowser(string url) {
      using var process = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(url) { UseShellExecute = true });
      return true;
    }
  }

  internal sealed class WindowsSurface : ISurface {
    public const string ClassName = "PlusWindow";
    private const uint Overlapped = 0x00CF0000, SizeBox = 0x00040000, MaximizeBox = 0x00010000, Popup = 0x80000000, Visible = 0x10000000;

    // One set of processes for each folder with data, with the arguments of the first window that uses it.
    private sealed class World {
      public Ptr environment;
      public List<System.Action<Ptr>> waiting = new();   // null when it is there
    }

    private static readonly Dictionary<Ptr, WindowsSurface> byWindow = new();
    private static readonly Dictionary<string, World> worlds = new();
    private static string temporary;     // the folder of pages that keep nothing
    private static Ptr library;

    private readonly Settings settings;
    private readonly IOwner owner;
    private readonly Ptr window;
    private Ptr controller, view, environment;
    private List<System.Action> waiting = new();         // scripts and addresses for when the view is there; then null
    private bool isGone;
    private bool isClosing;                       // as soon as its dialogs are gone
    private readonly List<Ptr> dialogs = new();   // those that are open
    private System.Threading.Timer retry;
    private string problem;
    private Win.Placement before;                        // of a window that fills the screen now
    private uint styleBefore;
    private Ptr menu, trayMenu;
    private bool hasTray;
    private Win.Tray tray;
    private static readonly uint taskbarCreated = Win.RegisterWindowMessageW("TaskbarCreated");
    private const uint Tray = 0x8002;

    // ---- the runtime

    // The DLL of the newest runtime that is installed for all or for this user, or null.
    public static string Library() {
      const string Name = "{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}";
      var kind = RuntimeInformation.ProcessArchitecture switch { Architecture.Arm64 => "arm64", Architecture.X86 => "x86", _ => "x64" };
#pragma warning disable CA1416
      foreach (var hive in new[] { Microsoft.Win32.RegistryHive.LocalMachine, Microsoft.Win32.RegistryHive.CurrentUser }) {
        using var root = Microsoft.Win32.RegistryKey.OpenBaseKey(hive, Microsoft.Win32.RegistryView.Registry32);
        using var state = root.OpenSubKey("Software\\Microsoft\\EdgeUpdate\\ClientState\\" + Name);
        using var client = root.OpenSubKey("Software\\Microsoft\\EdgeUpdate\\Clients\\" + Name);
        var folders = new List<string>();
        if (state?.GetValue("EBWebView") is string folder) { folders.Add(folder); }
        if (client?.GetValue("location") is string location && client.GetValue("pv") is string version) { folders.Add(System.IO.Path.Combine(location, version)); }
        foreach (var each in folders) {
          var path = System.IO.Path.Combine(each, "EBWebView", kind, "EmbeddedBrowserWebView.dll");
          if (System.IO.File.Exists(path)) { return path; }
        }
      }
#pragma warning restore CA1416
      return null;
    }

    private const string Prefix = "plus-webview-";

    private static string Temporary() {
      if (temporary != null) { return temporary; }
      foreach (var old in System.IO.Directory.GetDirectories(System.IO.Path.GetTempPath(), Prefix + "*")) {
        try {
          if (int.TryParse(System.IO.Path.GetFileName(old).Substring(Prefix.Length).Split('-')[0], out int id)) { using var process = System.Diagnostics.Process.GetProcessById(id); }
        } catch (System.ArgumentException) {   // its program has ended
          try { System.IO.Directory.Delete(old, true); } catch (System.Exception) { }
        }
      }
      return temporary = System.IO.Directory.CreateTempSubdirectory(Prefix + System.Environment.ProcessId + "-").FullName;
    }

    // After the last window: its processes need a moment to end. What stays is removed by the next program.
    public static void Forget() {
      if (temporary == null) { return; }
      var isLeft = new System.Threading.ManualResetEvent(false);
      Platform.Here.Post(() => {   // a window that comes later gets a new folder, and processes of its own
        try { if (worlds.Remove("", out var world) && world.waiting == null) { Com.Release(world.environment); } } finally { isLeft.Set(); }
      });
      isLeft.WaitOne();
      for (int i = 0; temporary != null && i < 20 && System.IO.Directory.Exists(temporary); i++) {
        try { System.IO.Directory.Delete(temporary, true); } catch (System.Exception) { System.Threading.Thread.Sleep(50); }
      }
      temporary = null;
    }

    private void Find(System.Action<Ptr> found) {
      if (worlds.TryGetValue(settings.data, out var world)) {
        if (world.waiting == null) { found(world.environment); } else { world.waiting.Add(found); }
        return;
      }
      world = new World();
      world.waiting.Add(found);
      worlds[settings.data] = world;
      if (library == Ptr.Zero) { library = NativeLibrary.Load(Library()); }
      var create = Marshal.GetDelegateForFunctionPointer<Com.Create>(NativeLibrary.GetExport(library, "CreateWebViewEnvironmentWithOptionsInternal"));
      var options = new Com.Options(settings.gpu == Gpu.Never ? "--disable-gpu" : settings.gpu == Gpu.Always ? "--ignore-gpu-blocklist" : "");
      var handler = new Com.Handler("4e8a3389-c9d8-4bd2-b6b5-124fee6cc14d", (result, made) => {
        if (made != Ptr.Zero) { Com.Keep(made); }
        world.environment = made;
        var todo = world.waiting;
        world.waiting = null;
        if (made == Ptr.Zero) { if (worlds.TryGetValue(settings.data, out var newest) && newest == world) { worlds.Remove(settings.data); } Platform.Log("Plus.Desktop: WebView2 does not start: " + Name(result)); }
        foreach (var each in todo) { each(made); }
      });
      int answer = create(true, 0, settings.data == "" ? Temporary() : System.IO.Path.Combine(Platform.DataFolder(settings.data), "webview"), options.pointer, handler.pointer);
      Com.Release(options.pointer);
      Com.Release(handler.pointer);
      if (answer < 0) { worlds.Remove(settings.data); Com.Check(answer); }
    }

    private static string Name(Ptr result) { return "0x" + ((uint)(long)result).ToString("x8"); }

    // ---- the window

    public WindowsSurface(Settings settings, IOwner owner) {
      this.settings = settings;
      this.owner = owner;
      window = Win.CreateWindowExW(0, ClassName, settings.title, settings.resizable ? Overlapped : Overlapped & ~(SizeBox | MaximizeBox),
        unchecked((int)0x80000000), unchecked((int)0x80000000), settings.width, settings.height, Ptr.Zero, Ptr.Zero, Win.GetModuleHandleW(Ptr.Zero), Ptr.Zero);
      if (window == Ptr.Zero) { throw new Trouble(false, new System.ComponentModel.Win32Exception().Message); }
      byWindow[window] = this;
      try {
        if (settings.menu.Length > 0) {
          menu = Win.CreateMenu();
          Fill(menu, settings.menu, 0, 0);
          Win.SetMenu(window, menu);
        }
        var work = Monitor().work;
        uint dpi = Win.GetDpiForWindow(window);
        if (dpi > 0) { settings.fit((int)((work.right - work.left) * 96L / dpi), (int)((work.bottom - work.top) * 96L / dpi)); }
        Place(settings.width, settings.height, true);
        SetIcon(settings.picture);
        WindowsPlatform.Remember(settings.picture);
        if (settings.sign != null) { AddTray(settings.sign); }
        Win.ShowWindow(window, settings.shape == Shape.Maximized ? 3 : 5);
        if (settings.shape == Shape.Fullscreen) { Reshape(Shape.Fullscreen); }
        Win.UpdateWindow(window);
        Find(found => {
          if (isGone) { return; }
          if (found == Ptr.Zero) { Fail("WebView2 does not start"); return; }
          environment = found;
          var handler = new Com.Handler("6c4819f3-c9b7-4260-8127-c9f5bde7f68c", (result, made) => {
            if (made != Ptr.Zero && isGone) { Com.Do(made, 24); return; }
            if (isGone) { return; }
            if (made == Ptr.Zero) { Fail("WebView2 does not start: " + Name(result)); return; }
            Com.Keep(made);
            controller = made;
            try { Prepare(); } catch (System.Exception e) { Fail("WebView2 does not start: " + e.Message); }
          });
          int answer = Marshal.GetDelegateForFunctionPointer<Com.MakeController>(Com.Slot(found, 3))(found, window, handler.pointer);
          Com.Release(handler.pointer);
          if (answer < 0) { Fail("WebView2 does not start: " + Name(answer)); }
        });
      } catch (System.Exception) {
        isGone = true;
        byWindow.Remove(window);
        Win.DestroyWindow(window);
        throw;
      }
    }

    private void Fail(string why) {
      problem = why;
      Platform.Here.Post(Close);
    }

    private static int Scale(int n, uint dpi) { return (int)((long)n * dpi / 96); }

    // `width` and `height` are those of the page.
    private (int width, int height) Outer(int width, int height) {
      uint dpi = Win.GetDpiForWindow(window);
      var rect = new Win.Rect { right = Scale(width, dpi), bottom = Scale(height, dpi) };
      Win.AdjustWindowRectExForDpi(ref rect, (uint)(long)Win.GetWindowLongPtrW(window, -16), menu != Ptr.Zero && styleBefore == 0 ? 1 : 0, 0, dpi);
      return (rect.right - rect.left, rect.bottom - rect.top);
    }

    private Win.MonitorInfo Monitor() {
      var info = new Win.MonitorInfo { size = Marshal.SizeOf<Win.MonitorInfo>() };
      Win.GetMonitorInfoW(Win.MonitorFromWindow(window, 2), ref info);
      return info;
    }

    private void Place(int width, int height, bool inTheMiddle) {
      var (w, h) = Outer(width, height);
      var work = Monitor().work;
      Win.SetWindowPos(window, Ptr.Zero, work.left + System.Math.Max(0, (work.right - work.left - w) / 2),
        work.top + System.Math.Max(0, (work.bottom - work.top - h) / 2), w, h, inTheMiddle ? 0x14u : 0x16u);   // not in front, not active
    }

    private void SetIcon(byte[] picture) {
      if (picture.Length == 0) { return; }
      for (int which = 0; which < 2; which++) {   // small, large
        int size = which == 0 ? 16 : 32;
        size = Scale(size, Win.GetDpiForWindow(window));
        var icon = Win.CreateIconFromResourceEx(picture, picture.Length, 1, 0x00030000, size, size, 0);
        if (icon != Ptr.Zero) { Win.SendMessageW(window, 0x80, (Ptr)which, icon); }
      }
    }

    public static Ptr OnMessage(Ptr window, uint message, Ptr w, Ptr l) {
      Ptr answer = Ptr.Zero;
      bool isDone = false;
      if (byWindow.TryGetValue(window, out var it)) { Com.Safely(() => isDone = it.Answer(message, w, l)); }
      return isDone ? answer : Win.DefWindowProcW(window, message, w, l);
    }

    // ---- menus

    private void Fill(Ptr menu, Entry[] all, int start, int depth) {
      foreach (int i in Entry.At(all, start, depth)) {
        var entry = all[i];
        var title = entry.title.Replace("&", "&&").Replace('\t', ' ');
        if (entry.kind == Kind.Line) { Win.AppendMenuW(menu, 0x800, Ptr.Zero, null); continue; }
        if (entry.kind == Kind.Submenu) {
          var inside = Win.CreatePopupMenu();
          Fill(inside, all, i + 1, depth + 1);
          Win.AppendMenuW(menu, 0x10, inside, title);
          continue;
        }
        if (entry.kind == Kind.Command) { entry.key = KeyOf(entry.command); }
        var key = entry.key == null || menu == trayMenu ? "" :
          "\t" + (entry.key.ctrl ? "Ctrl+" : "") + (entry.key.shift ? "Shift+" : "") + (entry.key.alt ? "Alt+" : "") + entry.key.name;
        Win.AppendMenuW(menu, (entry.enabled ? 0u : 1u) | (entry.isTicked == true ? 8u : 0u), (Ptr)(entry.id + 1), title + key);
      }
    }

    private static Key KeyOf(Command command) {
      return command switch {
        Command.Undo => new Key { ctrl = true, name = "Z" }, Command.Redo => new Key { ctrl = true, name = "Y" }, Command.Cut => new Key { ctrl = true, name = "X" },
        Command.Copy => new Key { ctrl = true, name = "C" }, Command.Paste => new Key { ctrl = true, name = "V" }, Command.SelectAll => new Key { ctrl = true, name = "A" },
        Command.FullScreen => new Key { name = "F11" }, _ => null
      };
    }

    private void Choose(int id) {
      foreach (var all in new[] { settings.menu, settings.sign?.menu }) {
        foreach (var entry in all ?? System.Array.Empty<Entry>()) {
          if (entry.id != id || !entry.enabled) { continue; }
          if (entry.kind == Kind.Command) { Do(entry.command); } else { owner.Chosen(id); }
        }
      }
    }

    private void Do(Command command) {
      switch (command) {
        case Command.Quit: owner.Wanted(true); break;
        case Command.Minimize: Minimize(); break;
        case Command.FullScreen: Reshape(styleBefore != 0 ? Shape.Normal : Shape.Fullscreen); break;
        default:   // as if the keys for it had been pressed, in the page
          var name = command.ToString();
          When(() => Com.Check(Marshal.GetDelegateForFunctionPointer<Com.CallTools>(Com.Slot(view, 36))(view, "Input.dispatchKeyEvent",
            "{\"type\":\"rawKeyDown\",\"commands\":[\"" + char.ToLowerInvariant(name[0]) + name.Substring(1) + "\"]}", Ptr.Zero)));
          break;
      }
    }

    private static int CodeOf(string name) {
      if (name.Length == 1) { return char.IsAsciiLetterOrDigit(name[0]) ? name[0] : Win.VkKeyScanW(name[0]) & 0xff; }
      if (name[0] == 'F') { return 0x6f + int.Parse(name.Substring(1), System.Globalization.CultureInfo.InvariantCulture); }
      return name switch {
        "Enter" => 0x0d, "Escape" => 0x1b, "Delete" => 0x2e, "Backspace" => 0x08, "Tab" => 0x09, "Space" => 0x20, "Left" => 0x25, "Up" => 0x26, "Right" => 0x27,
        "Down" => 0x28, "Home" => 0x24, "End" => 0x23, "PageUp" => 0x21, "PageDown" => 0x22, _ => 0x2d
      };
    }

    // Is there an item for this key? The page has the focus, and WebView2 tells us about the keys before the page.
    private bool Press(int code) {
      bool ctrl = Win.GetKeyState(0x11) < 0, shift = Win.GetKeyState(0x10) < 0, alt = Win.GetKeyState(0x12) < 0;
      foreach (var entry in settings.menu) {
        if (entry.key == null || (entry.kind == Kind.Command && entry.command <= Command.SelectAll)) { continue; }   // the page has these already
        if (entry.key.ctrl != ctrl || entry.key.shift != shift || entry.key.alt != alt || CodeOf(entry.key.name) != code) { continue; }
        Platform.Here.Post(() => { if (!isGone) { Choose(entry.id); } });
        return true;
      }
      return false;
    }

    public void Mark(string name, bool enabled, bool ticked) {
      foreach (var (all, where) in new[] { (settings.menu, menu), (settings.sign?.menu, trayMenu) }) {
        foreach (var entry in all ?? System.Array.Empty<Entry>()) {
          if (entry.name != name) { continue; }
          entry.enabled = enabled;
          Win.EnableMenuItem(where, (uint)entry.id + 1, enabled ? 0u : 1u);
          if (entry.isTicked != null) { Win.CheckMenuItem(where, (uint)entry.id + 1, ticked ? 8u : 0u); }
        }
      }
      if (menu != Ptr.Zero) { Win.DrawMenuBar(window); }
    }

    private void AddTray(Sign sign) {
      trayMenu = Win.CreatePopupMenu();
      Fill(trayMenu, sign.menu, 0, 0);
      int size = Scale(16, Win.GetDpiForWindow(window));
      var icon = Win.CreateIconFromResourceEx(sign.icon, sign.icon.Length, 1, 0x00030000, size, size, 0);
      tray = new Win.Tray {
        size = Marshal.SizeOf<Win.Tray>(), window = window, id = 1, flags = 1 | 2 | 4, message = Tray, title = "", text = "",
        icon = icon != Ptr.Zero ? icon : Win.LoadIconW(Ptr.Zero, (Ptr)32512), tip = sign.tooltip.Length > 127 ? sign.tooltip.Substring(0, 127) : sign.tooltip
      };
      hasTray = Win.Shell_NotifyIconW(0, ref tray) != 0;
      if (!hasTray) { Platform.Log("Plus.Desktop: there is no taskbar for an icon"); }
    }

    private bool Answer(uint message, Ptr w, Ptr l) {
      if (message == taskbarCreated && settings.sign != null) {   // the taskbar was started again, and has forgotten us
        hasTray = Win.Shell_NotifyIconW(0, ref tray) != 0;
        return true;
      }
      switch (message) {
        case Tray:
          if ((int)l == 0x202 || ((int)l == 0x205 && settings.sign.menu.Length == 0)) {   // the left button; the right one opens the menu
            owner.Chosen(settings.sign.clicked);
          } else if ((int)l == 0x205) {
            Win.SetForegroundWindow(window);   // or it would stay open
            Win.GetCursorPos(out var point);
            Win.TrackPopupMenu(trayMenu, 2, point.x, point.y, 0, window, Ptr.Zero);
            Win.PostMessageW(window, 0, Ptr.Zero, Ptr.Zero);
          }
          return true;
        case 0x10:      // WM_CLOSE: the user closes it
          Platform.Here.Post(() => { if (!isGone) { owner.Wanted(false); } });
          return true;
        case 0x111:     // WM_COMMAND
          if (l != Ptr.Zero) { return false; }
          Platform.Here.Post(() => { if (!isGone) { Choose(((int)w & 0xffff) - 1); } });
          return true;
        case 0x02:      // WM_DESTROY
          if (isGone) { return true; }
          isGone = true;
          byWindow.Remove(window);
          if (controller != Ptr.Zero) { Com.Do(controller, 24); Com.Release(view); Com.Release(controller); }
          controller = view = Ptr.Zero;
          if (hasTray) { Win.Shell_NotifyIconW(2, ref tray); }
          if (tray.icon != Ptr.Zero) { Win.DestroyIcon(tray.icon); }
          if (trayMenu != Ptr.Zero) { Win.DestroyMenu(trayMenu); }
          if (menu != Ptr.Zero && styleBefore != 0) { Win.DestroyMenu(menu); }   // Windows does it for one that is shown
          owner.Closed(problem);
          return true;
        case 0x05:      // WM_SIZE
          Fit();
          return true;
        case 0x07:      // WM_SETFOCUS
          if (controller != Ptr.Zero) { Com.Put(controller, 12, 0); }
          return true;
        case 0x24: {    // WM_GETMINMAXINFO: five points, the fourth is the smallest size
          var (width, height) = Outer(settings.minWidth, settings.minHeight);
          Marshal.WriteInt32(l, 24, width);
          Marshal.WriteInt32(l, 28, height);
          return true;
        }
        case 0x02E0: {  // WM_DPICHANGED: another monitor, with the place that Windows would like
          var rect = Marshal.PtrToStructure<Win.Rect>(l);
          Win.SetWindowPos(window, Ptr.Zero, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top, 0x14);
          return true;
        }
        default: return false;
      }
    }

    private void Fit() {
      if (controller == Ptr.Zero) { return; }
      bool isShown = Win.IsIconic(window) == 0;
      Com.Put(controller, 4, isShown ? 1 : 0);
      Win.GetClientRect(window, out var rect);
      if (isShown) { Com.Check(Marshal.GetDelegateForFunctionPointer<Com.PutRect>(Com.Slot(controller, 6))(controller, rect)); }
    }

    // ---- the view

    private void Prepare() {
      view = Com.Get(controller, 25);
      Fit();
      var web = Com.Get(view, 3);
      Com.Put(web, 10, 0);                              // no status bar
      Com.Put(web, 12, settings.devTools ? 1 : 0);
      Com.Release(web);

      Com.On(controller, 19, "b29c7e28-fa79-41a8-8e44-65811c76dcb2", it => {   // a key that means something to a window
        if (Com.Number(it, 3) is 0 or 2 && Press(Com.Number(it, 4))) { Com.Put(it, 8, 1); }
      });
      Com.On(view, 7, "9adbe429-f36d-432b-9ddc-f8881fbd76e3", it => {    // the page goes somewhere
        var url = Com.Text(it, 3);
        if (owner.MayGo(url, Com.Number(it, 4) != 0)) { going = WithoutPlace(url); } else { Com.Put(it, 8, 1); }
      });
      Com.On(view, 17, "9adbe429-f36d-432b-9ddc-f8881fbd76e3", it => {   // a frame does: no reason to open the browser
        if (!owner.MayGo(Com.Text(it, 3), false)) { Com.Put(it, 8, 1); }
      });
      Com.On(view, 44, "d4c185fe-c81c-4989-97af-2d3fa7ab5651", it => {   // a new window: there is one
        Com.Put(it, 6, 1);
        bool byUser = Com.Number(it, 8) != 0;
        var url = Com.Text(it, 3);
        if (owner.MayGo(url, byUser) && byUser) { Load(url); }
      });
      Com.On(view, 15, "d33a35bf-1c49-4f98-93ab-006e0533fe1c", _ => { going = null; owner.Loaded(); });
      Com.On(view, 34, "57213f19-00e6-49fa-8e07-898ea01ecbd2", it => {
        if (Marshal.GetDelegateForFunctionPointer<Com.GetPointer>(Com.Slot(it, 5))(it, out var text) >= 0) { owner.Said(Com.Take(text)); }
      });
      Com.On(view, 59, "5c19e9e0-092f-486b-affa-ca8231913039", _ => Platform.Here.Post(Close));   // window.close()
      Com.On(view, 25, "79e0aea4-990b-42d9-aa1d-0fcc2e5bc7f1", it => {
        if (Com.Number(it, 3) is 0 or 1) { Fail("the web view ended unexpectedly"); }   // the browser, or the page; the others come back
      });

      // <a download>, and links to what no page can show: the user chooses where the file goes.
      var loader = Com.As(view, new System.Guid("20d02d59-6df2-42dc-bd06-f98a694b1302"));
      if (loader != Ptr.Zero) {
        try { Com.On(loader, 75, "efedc989-c396-41ca-83f7-07f845a55724", Save); } finally { Com.Release(loader); }
      }

      // Also for shared workers and service workers, where the runtime can do that: 1.0.2903 and later. But that is also for frames of
      // other sites, and WebView2 does not say who asks, so not when there can be some.
      var pattern = Platform.Here.Origin + "/*";
      var newer = settings.hasStrangers ? Ptr.Zero : Com.As(view, new System.Guid("db75dfc7-a857-4632-a398-6969dde26c0a"));
      if (newer != Ptr.Zero) {
        Com.Check(Marshal.GetDelegateForFunctionPointer<Com.FilterKinds>(Com.Slot(newer, 123))(newer, pattern, 0, 0xffffffff));
        Com.Release(newer);
      } else {
        Com.Check(Marshal.GetDelegateForFunctionPointer<Com.Filter>(Com.Slot(view, 57))(view, pattern, 0));
      }
      Com.On(view, 55, "ab00b74c-15f1-4646-80e8-e76341d25d71", Answer);

      var handler = new Com.Handler("b99369f3-9b11-47b5-bc6f-8e7895fcea17", (_, _) => {
        if (isGone) { return; }
        Load(settings.url);
        var todo = waiting;
        waiting = null;
        foreach (var each in todo) { each(); }
        Com.Put(controller, 12, 0);
      });
      int answer = Marshal.GetDelegateForFunctionPointer<Com.Script>(Com.Slot(view, 27))(view, settings.start, handler.pointer);
      Com.Release(handler.pointer);
      Com.Check(answer);
    }

    private void Save(Ptr arguments) {
      Com.Put(arguments, 9, 1);   // nothing else is shown
      var name = System.IO.Path.GetFileName(Com.Text(arguments, 6));
      var deferral = Com.Get(arguments, 10);
      Com.Keep(arguments);
      Platform.Here.Post(() => {   // a dialog handles messages, which WebView2 does not like in the middle of an event
        try {
          string path = null;
          if (!isGone) { Choose(new Dialog { what = Choice.NewFile, title = "", folder = "", name = name, done = paths => path = paths is { Length: > 0 } ? paths[0] : null }); }
          if (isGone) { return; }
          if (path == null) { Com.Put(arguments, 5, 1); } else { Com.Put(arguments, 7, path); }
          Com.Do(deferral, 3);
        } finally { Com.Release(deferral); Com.Release(arguments); }
      });
    }

    // ---- requests of the page

    private string going;   // the address that the window is on its way to, or null

    private static string WithoutPlace(string url) { return url.Split('#')[0]; }

    // WebView2 does not say who asks: the page of the window, or a frame of another site in it. So a request has to say that it is from here, as
    // those of our pages do (see WithReferrer), or be the one for the page that the window goes to. No page can write these headers itself.
    // A page of another site that fills the window can come here by a link, as from any other page, and nothing else.
    private bool IsForStranger(Request request, int context) {
      if (!settings.hasStrangers) { return false; }
      if (context == 1 && going != null && WithoutPlace(request.url) == going) {
        going = null;
      } else if (!request.headers.Exists(header => (header.Key.ToLowerInvariant() is "origin" or "referer")
                                                    && (header.Value + "/").StartsWith(Platform.Here.Origin + "/", System.StringComparison.Ordinal))) {
        return true;
      } else {
        context = 0;
      }
      var page = Com.Text(view, 4);
      bool isOwn = page == "" || page.StartsWith("about:", System.StringComparison.Ordinal) || page.StartsWith(Platform.Here.Origin + "/", System.StringComparison.Ordinal);
      return !isOwn && (context != 1 || request.verb != "GET");
    }

    private void Answer(Ptr arguments) {
      var request = Com.Get(arguments, 3);
      var read = new Request { verb = Com.Text(request, 5), url = Com.Text(request, 3) };
      var headers = Com.Get(request, 9);
      var iterator = Com.Get(headers, 8);
      while (Com.Number(iterator, 4) != 0) {
        Com.Check(Marshal.GetDelegateForFunctionPointer<Com.GetPair>(Com.Slot(iterator, 3))(iterator, out var name, out var value));
        read.headers.Add(new(Com.Take(name), Com.Take(value)));
        Com.Number(iterator, 5);
      }
      Com.Release(iterator);
      Com.Release(headers);
      if (IsForStranger(read, Com.Number(arguments, 7)) || !owner.MayAsk(read)) {
        Com.Release(request);
        Platform.Refused(read);
        Finish(arguments, new Answer { status = 403 });
        return;
      }
      var body = Com.Get(request, 7);
      if (body != Ptr.Zero) { read.body = Read(body); Com.Release(body); }
      Com.Release(request);

      var deferral = Com.Get(arguments, 6);
      Com.Keep(arguments);
      owner.Ask(read, answer => Platform.Here.Post(() => {
        try {
          if (isGone) { return; }
          try {
            Finish(arguments, answer);
          } catch (System.Exception e) {   // a header that WebView2 does not take
            Platform.Log("Plus.Desktop: an answer cannot be sent, so it is 500: " + e.Message);
            Finish(arguments, new Answer { status = 500 });
          } finally { Com.Do(deferral, 3); }
        } finally { Com.Release(deferral); Com.Release(arguments); }
      }));
    }

    private static byte[] Read(Ptr stream) {
      var read = Marshal.GetDelegateForFunctionPointer<Com.Read>(Com.Slot(stream, 3));
      var all = new System.IO.MemoryStream();
      var buffer = new byte[65536];
      while (read(stream, buffer, buffer.Length, out int count) >= 0 && count > 0) { all.Write(buffer, 0, count); }
      return all.ToArray();
    }

    private void Finish(Ptr arguments, Answer answer) {
      var stream = answer.body.Length == 0 ? Ptr.Zero : Win.SHCreateMemStream(answer.body, (uint)answer.body.Length);
      var headers = new System.Text.StringBuilder();
      foreach (var header in answer.headers) { headers.Append(header.Key).Append(": ").Append(header.Value).Append("\r\n"); }
      try {
        Com.Check(Marshal.GetDelegateForFunctionPointer<Com.MakeResponse>(Com.Slot(environment, 4))(
          environment, stream, answer.status, Reason(answer.status), headers.ToString(), out var response));
        try { Com.Put(arguments, 5, response); } finally { Com.Release(response); }
      } finally { Com.Release(stream); }
    }

    private static string Reason(int status) { return status == 200 ? "OK" : ((System.Net.HttpStatusCode)status).ToString(); }

    // ---- what the program wants

    // Windows does not always survive that a window goes while its dialog is there: the dialog goes first, and Choose closes the window then.
    public void Close() {
      if (isGone) { return; }
      if (dialogs.Count == 0) { Win.DestroyWindow(window); return; }
      isClosing = true;
      // This presses "Cancel", also in what a dialog asks itself, until it is gone: it can be on its way still. Its own method to close it does
      // nothing then, and says that all is well.
      var asWindow = Com.As(dialogs[dialogs.Count - 1], new System.Guid("00000114-0000-0000-c000-000000000046"));
      if (asWindow != Ptr.Zero) {
        if (Marshal.GetDelegateForFunctionPointer<Com.GetPointer>(Com.Slot(asWindow, 3))(asWindow, out var shown) >= 0 && shown != Ptr.Zero) {
          Win.PostMessageW(Win.GetLastActivePopup(shown), 0x111, 2, Ptr.Zero);
        }
        Com.Release(asWindow);
      }
      if (retry == null) { retry = new System.Threading.Timer(_ => Platform.Here.Post(Close)); }
      retry.Change(100, System.Threading.Timeout.Infinite);
    }

    public void SetTitle(string title) { Win.SetWindowTextW(window, title); }
    public void Minimize() { Win.ShowWindow(window, 6); }

    public void Resize(int width, int height) {
      var (w, h) = Outer(width, height);
      Win.SetWindowPos(window, Ptr.Zero, 0, 0, w, h, 0x16);
    }

    public void Hide() { Win.ShowWindow(window, 0); }
    public bool HasSign => hasTray;

    public void Focus() {
      Win.ShowWindow(window, Win.IsIconic(window) != 0 ? 9 : 5);
      Win.SetForegroundWindow(window);
    }

    public void Reshape(Shape shape) {
      if (shape == Shape.Fullscreen) {
        if (styleBefore != 0) { return; }
        before = new Win.Placement { size = Marshal.SizeOf<Win.Placement>() };
        Win.GetWindowPlacement(window, ref before);
        styleBefore = (uint)(long)Win.GetWindowLongPtrW(window, -16);
        Win.SetMenu(window, Ptr.Zero);
        Win.SetWindowLongPtrW(window, -16, unchecked((Ptr)(long)(Popup | Visible)));
        var all = Monitor().all;
        Win.SetWindowPos(window, Ptr.Zero, all.left, all.top, all.right - all.left, all.bottom - all.top, 0x24);   // with the new frame
        return;
      }
      if (styleBefore != 0) {
        Win.SetWindowLongPtrW(window, -16, (Ptr)(long)styleBefore);
        styleBefore = 0;
        if (menu != Ptr.Zero) { Win.SetMenu(window, menu); }
        Win.SetWindowPlacement(window, ref before);
        Win.SetWindowPos(window, Ptr.Zero, 0, 0, 0, 0, 0x27);
      }
      Win.ShowWindow(window, shape == Shape.Maximized ? 3 : 9);
    }

    private void When(System.Action action) { if (waiting != null) { waiting.Add(action); } else { action(); } }
    public void Load(string url) { if (view != Ptr.Zero) { Com.Put(view, 5, url); } }

    public void Run(string script) {
      When(() => Com.Check(Marshal.GetDelegateForFunctionPointer<Com.Script>(Com.Slot(view, 29))(view, script, Ptr.Zero)));
    }

    // ---- dialogs. Show returns when the user has chosen; until then it handles messages, for all windows.

    [StructLayout(LayoutKind.Sequential)] private struct FilterText { public Ptr name, pattern; }

    public void Choose(Dialog wanted) {
      bool isNew = wanted.what == Choice.NewFile;
      var type = new System.Guid(isNew ? "c0b4e2f3-ba21-4773-8dba-335ec946eb8b" : "dc1c5a9c-e88a-4dde-a5a1-60f82a20aef7");
      var what = new System.Guid(isNew ? "84bccd23-5fde-4cdb-aea4-af64b83d78ab" : "d57c7288-d4ad-4768-be02-9d969532d960");
      Com.Check(Win.CoCreateInstance(ref type, Ptr.Zero, 1, ref what, out var dialog));
      var memory = new List<Ptr>();
      var paths = new List<string>();
      try {
        Com.Put(dialog, 9, 0x40 | 0x800 | (isNew ? 0x2 : 0x1000) | (wanted.what == Choice.Folder ? 0x20 : 0) | (wanted.what == Choice.Files ? 0x200 : 0));
        Com.Put(dialog, 17, wanted.title == "" ? settings.title : wanted.title);
        if (wanted.name != "") { Com.Put(dialog, 15, wanted.name); }
        if (wanted.folder != "") {
          var item = new System.Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe");
          if (Win.SHCreateItemFromParsingName(System.IO.Path.GetFullPath(wanted.folder), Ptr.Zero, ref item, out var folder) >= 0) {
            Com.Put(dialog, 12, folder);
            Com.Release(folder);
          }
        }
        if (wanted.filters.Count > 0 && wanted.what != Choice.Folder) {
          int size = Marshal.SizeOf<FilterText>();
          var table = Marshal.AllocHGlobal(size * wanted.filters.Count);
          memory.Add(table);
          for (int i = 0; i < wanted.filters.Count; i++) {
            var name = Marshal.StringToHGlobalUni(wanted.filters[i].Key);
            var pattern = Marshal.StringToHGlobalUni(string.Join(";", System.Array.ConvertAll(wanted.filters[i].Value, ending => "*." + ending)));
            memory.Add(name);
            memory.Add(pattern);
            Marshal.WriteIntPtr(table, i * size, name);
            Marshal.WriteIntPtr(table, i * size + Ptr.Size, pattern);
          }
          Com.Check(Marshal.GetDelegateForFunctionPointer<Com.PutFilters>(Com.Slot(dialog, 4))(dialog, wanted.filters.Count, table));
          if (isNew && wanted.filters[0].Value.Length > 0) { Com.Put(dialog, 22, wanted.filters[0].Value[0]); }   // for a name without one
        }
        dialogs.Add(dialog);
        int answer;
        try { answer = Marshal.GetDelegateForFunctionPointer<Com.PutPointer>(Com.Slot(dialog, 3))(dialog, window); } finally { dialogs.Remove(dialog); }
        if (answer >= 0) {
          if (isNew) {
            Add(paths, Com.Get(dialog, 20));
          } else {
            var items = Com.Get(dialog, 27);
            int count = Com.Number(items, 7);
            for (uint i = 0; i < count; i++) {
              Com.Check(Marshal.GetDelegateForFunctionPointer<Com.GetItem>(Com.Slot(items, 8))(items, i, out var item));
              Add(paths, item);
            }
            Com.Release(items);
          }
        } else if (answer != unchecked((int)0x800704c7) && !isClosing && !isGone) {   // not that the user changed their mind
          Com.Check(answer);
        }
      } finally {
        foreach (var each in memory) { Marshal.FreeHGlobal(each); }
        Com.Release(dialog);
        if (isClosing) { Platform.Here.Post(Close); }
      }
      wanted.done(isClosing || isGone ? null : paths.ToArray());   // null: the window is not there any more
    }

    private static void Add(List<string> paths, Ptr item) {
      Com.Check(Marshal.GetDelegateForFunctionPointer<Com.GetKind>(Com.Slot(item, 5))(item, 0x80058000, out var text));
      paths.Add(Com.Take(text));
      Com.Release(item);
    }
  }
}
