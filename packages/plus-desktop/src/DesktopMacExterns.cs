// Plus.Desktop on macOS: AppKit and WKWebView, https://developer.apple.com/documentation/webkit/wkwebview.
//
// Both are for Objective-C. Its runtime is a C library: objc_msgSend calls a method, with the arguments of that method, so there is one
// declaration of it here for each list of arguments. One class is made here, for what AppKit and WebKit call back.
namespace Plus.DesktopNative {
  using System.Collections.Generic;
  using System.Runtime.InteropServices;
  using Ptr = System.IntPtr;

  internal static class Mac {
    [StructLayout(LayoutKind.Sequential)] public struct Size { public double width, height; }
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public double x, y, width, height; }

    private const string Objc = "/usr/lib/libobjc.A.dylib", System_ = "/usr/lib/libSystem.B.dylib";

    [DllImport(Objc)] public static extern Ptr objc_getClass(string name);
    [DllImport(Objc)] public static extern Ptr objc_getProtocol(string name);
    [DllImport(Objc)] private static extern Ptr sel_registerName(string name);
    [DllImport(Objc)] public static extern Ptr objc_allocateClassPair(Ptr parent, string name, nint extra);
    [DllImport(Objc)] public static extern void objc_registerClassPair(Ptr type);
    [DllImport(Objc)] public static extern byte class_addMethod(Ptr type, Ptr name, Ptr function, string types);
    [DllImport(Objc)] public static extern byte class_respondsToSelector(Ptr type, Ptr name);
    [DllImport(Objc)] public static extern byte class_addProtocol(Ptr type, Ptr protocol);
    [DllImport(Objc)] public static extern Ptr objc_autoreleasePoolPush();
    [DllImport(Objc)] public static extern void objc_autoreleasePoolPop(Ptr pool);
    [DllImport(System_)] public static extern int pthread_main_np();
    [DllImport("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")]
    private static extern double CGEventSourceSecondsSinceLastEventType(int state, uint type);

    // Has somebody just clicked or pressed a key here? WKWebView says "a link" also when a script does that.
    public static bool IsUserThere() {
      if (!Is(Do(Class("NSApplication"), "sharedApplication"), "isActive")) { return false; }
      foreach (uint type in new uint[] { 1, 2, 10, 26 }) {   // the mouse goes down and up, a key goes down, another button goes up
        if (CGEventSourceSecondsSinceLastEventType(0, type) < 2) { return true; }
      }
      return false;
    }
    private const string Core = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation";
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void Work(Ptr data);
    [StructLayout(LayoutKind.Sequential)] public struct SourceContext {
      public nint version;
      public Ptr info, retain, release, describe, equal, hash, schedule, cancel, perform;
    }
    [DllImport(Core)] public static extern Ptr CFRunLoopGetMain();
    [DllImport(Core)] public static extern Ptr CFRunLoopSourceCreate(Ptr allocator, nint order, ref SourceContext context);
    [DllImport(Core)] public static extern void CFRunLoopAddSource(Ptr loop, Ptr source, Ptr mode);
    [DllImport(Core)] public static extern void CFRunLoopSourceSignal(Ptr source);
    [DllImport(Core)] public static extern void CFRunLoopWakeUp(Ptr loop);
    public static Ptr CommonModes() { return Marshal.ReadIntPtr(NativeLibrary.GetExport(NativeLibrary.Load(Core), "kCFRunLoopCommonModes")); }

    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, Ptr a);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, Ptr a, Ptr b);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, Ptr a, Ptr b, Ptr c);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, Ptr a, nint b, Ptr c, Ptr d);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, Ptr a, nint b, byte c);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr Send(Ptr it, Ptr name, byte[] a, nint b);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern byte SendForByte(Ptr it, Ptr name);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern byte SendForByte(Ptr it, Ptr name, Ptr a);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern void SendByte(Ptr it, Ptr name, byte a);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern void SendSize(Ptr it, Ptr name, Size a);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr SendRect(Ptr it, Ptr name, Rect a);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr SendRect(Ptr it, Ptr name, Rect a, Ptr b);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr SendRect(Ptr it, Ptr name, Rect a, nint b, nint c, byte d);
    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr SendEvent(
      Ptr it, Ptr name, nint type, Size place, nint flags, double time, nint window, Ptr context, short kind, nint first, nint second);

    [DllImport(Objc, EntryPoint = "objc_msgSend")] private static extern Ptr SendDouble(Ptr it, Ptr name, double a);

    // Of the screen that the user looks at, without the menu and the dock. visibleFrame is a struct of 32 bytes, which Intel and Apple processors return in two ways; in an NSValue it
    // is the same on both.
    public static (int width, int height) Room() {
      var screen = Do(Class("NSScreen"), "mainScreen");
      if (screen == Ptr.Zero) { return (0, 0); }
      int size = Marshal.SizeOf<Rect>();
      var place = Marshal.AllocHGlobal(size);
      try {
        Do(Do(screen, "valueForKey:", Text("visibleFrame")), "getValue:size:", place, (Ptr)size);
        var area = Marshal.PtrToStructure<Rect>(place);
        return ((int)area.width, (int)area.height);
      } finally { Marshal.FreeHGlobal(place); }
    }

    private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, Ptr> names = new();
    public static Ptr Name(string name) { return names.GetOrAdd(name, sel_registerName); }

    public static Ptr Class(string name) { return objc_getClass(name); }
    public static Ptr New(string name) { return Do(Do(Class(name), "alloc"), "init"); }
    public static Ptr Do(Ptr it, string name) { return Send(it, Name(name)); }
    public static Ptr Do(Ptr it, string name, Ptr a) { return Send(it, Name(name), a); }
    public static Ptr Do(Ptr it, string name, Ptr a, Ptr b) { return Send(it, Name(name), a, b); }
    public static Ptr Do(Ptr it, string name, Ptr a, Ptr b, Ptr c) { return Send(it, Name(name), a, b, c); }
    public static Ptr Do(Ptr it, string name, Ptr a, nint b, Ptr c, Ptr d) { return Send(it, Name(name), a, b, c, d); }
    public static Ptr Do(Ptr it, string name, Ptr a, nint b, bool c) { return Send(it, Name(name), a, b, (byte)(c ? 1 : 0)); }
    public static Ptr Do(Ptr it, string name, Rect a) { return SendRect(it, Name(name), a); }
    public static Ptr Do(Ptr it, string name, Rect a, Ptr b) { return SendRect(it, Name(name), a, b); }
    public static Ptr Do(Ptr it, string name, Rect a, nint b, nint c, bool d) { return SendRect(it, Name(name), a, b, c, (byte)(d ? 1 : 0)); }
    public static void Do(Ptr it, string name, Size a) { SendSize(it, Name(name), a); }
    public static Ptr Do(Ptr it, string name, double a) { return SendDouble(it, Name(name), a); }
    public static void Set(Ptr it, string name, bool yes) { SendByte(it, Name(name), (byte)(yes ? 1 : 0)); }
    public static bool Is(Ptr it, string name) { return SendForByte(it, Name(name)) != 0; }
    public static bool Can(Ptr it, string name) { return SendForByte(it, Name("respondsToSelector:"), Name(name)) != 0; }

    public static Ptr Event() {
      return SendEvent(Class("NSEvent"), Name("otherEventWithType:location:modifierFlags:timestamp:windowNumber:context:subtype:data1:data2:"),
                       15, default, 0, 0, 0, Ptr.Zero, 0, 0, 0);
    }

    // Texts, bytes and lists. They live until the end of the turn of the loop, unless somebody retains them.
    public static Ptr Text(string text) {
      var bytes = System.Text.Encoding.UTF8.GetBytes(text);
      return Do(Do(Do(Class("NSString"), "alloc"), "initWithBytes:length:encoding:", Do(Data(bytes), "bytes"), (Ptr)bytes.Length, (Ptr)4), "autorelease");
    }
    public static Ptr Data(byte[] bytes) { return Send(Class("NSData"), Name("dataWithBytes:length:"), bytes, bytes.Length); }
    public static byte[] FromData(Ptr data) {
      if (data == Ptr.Zero) { return System.Array.Empty<byte>(); }
      var bytes = new byte[(int)Do(data, "length")];
      if (bytes.Length > 0) { Marshal.Copy(Do(data, "bytes"), bytes, 0, bytes.Length); }
      return bytes;
    }
    public static string FromText(Ptr text) { return text == Ptr.Zero ? "" : Marshal.PtrToStringUTF8(Do(text, "UTF8String")) ?? ""; }
    public static Ptr Array(IEnumerable<string> texts) {
      var list = Do(Class("NSMutableArray"), "array");
      foreach (var text in texts) { Do(list, "addObject:", Text(text)); }
      return list;
    }
    public static Ptr Url(string url) { return Do(Class("NSURL"), "URLWithString:", Text(url)); }
    public static string FromUrl(Ptr url) { return url == Ptr.Zero ? "" : FromText(Do(url, "absoluteString")); }

    public static void Safely(System.Action action) {
      try { action(); } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e); }
    }

    // A block is an object with a pointer to its function after 16 bytes; the function gets the block first.
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void WithNumber(Ptr block, nint value);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void WithByte(Ptr block, byte value);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void WithPointer(Ptr block, Ptr value);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void WithNothing(Ptr block);

    // A block of our own that holds nothing, so it can stay for ever: what it is, flags, the function, and its size.
    public static Ptr Block<T>(T function) where T : System.Delegate {
      kept.Add(function);
      var made = Marshal.AllocHGlobal(48);
      Marshal.WriteIntPtr(made, 0, NativeLibrary.GetExport(NativeLibrary.Load(System_), "_NSConcreteGlobalBlock"));
      Marshal.WriteInt64(made, 8, 1 << 28);
      Marshal.WriteIntPtr(made, 16, Marshal.GetFunctionPointerForDelegate(function));
      Marshal.WriteIntPtr(made, 24, made + 32);
      Marshal.WriteInt64(made, 32, 0);
      Marshal.WriteInt64(made, 40, 32);
      return made;
    }
    private static readonly List<System.Delegate> kept = new();
    private static Ptr Function(Ptr block) { return Marshal.ReadIntPtr(block, 16); }
    public static void Call(Ptr block, nint value) { Marshal.GetDelegateForFunctionPointer<WithNumber>(Function(block))(block, value); }
    public static void Call(Ptr block, bool value) { Marshal.GetDelegateForFunctionPointer<WithByte>(Function(block))(block, (byte)(value ? 1 : 0)); }
    public static void CallWith(Ptr block, Ptr value) { Marshal.GetDelegateForFunctionPointer<WithPointer>(Function(block))(block, value); }
    public static void Call(Ptr block) { Marshal.GetDelegateForFunctionPointer<WithNothing>(Function(block))(block); }
  }

  internal sealed class MacPlatform : Platform {
    private static readonly System.Collections.Concurrent.ConcurrentQueue<System.Action> posted = new();
    private static Ptr loop, source, app;

    // A source of the loop, and not the main queue: that one waits while something from it shows a dialog, and with it all answers for the page.
    private static readonly Mac.Work pump = _ => {
      if (!posted.TryDequeue(out var action)) { return; }
      if (!posted.IsEmpty) { Mac.CFRunLoopSourceSignal(source); }   // before the action, which can show a dialog
      Mac.Safely(action);
    };

    public override void Post(System.Action action) {
      posted.Enqueue(action);
      Mac.CFRunLoopSourceSignal(source);
      Mac.CFRunLoopWakeUp(loop);
    }

    public override void Start(Settings first) {
      if (Mac.pthread_main_np() == 0) { throw new Trouble(false, "macOS shows windows only for the first thread of a program, the one that Main runs on"); }
      if (app != Ptr.Zero) { return; }
      NativeLibrary.Load("/System/Library/Frameworks/Cocoa.framework/Cocoa");
      NativeLibrary.Load("/System/Library/Frameworks/WebKit.framework/WebKit");
      var context = new Mac.SourceContext { perform = Marshal.GetFunctionPointerForDelegate(pump) };
      loop = Mac.CFRunLoopGetMain();
      source = Mac.CFRunLoopSourceCreate(Ptr.Zero, 0, ref context);
      Mac.CFRunLoopAddSource(loop, source, Mac.CommonModes());   // dialogs and menus have modes of their own, and these are all of them
      var pool = Mac.objc_autoreleasePoolPush();
      app = Mac.Do(Mac.Class("NSApplication"), "sharedApplication");
      Mac.Do(app, "setActivationPolicy:", (Ptr)0);    // a program with windows and a menu, also without a bundle
      Mac.Do(app, "setDelegate:", MacSurface.ForApplication());
      if (first.picture.Length > 0) {
        Mac.Do(app, "setApplicationIconImage:", Mac.Do(Mac.Do(Mac.Class("NSImage"), "alloc"), "initWithData:", Mac.Data(first.picture)));
      }
      Mac.Do(app, "setMainMenu:", Menu(System.Array.Empty<Entry>(), Ptr.Zero));
      Mac.objc_autoreleasePoolPop(pool);
    }

    // The first one is that of the program, on every Mac. Without Edit, the keys for it do nothing: Cmd+C, Cmd+V.
    public static Ptr Menu(Entry[] all, Ptr listener) {
      var menu = Mac.New("NSMenu");
      Mac.Set(menu, "setAutoenablesItems:", false);
      Add(menu, "", ("Hide", "hide:", "h"), ("Quit", "terminate:", "q"));
      if (!System.Array.Exists(all, entry => entry.kind == Kind.Command && entry.command == Command.Copy)) {
        Add(menu, "Edit", ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
                          ("Select All", "selectAll:", "a"));
      }
      foreach (int i in Entry.At(all, 0, 0)) {
        if (all[i].kind == Kind.Submenu) {
          AddSubmenu(menu, all[i], Inside(all, i + 1, 1, listener));
        } else if (all[i].kind != Kind.Line) {   // the bar has only menus: a single item gets one of its own
          var single = Mac.New("NSMenu");
          Mac.Set(single, "setAutoenablesItems:", false);
          AddItem(single, all[i], listener);
          AddSubmenu(menu, all[i], single);
        }
      }
      if (!System.Array.Exists(all, entry => entry.kind == Kind.Command && entry.command == Command.Minimize)) {
        Add(menu, "Window", ("Minimize", "performMiniaturize:", "m"), ("Close", "performClose:", "w"));
      }
      return menu;
    }

    private static void Add(Ptr menu, string title, params (string title, string action, string key)[] items) {
      var item = Mac.New("NSMenuItem");
      var inside = Mac.Do(Mac.Do(Mac.Class("NSMenu"), "alloc"), "initWithTitle:", Mac.Text(title));
      foreach (var each in items) {
        Mac.Do(inside, "addItemWithTitle:action:keyEquivalent:", Mac.Text(each.title), Mac.Name(each.action), Mac.Text(each.key));
      }
      Mac.Do(item, "setSubmenu:", inside);
      Mac.Do(menu, "addItem:", item);
    }

    private static void AddSubmenu(Ptr menu, Entry entry, Ptr inside) {
      var item = Mac.Do(menu, "addItemWithTitle:action:keyEquivalent:", Mac.Text(entry.title), Ptr.Zero, Mac.Text(""));
      Mac.Do(inside, "setTitle:", Mac.Text(entry.title));
      Mac.Do(item, "setSubmenu:", inside);
    }

    public static Ptr Inside(Entry[] all, int start, int depth, Ptr listener, bool hasQuit = false) {
      var menu = Mac.New("NSMenu");
      Mac.Set(menu, "setAutoenablesItems:", false);
      bool wantsLine = false;
      foreach (int i in Entry.At(all, start, depth)) {
        var entry = all[i];
        if (!hasQuit && entry.kind == Kind.Command && entry.command == Command.Quit) { continue; }   // it is in the menu of the program
        if (entry.kind == Kind.Line) { wantsLine = true; continue; }
        if (wantsLine && (long)Mac.Do(menu, "numberOfItems") > 0) { Mac.Do(menu, "addItem:", Mac.Do(Mac.Class("NSMenuItem"), "separatorItem")); }
        wantsLine = false;
        if (entry.kind == Kind.Submenu) { AddSubmenu(menu, entry, Inside(all, i + 1, depth + 1, listener, hasQuit)); } else { AddItem(menu, entry, listener); }
      }
      return menu;
    }

    private const nint Shift = 1 << 17, Control = 1 << 18, Option = 1 << 19, Cmd = 1 << 20;

    private static void AddItem(Ptr menu, Entry entry, Ptr listener) {
      string action = "plusChosen:", key = "";
      nint modifiers = Cmd;
      if (entry.kind == Kind.Command) {
        (action, key) = entry.command switch {
          Command.Undo => ("undo:", "z"), Command.Redo => ("redo:", "z"), Command.Cut => ("cut:", "x"), Command.Copy => ("copy:", "c"), Command.Paste => ("paste:", "v"),
          Command.SelectAll => ("selectAll:", "a"), Command.Minimize => ("performMiniaturize:", "m"), Command.FullScreen => ("toggleFullScreen:", "f"),
          _ => ("terminate:", "q")
        };
        if (entry.command == Command.Redo) { modifiers |= Shift; }
        if (entry.command == Command.FullScreen) { modifiers |= Control; }
      } else if (entry.key != null) {
        modifiers = (entry.key.ctrl ? Cmd : 0) | (entry.key.shift ? Shift : 0) | (entry.key.alt ? Option : 0);
        key = KeyOf(entry.key.name);
      }
      var item = Mac.Do(menu, "addItemWithTitle:action:keyEquivalent:", Mac.Text(entry.title), Mac.Name(action), Mac.Text(key));
      Mac.Do(item, "setKeyEquivalentModifierMask:", (Ptr)modifiers);
      if (entry.kind == Kind.Item) { Mac.Do(item, "setTarget:", listener); }   // the others go to whatever has the focus
      Mac.Do(item, "setTag:", (Ptr)entry.id);
      Mac.Set(item, "setEnabled:", entry.enabled);
      Mac.Do(item, "setState:", (Ptr)(entry.isTicked == true ? 1 : 0));
      if (entry.name != "") { Mac.Do(item, "setRepresentedObject:", Mac.Text(entry.name)); }
    }

    private static string KeyOf(string name) {
      if (name.Length == 1) { return name.ToLowerInvariant(); }
      if (name[0] == 'F') { return ((char)(0xf703 + int.Parse(name.Substring(1), System.Globalization.CultureInfo.InvariantCulture))).ToString(); }
      return name switch {
        "Enter" => "\r", "Escape" => "\u001b", "Delete" => "\uf728", "Backspace" => "\b", "Tab" => "\t", "Space" => " ", "Up" => "\uf700", "Down" => "\uf701",
        "Left" => "\uf702", "Right" => "\uf703", "Home" => "\uf729", "End" => "\uf72b", "PageUp" => "\uf72c", "PageDown" => "\uf72d", _ => "\uf727"
      };
    }

    public static void Mark(Ptr menu, string name, bool enabled, bool ticked) {
      for (long i = 0; menu != Ptr.Zero && i < (long)Mac.Do(menu, "numberOfItems"); i++) {
        var item = Mac.Do(menu, "itemAtIndex:", (Ptr)i);
        Mark(Mac.Do(item, "submenu"), name, enabled, ticked);
        var there = Mac.Do(item, "representedObject");
        if (there == Ptr.Zero || Mac.FromText(there) != name) { continue; }
        Mac.Set(item, "setEnabled:", enabled);
        Mac.Do(item, "setState:", (Ptr)(ticked ? 1 : 0));
      }
    }

    // ---- notifications. The system shows those of a bundle (see `dafny-plus package`), and AppleScript has some for all others.

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnAllowed(Ptr block, byte yes, Ptr error);
    private static readonly System.Collections.Concurrent.ConcurrentQueue<(string title, string text)> notes = new();
    private static readonly System.Lazy<Ptr> onAllowed = new(() => Mac.Block(new OnAllowed((_, yes, error) => Mac.Safely(() => {
      if (!notes.TryDequeue(out var note)) { return; }
      if (yes == 0) {
        if (error != Ptr.Zero) { ByScript(note.title, note.text); }   // not signed; without an error, the user does not want them
        return;
      }
      var pool = Mac.objc_autoreleasePoolPush();
      var content = Mac.New("UNMutableNotificationContent");
      Mac.Do(content, "setTitle:", Mac.Text(note.title));
      Mac.Do(content, "setBody:", Mac.Text(note.text));
      Mac.Do(Mac.Do(Mac.Class("UNUserNotificationCenter"), "currentNotificationCenter"), "addNotificationRequest:withCompletionHandler:",
             Mac.Do(Mac.Class("UNNotificationRequest"), "requestWithIdentifier:content:trigger:", Mac.Text(System.Guid.NewGuid().ToString()), content, Ptr.Zero), Ptr.Zero);
      Mac.Do(content, "release");
      Mac.objc_autoreleasePoolPop(pool);
    }))));

    public override string Notify(string title, string text, string program) {
      var pool = Mac.objc_autoreleasePoolPush();
      try {
        var bundle = Mac.Do(Mac.Class("NSBundle"), "mainBundle");
        if (Mac.Do(bundle, "bundleIdentifier") == Ptr.Zero || !Mac.FromText(Mac.Do(bundle, "bundlePath")).EndsWith(".app", System.StringComparison.Ordinal)) {
          return ByScript(title, text);
        }
        NativeLibrary.Load("/System/Library/Frameworks/UserNotifications.framework/UserNotifications");
        notes.Enqueue((title, text));
        Mac.Do(Mac.Do(Mac.Class("UNUserNotificationCenter"), "currentNotificationCenter"), "requestAuthorizationWithOptions:completionHandler:", (Ptr)4, onAllowed.Value);
        return "";
      } finally { Mac.objc_autoreleasePoolPop(pool); }
    }

    private static string ByScript(string title, string text) {
      var start = new System.Diagnostics.ProcessStartInfo("/usr/bin/osascript") { UseShellExecute = false, RedirectStandardError = true };
      foreach (var each in new[] { "-e", "on run argv", "-e", "display notification (item 2 of argv) with title (item 1 of argv)", "-e", "end run", "--", title, text }) {
        start.ArgumentList.Add(each);
      }
      using var process = System.Diagnostics.Process.Start(start);
      var wrong = process.StandardError.ReadToEnd();
      process.WaitForExit();
      return process.ExitCode == 0 ? "" : wrong.Trim();
    }

    public override void Loop(System.Action open) {
      var pool = Mac.objc_autoreleasePoolPush();
      try { open(); } finally { Mac.objc_autoreleasePoolPop(pool); }
      Mac.Do(app, "activateIgnoringOtherApps:", (Ptr)1);
      Mac.Do(app, "run");
    }

    // After what is in the queue: the other windows were closed before this, and tell their owners there. Without that, their Run would never return.
    public override void Quit() { Post(Stop); }

    private static void Stop() {
      if (dialogs > 0) {   // `stop:` would only end the loop of the dialog
        isEnding = true;
        StopDialog();
        return;
      }
      Mac.Do(app, "stop:", Ptr.Zero);
      Mac.Do(app, "postEvent:atStart:", Mac.Event(), (Ptr)1);   // `run` only looks after an event
    }

    private static int dialogs;      // open ones, each with a loop inside of the one before
    private static bool isEnding;    // when they are gone

    // Shows a dialog, and returns what the user chose.
    public static long Ask(Ptr dialog) {
      if (isEnding) { return 0; }
      dialogs++;
      try {
        return (long)Mac.Do(dialog, "runModal");
      } finally {
        dialogs--;
        if (isEnding && dialogs > 0) { StopDialog(); }
        if (isEnding && dialogs == 0) {
          isEnding = false;
          Platform.Here.Quit();
        }
      }
    }

    // Ends the newest dialog, as if the user had changed their mind.
    public static void StopDialog() {
      if (Mac.Do(app, "modalWindow") == Ptr.Zero) { return; }
      Mac.Do(app, "stopModal");
      Mac.Do(app, "postEvent:atStart:", Mac.Event(), (Ptr)1);
    }

    public override ISurface Open(Settings settings, IOwner owner) { return new MacSurface(settings, owner); }

    public override bool OpenInBrowser(string url) {
      var start = new System.Diagnostics.ProcessStartInfo("/usr/bin/open") { UseShellExecute = false };
      start.ArgumentList.Add(url);
      using var process = System.Diagnostics.Process.Start(start);
      return process != null;
    }
  }

  internal sealed class MacSurface : ISurface {
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void Two(Ptr self, Ptr name, Ptr a, Ptr b);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void One(Ptr self, Ptr name, Ptr a);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void Three(Ptr self, Ptr name, Ptr a, Ptr b, Ptr c);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void Four(Ptr self, Ptr name, Ptr a, Ptr b, Ptr c, Ptr d);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void Five(Ptr self, Ptr name, Ptr a, Ptr b, Ptr c, Ptr d, Ptr e);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate Ptr FourForPointer(Ptr self, Ptr name, Ptr a, Ptr b, Ptr c, Ptr d);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate byte OneForByte(Ptr self, Ptr name, Ptr a);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate byte TwoForByte(Ptr self, Ptr name, Ptr a, byte b);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate nint OneForNumber(Ptr self, Ptr name, Ptr a);

    private static readonly Dictionary<Ptr, MacSurface> all = new();   // by the object that is called back
    private static readonly List<System.Delegate> kept = new();        // Objective-C has pointers to them
    private static Ptr type;

    private readonly Settings settings;
    private readonly IOwner owner;
    private readonly Ptr window, view, listener;
    private readonly HashSet<Ptr> tasks = new();       // requests that wait for an answer; WebKit throws when others get one
    private bool isAlert;                              // one of the page is open
    private readonly Ptr menu, trayMenu, sign;         // or null
    private Ptr panel;                                 // the dialog that is open
    private bool isGone;
    private string problem;

    // ---- the class for callbacks

    private static void Method<T>(string name, string types, T function) where T : System.Delegate {
      kept.Add(function);
      Mac.class_addMethod(type, Mac.Name(name), Marshal.GetFunctionPointerForDelegate(function), types);
    }

    private static void With(Ptr self, System.Action<MacSurface> action) {
      if (all.TryGetValue(self, out var it)) { Mac.Safely(() => action(it)); }
    }

    private static Ptr Listener() {
      if (type == Ptr.Zero) {
        type = Mac.objc_allocateClassPair(Mac.Class("NSObject"), "PlusDesktopListener", 0);
        foreach (var name in new[] { "NSApplicationDelegate", "NSWindowDelegate", "WKNavigationDelegate", "WKUIDelegate", "WKScriptMessageHandler", "WKURLSchemeHandler", "WKDownloadDelegate" }) {
          var protocol = Mac.objc_getProtocol(name);
          if (protocol != Ptr.Zero) { Mac.class_addProtocol(type, protocol); }
        }
        // Cmd+Q closes the windows, and Run returns; otherwise the program would end right there.
        Method("applicationShouldTerminate:", "q@:@", new OneForNumber((_, _, _) => {
          Mac.Safely(() => { foreach (var each in all.Values) { Platform.Here.Post(() => { if (!each.isGone) { each.owner.Wanted(true); } }); break; } });
          return 0;
        }));
        // A click on the icon in the Dock.
        Method("applicationShouldHandleReopen:hasVisibleWindows:", "c@:@c", new TwoForByte((_, _, _, isAny) => {
          if (isAny == 0) { Mac.Safely(() => { foreach (var each in all.Values) { each.Focus(); } }); }
          return 1;
        }));
        Method("windowShouldClose:", "c@:@", new OneForByte((self, _, _) => {
          With(self, it => Platform.Here.Post(() => { if (!it.isGone) { it.owner.Wanted(false); } }));
          return 0;
        }));
        Method("windowDidBecomeKey:", "v@:@", new One((self, _, _) => With(self, it => {
          if (it.menu != Ptr.Zero) { Mac.Do(Mac.Do(Mac.Class("NSApplication"), "sharedApplication"), "setMainMenu:", it.menu); }
        })));
        Method("plusChosen:", "v@:@", new One((self, _, item) => With(self, it => it.owner.Chosen((int)Mac.Do(item, "tag")))));
        Method("windowWillClose:", "v@:@", new One((self, _, _) => With(self, it => it.OnClose())));
        Method("webView:startURLSchemeTask:", "v@:@@", new Two((self, _, _, task) => With(self, it => it.Answer(task))));
        Method("webView:stopURLSchemeTask:", "v@:@@", new Two((self, _, _, task) => With(self, it => it.tasks.Remove(task))));
        Method("userContentController:didReceiveScriptMessage:", "v@:@@", new Two((self, _, _, message) => With(self, it => {
          var body = Mac.Do(message, "body");
          if (Mac.Do(body, "isKindOfClass:", Mac.Class("NSString")) != Ptr.Zero) { it.owner.Said(Mac.FromText(body)); }
        })));
        Method("webView:decidePolicyForNavigationAction:decisionHandler:", "v@:@@@?", new Three((self, _, _, action, block) => {
          nint policy = 0;
          With(self, it => policy = it.Decide(action));
          Mac.Call(block, policy);
        }));
        Method("webView:navigationAction:didBecomeDownload:", "v@:@@@", new Three((self, _, _, _, download) => Mac.Do(download, "setDelegate:", self)));
        Method("webView:navigationResponse:didBecomeDownload:", "v@:@@@", new Three((self, _, _, _, download) => Mac.Do(download, "setDelegate:", self)));
        Method("download:decideDestinationUsingResponse:suggestedFilename:completionHandler:", "v@:@@@@?", new Four((self, _, _, _, name, block) => {
          string path = null;
          With(self, it => it.Choose(new Dialog { what = Choice.NewFile, title = "", folder = "", name = Mac.FromText(name), done = paths => path = paths.Length > 0 ? paths[0] : null }));
          Mac.Safely(() => { if (path != null) { System.IO.File.Delete(path); } });   // the user was asked, and WebKit does not write over a file
          Mac.CallWith(block, path == null ? Ptr.Zero : Mac.Do(Mac.Class("NSURL"), "fileURLWithPath:", Mac.Text(path)));
        }));
        Method("webView:didFinishNavigation:", "v@:@@", new Two((self, _, _, _) => With(self, it => it.owner.Loaded())));
        Method("webView:didFailProvisionalNavigation:withError:", "v@:@@@", new Three((self, _, _, _, error) => With(self, it => {
          long code = (long)Mac.Do(error, "code");
          if (code is -999 or 102) { return; }   // another page came first, or this program did not want it
          var text = System.Net.WebUtility.HtmlEncode(Mac.FromText(Mac.Do(error, "localizedDescription")));
          Mac.Do(it.view, "loadHTMLString:baseURL:", Mac.Text("<p style='font-family:system-ui;margin:3em'>" + text), Ptr.Zero);
        })));
        Method("webViewWebContentProcessDidTerminate:", "v@:@", new One((self, _, _) => With(self, it => {
          it.problem = "the web view ended unexpectedly";
          Platform.Here.Post(it.Close);
        })));
        Method("webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:", "@@:@@@@", new FourForPointer((self, _, _, _, action, _) => {
          With(self, it => {   // there is one window. Only what the user does gets here, see javaScriptCanOpenWindowsAutomatically
            var url = Mac.FromUrl(Mac.Do(Mac.Do(action, "request"), "URL"));
            if (it.owner.MayGo(url, true)) { it.Load(url); }
          });
          return Ptr.Zero;
        }));
        Method("webViewDidClose:", "v@:@", new One((self, _, _) => With(self, it => Platform.Here.Post(it.Close))));
        // WKWebView leaves these to the program.
        Method("webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:completionHandler:", "v@:@@@@?", new Four((self, _, _, text, _, block) => {
          With(self, it => it.Alert(Mac.FromText(text), false, null));
          Mac.Call(block);
        }));
        Method("webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:completionHandler:", "v@:@@@@?", new Four((self, _, _, text, _, block) => {
          bool yes = false;
          With(self, it => yes = it.Alert(Mac.FromText(text), true, null) != null);
          Mac.Call(block, yes);
        }));
        Method("webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:", "v@:@@@@@?", new Five((self, _, _, text, start, _, block) => {
          string answer = null;
          With(self, it => answer = it.Alert(Mac.FromText(text), true, Mac.FromText(start)));
          Mac.CallWith(block, answer == null ? Ptr.Zero : Mac.Text(answer));
        }));
        Method("webView:runOpenPanelWithParameters:initiatedByFrame:completionHandler:", "v@:@@@@?", new Four((self, _, _, wanted, _, block) => {
          var urls = Ptr.Zero;
          With(self, it => urls = it.OpenPanel(Mac.Is(wanted, "allowsMultipleSelection"),
                                               Mac.Can(wanted, "allowsDirectories") && Mac.Is(wanted, "allowsDirectories"), null));
          Mac.CallWith(block, urls);
        }));
        Mac.objc_registerClassPair(type);
      }
      return Mac.Do(Mac.Do(type, "alloc"), "init");
    }

    public static Ptr ForApplication() { return Listener(); }

    // ---- the window

    public MacSurface(Settings settings, IOwner owner) {
      this.settings = settings;
      this.owner = owner;
      if (settings.hasStrangers && settings.hasHandler && Mac.class_respondsToSelector(Mac.Class("WKURLSchemeTaskImpl"), Mac.Name("_frame")) == 0) {
        throw new Trouble(true, "the WebKit of this macOS does not say which page asks, so pages of other sites (`origins`) cannot be kept away from the program");
      }
      listener = Listener();
      all[listener] = this;

      var (roomWidth, roomHeight) = Mac.Room();
      if (roomWidth > 0) { settings.fit(roomWidth, roomHeight); }
      var frame = new Mac.Rect { width = settings.width, height = settings.height };
      window = Mac.Do(Mac.Do(Mac.Class("NSWindow"), "alloc"), "initWithContentRect:styleMask:backing:defer:", frame,
                      1 | 2 | 4 | (settings.resizable ? 8 : 0), 2, false);   // a title, and buttons to close, minimize and resize
      Mac.Set(window, "setReleasedWhenClosed:", false);
      SetTitle(settings.title);
      Mac.Do(window, "setContentMinSize:", new Mac.Size { width = settings.minWidth, height = settings.minHeight });
      Mac.Do(window, "setDelegate:", listener);

      var configuration = Mac.New("WKWebViewConfiguration");
      Mac.Do(configuration, "setURLSchemeHandler:forURLScheme:", listener, Mac.Text("app"));
      Mac.Do(configuration, "setWebsiteDataStore:", Store(settings.data));
      var preferences = Mac.Do(configuration, "preferences");
      Mac.Set(preferences, "setJavaScriptCanOpenWindowsAutomatically:", false);
      if (settings.devTools) {
        Mac.Do(preferences, "setValue:forKey:", Mac.Do(Mac.Class("NSNumber"), "numberWithBool:", (Ptr)1), Mac.Text("developerExtrasEnabled"));
      }
      var content = Mac.Do(configuration, "userContentController");
      Mac.Do(content, "addScriptMessageHandler:name:", listener, Mac.Text("plus"));
      AddScript(content, settings.start, true);
      AddScript(content, Bodies.Script, false);

      view = Mac.Do(Mac.Do(Mac.Class("WKWebView"), "alloc"), "initWithFrame:configuration:", frame, configuration);
      Mac.Do(configuration, "release");
      Mac.Do(view, "setNavigationDelegate:", listener);
      Mac.Do(view, "setUIDelegate:", listener);
      if (settings.devTools && Mac.Can(view, "setInspectable:")) { Mac.Set(view, "setInspectable:", true); }
      Mac.Do(window, "setContentView:", view);
      Mac.Do(window, "center");
      Mac.Do(window, "makeFirstResponder:", view);
      Mac.Do(window, "makeKeyAndOrderFront:", Ptr.Zero);
      if (settings.shape != Shape.Normal) { Reshape(settings.shape); }
      if (settings.menu.Length > 0) {
        menu = MacPlatform.Menu(settings.menu, listener);
        Mac.Do(Mac.Do(Mac.Class("NSApplication"), "sharedApplication"), "setMainMenu:", menu);
      }
      if (settings.sign != null) {
        sign = Mac.Do(Mac.Do(Mac.Do(Mac.Class("NSStatusBar"), "systemStatusBar"), "statusItemWithLength:", -1.0), "retain");
        var button = Mac.Do(sign, "button");
        var picture = Mac.Do(Mac.Do(Mac.Class("NSImage"), "alloc"), "initWithData:", Mac.Data(settings.sign.icon));
        if (picture != Ptr.Zero) {
          Mac.Do(picture, "setSize:", new Mac.Size { width = 18, height = 18 });
          Mac.Do(button, "setImage:", picture);
        } else { Mac.Do(button, "setTitle:", Mac.Text(settings.title)); }
        Mac.Do(button, "setToolTip:", Mac.Text(settings.sign.tooltip));
        if (settings.sign.menu.Length > 0) {   // a click shows it
          trayMenu = MacPlatform.Inside(settings.sign.menu, 0, 0, listener, true);
          Mac.Do(sign, "setMenu:", trayMenu);
        } else {
          Mac.Do(button, "setTarget:", listener);
          Mac.Do(button, "setAction:", Mac.Name("plusChosen:"));
          Mac.Do(button, "setTag:", (Ptr)settings.sign.clicked);
        }
      }
      Load(settings.url);
    }

    private static void AddScript(Ptr content, string text, bool isForPage) {
      var script = Mac.Do(Mac.Do(Mac.Class("WKUserScript"), "alloc"), "initWithSource:injectionTime:forMainFrameOnly:", Mac.Text(text), 0, isForPage);
      Mac.Do(content, "addUserScript:", script);
      Mac.Do(script, "release");
    }

    private static readonly Dictionary<string, Ptr> stores = new();

    // macOS 14 has one for each name. Before that there is one for each program.
    private static Ptr Store(string data) {
      if (stores.TryGetValue(data, out var store)) { return store; }
      var type = Mac.Class("WKWebsiteDataStore");
      if (data == "") {
        store = Mac.Do(type, "nonPersistentDataStore");
      } else if (Mac.Can(type, "dataStoreForIdentifier:")) {
        var hash = System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes("Plus.Desktop " + data));
        var id = new System.Guid(new System.ReadOnlySpan<byte>(hash, 0, 16)).ToString();
        store = Mac.Do(type, "dataStoreForIdentifier:", Mac.Do(Mac.Do(Mac.Do(Mac.Class("NSUUID"), "alloc"), "initWithUUIDString:", Mac.Text(id)), "autorelease"));
      } else {
        store = Mac.Do(type, "defaultDataStore");
      }
      return stores[data] = Mac.Do(store, "retain");
    }

    private void OnClose() {
      if (isGone) { return; }
      isGone = true;
      tasks.Clear();
      if (sign != Ptr.Zero) {
        Mac.Do(Mac.Do(Mac.Class("NSStatusBar"), "systemStatusBar"), "removeStatusItem:", sign);
        Mac.Do(sign, "release");
      }
      Mac.Do(view, "stopLoading");
      Mac.Do(view, "setNavigationDelegate:", Ptr.Zero);
      Mac.Do(view, "setUIDelegate:", Ptr.Zero);
      Mac.Do(Mac.Do(Mac.Do(view, "configuration"), "userContentController"), "removeScriptMessageHandlerForName:", Mac.Text("plus"));
      Platform.Here.Post(() => {   // not while they are still telling us about it
        all.Remove(listener);
        Mac.Do(window, "setDelegate:", Ptr.Zero);
        Mac.Do(window, "setContentView:", Ptr.Zero);
        Mac.Do(view, "release");
        Mac.Do(window, "release");
        owner.Closed(problem);
      });
    }

    // 0: stay here. 1: go there. 2: save it.
    private nint Decide(Ptr action) {
      var frame = Mac.Do(action, "targetFrame");
      if (frame == Ptr.Zero) { return 1; }   // a new window: the other method decides
      bool byUser = (long)Mac.Do(action, "navigationType") == 0 && Mac.Is(frame, "isMainFrame") && Mac.IsUserThere();   // a link
      if (!owner.MayGo(Mac.FromUrl(Mac.Do(Mac.Do(action, "request"), "URL")), byUser)) { return 0; }
      return Mac.Can(action, "shouldPerformDownload") && Mac.Is(action, "shouldPerformDownload") ? 2 : 1;
    }

    // ---- requests of the page

    // Does a page of the handler ask? A picture or a script that a page of another site wants says nothing about that in its headers, and
    // `_frame`, which knows, is no official part of WebKit. So it is only used for windows that such pages can be in.
    private bool IsOwn(Ptr task, Ptr request, string verb) {
      if (!settings.hasStrangers) { return true; }
      var frame = Mac.Do(task, "_frame");
      if (frame == Ptr.Zero) { return false; }
      var origin = Mac.Do(frame, "securityOrigin");
      if (Mac.FromText(Mac.Do(origin, "protocol")) + "://" + Mac.FromText(Mac.Do(origin, "host")) == Platform.Here.Origin) { return true; }
      // The whole window goes to a page of the handler: for the first time, back, or by a link.
      return verb == "GET" && Mac.Is(frame, "isMainFrame") && Mac.FromUrl(Mac.Do(request, "URL")) == Mac.FromUrl(Mac.Do(request, "mainDocumentURL"));
    }

    private void Answer(Ptr task) {
      var request = Mac.Do(task, "request");
      var read = new Request { verb = Mac.FromText(Mac.Do(request, "HTTPMethod")), url = Mac.FromUrl(Mac.Do(request, "URL")) };
      var headers = Mac.Do(request, "allHTTPHeaderFields");
      var names = headers == Ptr.Zero ? Ptr.Zero : Mac.Do(headers, "allKeys");
      for (long i = 0; names != Ptr.Zero && i < (long)Mac.Do(names, "count"); i++) {
        var name = Mac.Do(names, "objectAtIndex:", (Ptr)i);
        read.headers.Add(new(Mac.FromText(name), Mac.FromText(Mac.Do(headers, "objectForKey:", name))));
      }
      if (!IsOwn(task, request, read.verb) || !owner.MayAsk(read)) {
        Platform.Refused(read);
        Finish(task, Mac.Do(request, "URL"), new Answer { status = 403 });
        return;
      }
      Bodies.IsBytes(read);
      if (read.verb != "GET" && read.verb != "HEAD") { read.body = Mac.FromData(Mac.Do(request, "HTTPBody")); }
      var url = Mac.Do(Mac.Do(request, "URL"), "retain");
      Mac.Do(task, "retain");
      tasks.Add(task);
      owner.Ask(read, answer => Platform.Here.Post(() => {
        try { if (tasks.Remove(task)) { Finish(task, url, answer); } } finally { Mac.Do(url, "release"); Mac.Do(task, "release"); }
      }));
    }

    private static void Finish(Ptr task, Ptr url, Answer answer) {
      var headers = Mac.Do(Mac.Class("NSMutableDictionary"), "dictionary");
      foreach (var header in answer.headers) {
        var name = Mac.Text(header.Key);
        var before = Mac.Do(headers, "objectForKey:", name);
        Mac.Do(headers, "setObject:forKey:", Mac.Text(before == Ptr.Zero ? header.Value : Mac.FromText(before) + ", " + header.Value), name);
      }
      Mac.Do(headers, "setObject:forKey:", Mac.Text(answer.body.Length.ToString()), Mac.Text("Content-Length"));
      var response = Mac.Do(Mac.Do(Mac.Class("NSHTTPURLResponse"), "alloc"), "initWithURL:statusCode:HTTPVersion:headerFields:",
                            url, answer.status, Mac.Text("HTTP/1.1"), headers);
      Mac.Do(task, "didReceiveResponse:", response);
      if (answer.body.Length > 0) { Mac.Do(task, "didReceiveData:", Mac.Data(answer.body)); }
      Mac.Do(task, "didFinish");
      Mac.Do(response, "release");
    }

    // ---- what the program wants

    public void Close() {
      if (isGone) { return; }
      if (panel != Ptr.Zero) { Mac.Do(panel, "cancel:", Ptr.Zero); }
      if (isAlert) { MacPlatform.StopDialog(); }
      Mac.Do(window, "close");
    }

    public void SetTitle(string title) { Mac.Do(window, "setTitle:", Mac.Text(title)); }
    public void Resize(int width, int height) { Mac.Do(window, "setContentSize:", new Mac.Size { width = width, height = height }); }
    public void Minimize() { Mac.Do(window, "miniaturize:", Ptr.Zero); }

    public void Reshape(Shape shape) {
      bool isFull = ((long)Mac.Do(window, "styleMask") & (1 << 14)) != 0;
      if (isFull != (shape == Shape.Fullscreen)) { Mac.Do(window, "toggleFullScreen:", Ptr.Zero); }
      if (shape != Shape.Fullscreen && Mac.Is(window, "isZoomed") != (shape == Shape.Maximized)) { Mac.Do(window, "zoom:", Ptr.Zero); }
    }

    public void Focus() {
      if (Mac.Is(window, "isMiniaturized")) { Mac.Do(window, "deminiaturize:", Ptr.Zero); }
      Mac.Do(Mac.Do(Mac.Class("NSApplication"), "sharedApplication"), "activateIgnoringOtherApps:", (Ptr)1);
      Mac.Do(window, "makeKeyAndOrderFront:", Ptr.Zero);
    }

    public void Hide() { Mac.Do(window, "orderOut:", Ptr.Zero); }
    public bool HasSign => sign != Ptr.Zero;
    public void Mark(string name, bool enabled, bool ticked) {
      MacPlatform.Mark(menu, name, enabled, ticked);
      MacPlatform.Mark(trayMenu, name, enabled, ticked);
    }

    public void Load(string url) { Mac.Do(view, "loadRequest:", Mac.Do(Mac.Class("NSURLRequest"), "requestWithURL:", Mac.Url(url))); }
    public void Run(string script) { Mac.Do(view, "evaluateJavaScript:completionHandler:", Mac.Text(script), Ptr.Zero); }

    // ---- dialogs. runModal returns when the user has chosen; until then it handles events, for all windows.

    // What the user wrote, or "" without a field; null: the user changed their mind.
    private string Alert(string text, bool canCancel, string field) {
      var alert = Mac.New("NSAlert");
      Mac.Do(alert, "setMessageText:", Mac.Text(settings.title));
      Mac.Do(alert, "setInformativeText:", Mac.Text(text));
      Mac.Do(alert, "addButtonWithTitle:", Mac.Text("OK"));
      if (canCancel) { Mac.Do(alert, "addButtonWithTitle:", Mac.Text("Cancel")); }
      var input = Ptr.Zero;
      if (field != null) {
        input = Mac.Do(Mac.Do(Mac.Class("NSTextField"), "alloc"), "initWithFrame:", new Mac.Rect { width = 300, height = 24 });
        Mac.Do(input, "setStringValue:", Mac.Text(field));
        Mac.Do(alert, "setAccessoryView:", input);
      }
      bool wasAlert = isAlert;
      isAlert = true;
      bool isFine = MacPlatform.Ask(alert) == 1000;   // the first button
      isAlert = wasAlert;
      var answer = !isFine ? null : field == null ? "" : Mac.FromText(Mac.Do(input, "stringValue"));
      if (input != Ptr.Zero) { Mac.Do(input, "release"); }
      Mac.Do(alert, "release");
      return answer;
    }

    private void Prepare(Ptr dialog, Dialog wanted) {
      if (wanted.title != "") { Mac.Do(dialog, "setMessage:", Mac.Text(wanted.title)); }
      if (wanted.folder != "") {
        Mac.Do(dialog, "setDirectoryURL:", Mac.Do(Mac.Class("NSURL"), "fileURLWithPath:", Mac.Text(System.IO.Path.GetFullPath(wanted.folder))));
      }
      var endings = new List<string>();
      foreach (var filter in wanted.filters) { endings.AddRange(filter.Value); }
      if (endings.Count > 0) { Mac.Do(dialog, "setAllowedFileTypes:", Mac.Array(endings)); }
    }

    private bool Show(Ptr dialog) {
      panel = dialog;
      try { return MacPlatform.Ask(dialog) == 1; } finally { panel = Ptr.Zero; }
    }

    // A list of file URLs, or null.
    private Ptr OpenPanel(bool several, bool folders, Dialog wanted) {
      var dialog = Mac.Do(Mac.Class("NSOpenPanel"), "openPanel");
      Mac.Set(dialog, "setCanChooseFiles:", !folders);
      Mac.Set(dialog, "setCanChooseDirectories:", folders);
      Mac.Set(dialog, "setAllowsMultipleSelection:", several);
      if (wanted != null) { Prepare(dialog, wanted); }
      return Show(dialog) ? Mac.Do(dialog, "URLs") : Ptr.Zero;
    }

    public void Choose(Dialog wanted) {
      var paths = new List<string>();
      if (wanted.what == Choice.NewFile) {
        var dialog = Mac.Do(Mac.Class("NSSavePanel"), "savePanel");
        Prepare(dialog, wanted);
        if (wanted.name != "") { Mac.Do(dialog, "setNameFieldStringValue:", Mac.Text(wanted.name)); }
        if (Show(dialog)) { paths.Add(Mac.FromText(Mac.Do(Mac.Do(dialog, "URL"), "path"))); }
      } else {
        var urls = OpenPanel(wanted.what == Choice.Files, wanted.what == Choice.Folder, wanted);
        for (long i = 0; urls != Ptr.Zero && i < (long)Mac.Do(urls, "count"); i++) {
          paths.Add(Mac.FromText(Mac.Do(Mac.Do(urls, "objectAtIndex:", (Ptr)i), "path")));
        }
      }
      if (!isGone) { wanted.done(paths.ToArray()); }   // otherwise the owner says that the window is closed
    }
  }
}
