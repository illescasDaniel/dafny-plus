// Plus.Desktop on Linux: GTK 3 and WebKitGTK, https://webkitgtk.org/reference/webkit2gtk/stable/.
//
// The libraries are loaded when the first window opens, so a program runs without them until then. Functions with variable arguments are
// called with a fixed list of pointers, which is the same for all of the ABIs that .NET knows on Linux.
namespace Plus.DesktopNative {
  using System.Collections.Generic;
  using System.Runtime.InteropServices;
  using Ptr = System.IntPtr;

  internal static class Gtk {
    private const string GtkLib = "libgtk-3.so.0", Object = "libgobject-2.0.so.0", Glib = "libglib-2.0.so.0", Gio = "libgio-2.0.so.0",
      Pixbuf = "libgdk_pixbuf-2.0.so.0", WebKit = "libwebkit2gtk-4.1.so.0", Script = "libjavascriptcoregtk-4.1.so.0", Soup = "libsoup-3.0.so.0";

    [DllImport("libc")] public static extern int setenv(string name, string value, int overwrite);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int Source(Ptr data);
    [DllImport(Glib)] public static extern uint g_idle_add_full(int priority, Source source, Ptr data, Ptr notify);
    [DllImport(Glib)] public static extern void g_free(Ptr memory);
    [DllImport(Glib)] public static extern void g_set_prgname(string name);
    [DllImport(Glib)] public static extern Ptr g_bytes_new(byte[] data, nuint size);
    [DllImport(Glib)] public static extern void g_bytes_unref(Ptr bytes);
    [DllImport(Glib)] public static extern void g_slist_free(Ptr list);
    [DllImport(Glib)] public static extern void g_error_free(Ptr error);

    [DllImport(Object)] public static extern Ptr g_object_ref(Ptr it);
    [DllImport(Object)] public static extern void g_object_unref(Ptr it);
    [DllImport(Object)] public static extern Ptr g_object_new(Ptr type, string first, Ptr value, string second, Ptr other, Ptr end);
    [DllImport(Object)] private static extern ulong g_signal_connect_data(Ptr it, string signal, Ptr handler, Ptr data, Ptr notify, int flags);
    // The attribute on the delegates makes the native compiler write their code; the caller keeps `handler` alive.
    public static void Connect<T>(Ptr it, string signal, T handler) where T : System.Delegate {
      g_signal_connect_data(it, signal, Marshal.GetFunctionPointerForDelegate(handler), Ptr.Zero, Ptr.Zero, 0);
    }

    [DllImport(Gio)] public static extern nint g_input_stream_read(Ptr stream, byte[] buffer, nuint count, Ptr cancel, out Ptr error);
    [DllImport(Gio)] public static extern Ptr g_memory_input_stream_new_from_bytes(Ptr bytes);

    [DllImport(Pixbuf)] public static extern Ptr gdk_pixbuf_loader_new();
    [DllImport(Pixbuf)] public static extern int gdk_pixbuf_loader_write(Ptr loader, byte[] data, nuint count, out Ptr error);
    [DllImport(Pixbuf)] public static extern int gdk_pixbuf_loader_close(Ptr loader, out Ptr error);
    [DllImport(Pixbuf)] public static extern Ptr gdk_pixbuf_loader_get_pixbuf(Ptr loader);

    [DllImport(GtkLib)] public static extern int gtk_init_check(Ptr count, Ptr arguments);
    [DllImport(GtkLib)] public static extern void gtk_main();
    [DllImport(GtkLib)] public static extern void gtk_main_quit();
    [DllImport(GtkLib)] public static extern Ptr gtk_window_new(int type);
    [DllImport(GtkLib)] public static extern Ptr gtk_offscreen_window_new();
    [DllImport(GtkLib)] public static extern void gtk_window_set_title(Ptr window, string title);
    [DllImport(GtkLib)] public static extern void gtk_window_set_default_size(Ptr window, int width, int height);
    [DllImport(GtkLib)] public static extern void gtk_window_resize(Ptr window, int width, int height);
    [DllImport(GtkLib)] public static extern void gtk_window_set_resizable(Ptr window, int yes);
    [DllImport(GtkLib)] public static extern void gtk_window_set_position(Ptr window, int position);
    [DllImport(GtkLib)] public static extern void gtk_window_set_icon(Ptr window, Ptr picture);
    [DllImport(GtkLib)] public static extern void gtk_window_maximize(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_window_unmaximize(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_window_fullscreen(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_window_unfullscreen(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_window_iconify(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_window_present(Ptr window);
    [DllImport(GtkLib)] public static extern void gtk_container_add(Ptr container, Ptr child);
    [DllImport(GtkLib)] public static extern void gtk_widget_set_size_request(Ptr widget, int width, int height);
    [DllImport(GtkLib)] public static extern void gtk_widget_show_all(Ptr widget);
    [DllImport(GtkLib)] public static extern void gtk_widget_grab_focus(Ptr widget);
    [DllImport(GtkLib)] public static extern void gtk_widget_destroy(Ptr widget);
    [DllImport(GtkLib)] public static extern Ptr gtk_file_chooser_native_new(string title, Ptr parent, int action, Ptr accept, Ptr cancel);
    [DllImport(GtkLib)] public static extern void gtk_native_dialog_set_modal(Ptr dialog, int yes);
    [DllImport(GtkLib)] public static extern void gtk_native_dialog_show(Ptr dialog);
    [DllImport(GtkLib)] public static extern void gtk_native_dialog_destroy(Ptr dialog);
    [DllImport(GtkLib)] public static extern void gtk_file_chooser_set_select_multiple(Ptr chooser, int yes);
    [DllImport(GtkLib)] public static extern void gtk_file_chooser_set_do_overwrite_confirmation(Ptr chooser, int yes);
    [DllImport(GtkLib)] public static extern int gtk_file_chooser_set_current_folder(Ptr chooser, string folder);
    [DllImport(GtkLib)] public static extern void gtk_file_chooser_set_current_name(Ptr chooser, string name);
    [DllImport(GtkLib)] public static extern Ptr gtk_file_chooser_get_filenames(Ptr chooser);
    [DllImport(GtkLib)] public static extern void gtk_file_chooser_add_filter(Ptr chooser, Ptr filter);
    [DllImport(GtkLib)] public static extern Ptr gtk_file_filter_new();
    [DllImport(GtkLib)] public static extern void gtk_file_filter_set_name(Ptr filter, string name);
    [DllImport(GtkLib)] public static extern void gtk_file_filter_add_pattern(Ptr filter, string pattern);

    [DllImport(WebKit)] public static extern uint webkit_get_major_version();
    [DllImport(WebKit)] public static extern uint webkit_get_minor_version();
    [DllImport(WebKit)] public static extern Ptr webkit_website_data_manager_new(string first, string data, string second, string cache, Ptr end);
    [DllImport(WebKit)] public static extern Ptr webkit_web_context_new_with_website_data_manager(Ptr manager);
    [DllImport(WebKit)] public static extern Ptr webkit_web_context_new_ephemeral();
    [DllImport(WebKit)] public static extern Ptr webkit_web_context_get_security_manager(Ptr context);
    [DllImport(WebKit)] public static extern void webkit_security_manager_register_uri_scheme_as_secure(Ptr manager, string scheme);
    [DllImport(WebKit)] public static extern void webkit_security_manager_register_uri_scheme_as_display_isolated(Ptr manager, string scheme);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void OnRequest(Ptr request, Ptr data);
    [DllImport(WebKit)] public static extern void webkit_web_context_register_uri_scheme(Ptr context, string scheme, OnRequest handler, Ptr data, Ptr notify);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_request_get_web_view(Ptr request);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_request_get_uri(Ptr request);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_request_get_http_method(Ptr request);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_request_get_http_headers(Ptr request);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_request_get_http_body(Ptr request);
    [DllImport(WebKit)] public static extern void webkit_uri_scheme_request_finish_with_response(Ptr request, Ptr response);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_scheme_response_new(Ptr stream, long length);
    [DllImport(WebKit)] public static extern void webkit_uri_scheme_response_set_status(Ptr response, uint status, string reason);
    [DllImport(WebKit)] public static extern void webkit_uri_scheme_response_set_content_type(Ptr response, string type);
    [DllImport(WebKit)] public static extern void webkit_uri_scheme_response_set_http_headers(Ptr response, Ptr headers);
    [DllImport(WebKit)] public static extern Ptr webkit_web_view_get_type();
    [DllImport(WebKit)] public static extern Ptr webkit_web_view_get_settings(Ptr view);
    [DllImport(WebKit)] public static extern void webkit_web_view_load_uri(Ptr view, string url);
    [DllImport(WebKit)] public static extern void webkit_web_view_evaluate_javascript(Ptr view, string script, nint length, Ptr world, Ptr source, Ptr cancel, Ptr done, Ptr data);
    [DllImport(WebKit)] public static extern void webkit_settings_set_enable_developer_extras(Ptr settings, int yes);
    [DllImport(WebKit)] public static extern void webkit_settings_set_enable_webgl(Ptr settings, int yes);
    [DllImport(WebKit)] public static extern void webkit_settings_set_javascript_can_access_clipboard(Ptr settings, int yes);
    [DllImport(WebKit)] public static extern void webkit_settings_set_hardware_acceleration_policy(Ptr settings, int policy);
    [DllImport(WebKit)] public static extern Ptr webkit_user_content_manager_new();
    [DllImport(WebKit)] public static extern int webkit_user_content_manager_register_script_message_handler(Ptr manager, string name);
    [DllImport(WebKit)] public static extern void webkit_user_content_manager_add_script(Ptr manager, Ptr script);
    [DllImport(WebKit)] public static extern Ptr webkit_user_script_new(string source, int frames, int time, Ptr allow, Ptr block);
    [DllImport(WebKit)] public static extern void webkit_user_script_unref(Ptr script);
    [DllImport(WebKit)] public static extern Ptr webkit_javascript_result_get_js_value(Ptr result);
    [DllImport(WebKit)] public static extern Ptr webkit_navigation_policy_decision_get_navigation_action(Ptr decision);
    [DllImport(WebKit)] public static extern Ptr webkit_navigation_action_get_request(Ptr action);
    [DllImport(WebKit)] public static extern int webkit_navigation_action_get_navigation_type(Ptr action);
    [DllImport(WebKit)] public static extern int webkit_navigation_action_is_user_gesture(Ptr action);
    [DllImport(WebKit)] public static extern Ptr webkit_uri_request_get_uri(Ptr request);
    [DllImport(WebKit)] public static extern void webkit_policy_decision_ignore(Ptr decision);
    [DllImport(WebKit)] public static extern Ptr webkit_download_get_web_view(Ptr download);
    [DllImport(WebKit)] public static extern void webkit_download_set_allow_overwrite(Ptr download, int yes);
    [DllImport(WebKit)] public static extern void webkit_download_set_destination(Ptr download, string path);
    [DllImport(WebKit)] public static extern void webkit_download_cancel(Ptr download);
    [DllImport(Script)] public static extern Ptr jsc_value_to_string(Ptr value);

    [DllImport(Soup)] public static extern Ptr soup_message_headers_new(int type);
    [DllImport(Soup)] public static extern void soup_message_headers_append(Ptr headers, string name, string value);
    [DllImport(Soup)] public static extern void soup_message_headers_iter_init(Ptr[] iterator, Ptr headers);
    [DllImport(Soup)] public static extern int soup_message_headers_iter_next([In, Out] Ptr[] iterator, out Ptr name, out Ptr value);

    public static string Text(Ptr text) { return Marshal.PtrToStringUTF8(text) ?? ""; }

    // For callbacks: an exception must not get into the code of the system.
    public static void Safely(System.Action action) {
      try { action(); } catch (System.Exception e) { Platform.Log("Plus.Desktop: " + e); }
    }
  }

  internal sealed class GtkPlatform : Platform {
    // GTK keeps pointers to these.
    private static readonly Gtk.Source pump = Pump;
    private static readonly Gtk.OnRequest onRequest = (request, data) => Gtk.Safely(() => {
      if (GtkSurface.byView.TryGetValue(Gtk.webkit_uri_scheme_request_get_web_view(request), out var surface)) { surface.Answer(request); }
    });
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnDownload(Ptr context, Ptr download, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int OnDestination(Ptr download, Ptr name, Ptr data);
    private static readonly OnDestination onDestination = (download, name, _) => {
      Gtk.Safely(() => {
        if (!GtkSurface.byView.TryGetValue(Gtk.webkit_download_get_web_view(download), out var surface)) { Gtk.webkit_download_cancel(download); return; }
        Gtk.g_object_ref(download);
        surface.Choose(new Dialog { what = Choice.NewFile, title = "", folder = "", name = Gtk.Text(name), done = paths => {
          if (paths.Length == 0) {
            Gtk.webkit_download_cancel(download);
          } else {
            Gtk.webkit_download_set_allow_overwrite(download, 1);   // the user was asked
            Gtk.webkit_download_set_destination(download, paths[0]);
          }
          Gtk.g_object_unref(download);
        } });
      });
      return 1;
    };
    private static readonly OnDownload onDownload = (_, download, _) => Gtk.Safely(() =>
      Gtk.Connect(download, "decide-destination", onDestination));

    private static readonly System.Collections.Concurrent.ConcurrentQueue<System.Action> posted = new();
    private static readonly Dictionary<string, Ptr> contexts = new();   // by the name of the data: two of them cannot share a folder
    private static bool isReady;
    private static int thread;

    private static int Pump(Ptr data) {
      if (posted.TryDequeue(out var action)) { Gtk.Safely(action); }
      return 0;   // one call for each action
    }

    public override void Post(System.Action action) {
      posted.Enqueue(action);
      Gtk.g_idle_add_full(0, pump, Ptr.Zero, Ptr.Zero);
    }

    public override void Start(Settings first) {
      if (isReady) {
        if (thread != System.Environment.CurrentManagedThreadId) { throw new Trouble(false, "all windows have to be opened by the thread that opened the first one"); }
        return;
      }
      try {
        uint major = Gtk.webkit_get_major_version(), minor = Gtk.webkit_get_minor_version();
        if (major == 2 && minor < 40) { throw new Trouble(true, "WebKitGTK 2.40 or later is needed, and this is 2." + minor); }
      } catch (System.DllNotFoundException) {
        throw new Trouble(true, "WebKitGTK is not installed. Debian and Ubuntu: apt install libwebkit2gtk-4.1-0; Fedora: dnf install webkit2gtk4.1; "
          + "Arch: pacman -S webkit2gtk-4.1");
      }
      Choose(first.gpu);
      Gtk.g_set_prgname(first.data != "" ? first.data : System.IO.Path.GetFileName(System.Environment.ProcessPath ?? "window"));
      if (Gtk.gtk_init_check(Ptr.Zero, Ptr.Zero) == 0) {
        throw new Trouble(false, "there is no display: neither WAYLAND_DISPLAY nor DISPLAY names one that can be used");
      }
      isReady = true;
      thread = System.Environment.CurrentManagedThreadId;
    }

    // The processes of WebKit read these variables when they start. .NET keeps its own copy, so this goes to the C library.
    private static void Choose(Gpu gpu) {
      if (gpu == Gpu.Never) { Gtk.setenv("LIBGL_ALWAYS_SOFTWARE", "1", 0); }
      // https://bugs.webkit.org/show_bug.cgi?id=262607: with the driver of NVIDIA, windows stay empty when buffers are shared this way.
      // WebKit then copies the finished picture, and still draws it on the GPU.
      if (gpu == Gpu.Auto && DrawsWithNvidia()) { Gtk.setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", 0); }
    }

    // Is the closed driver of NVIDIA the one that draws? A laptop can have it for its second GPU only, which is not used then.
    private static bool DrawsWithNvidia() {
      try {
        if (!System.IO.File.Exists("/proc/driver/nvidia/version")) { return false; }
        if (System.Environment.GetEnvironmentVariable("__NV_PRIME_RENDER_OFFLOAD") == "1") { return true; }
        foreach (var card in System.IO.Directory.GetDirectories("/sys/class/drm", "card?")) {
          var first = System.IO.Path.Combine(card, "device/boot_vga");
          if (System.IO.File.Exists(first) && System.IO.File.ReadAllText(first).Trim() == "1") {
            return System.IO.File.ReadAllText(System.IO.Path.Combine(card, "device/vendor")).Trim() == "0x10de";
          }
        }
        return true;
      } catch (System.Exception) { return true; }
    }

    public static Ptr Context(string data) {
      if (contexts.TryGetValue(data, out var context)) { return context; }
      if (data == "") {
        context = Gtk.webkit_web_context_new_ephemeral();
      } else {
        var folder = System.IO.Path.Combine(DataFolder(data), "webview");
        var manager = Gtk.webkit_website_data_manager_new("base-data-directory", folder, "base-cache-directory",
                                                          System.IO.Path.Combine(folder, "cache"), Ptr.Zero);
        context = Gtk.webkit_web_context_new_with_website_data_manager(manager);
        Gtk.g_object_unref(manager);
      }
      var security = Gtk.webkit_web_context_get_security_manager(context);
      Gtk.webkit_security_manager_register_uri_scheme_as_secure(security, "app");
      Gtk.webkit_security_manager_register_uri_scheme_as_display_isolated(security, "app");   // for its own pages only
      Gtk.webkit_web_context_register_uri_scheme(context, "app", onRequest, Ptr.Zero, Ptr.Zero);
      // <a download>, and links to what no page can show: the user chooses where the file goes.
      Gtk.Connect(context, "download-started", onDownload);
      contexts[data] = context;
      return context;
    }

    public override void Loop(System.Action open) { open(); Gtk.gtk_main(); }
    public override void Quit() { Gtk.gtk_main_quit(); }
    public override ISurface Open(Settings settings, IOwner owner) { return new GtkSurface(settings, owner); }

    private static string renderer;
    private static readonly List<System.Delegate> kept = new();

    // WebKit has a page about itself, webkit://gpu, and that one says the name.
    public override void FindRenderer(System.Action<string> done) {
      if (renderer != null) { done(renderer); return; }
      var window = Gtk.gtk_offscreen_window_new();
      var manager = Gtk.webkit_user_content_manager_new();
      Gtk.webkit_user_content_manager_register_script_message_handler(manager, "plus");
      var view = Gtk.g_object_new(Gtk.webkit_web_view_get_type(), "web-context", Context(""), "user-content-manager", manager, Ptr.Zero);
      Gtk.webkit_settings_set_hardware_acceleration_policy(Gtk.webkit_web_view_get_settings(view), 1);
      GtkSurface.OnMessage said = (_, result, _) => Gtk.Safely(() => {
        renderer = GtkSurface.TextOf(result);
        Post(() => Gtk.gtk_widget_destroy(window));
        done(renderer);
      });
      GtkSurface.OnLoad loaded = (_, what, _) => {
        if (what == 3) { Gtk.webkit_web_view_evaluate_javascript(view, "webkit.messageHandlers.plus.postMessage("
          + "document.body.innerText.match(/GL_RENDERER\\s+(.*)/)?.[1]??'')", -1, Ptr.Zero, Ptr.Zero, Ptr.Zero, Ptr.Zero, Ptr.Zero); }
      };
      kept.Add(said); kept.Add(loaded);
      Gtk.Connect(manager, "script-message-received::plus", said);
      Gtk.Connect(view, "load-changed", loaded);
      Gtk.g_object_unref(manager);
      Gtk.gtk_container_add(window, view);
      Gtk.gtk_widget_show_all(window);
      Gtk.webkit_web_view_load_uri(view, "webkit://gpu");
    }

    public override bool OpenInBrowser(string url) {
      var start = new System.Diagnostics.ProcessStartInfo("xdg-open") { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true };
      start.ArgumentList.Add(url);
      using var process = System.Diagnostics.Process.Start(start);
      return process != null;
    }
  }

  internal sealed class GtkSurface : ISurface {
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnDestroy(Ptr window, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void OnMessage(Ptr manager, Ptr result, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate void OnLoad(Ptr view, int what, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int OnDecide(Ptr view, Ptr decision, int type, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate Ptr OnCreate(Ptr view, Ptr action, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnEnd(Ptr view, int reason, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnClose(Ptr view, Ptr data);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate void OnResponse(Ptr dialog, int response, Ptr data);

    public static readonly Dictionary<Ptr, GtkSurface> byView = new();

    private readonly Settings settings;
    private readonly IOwner owner;
    private readonly Ptr window, view;
    private readonly List<System.Delegate> kept = new();    // GTK has pointers to them as long as the window is there
    private readonly HashSet<Ptr> dialogs = new();
    private bool isGone;
    private string problem;

    private void On<T>(Ptr it, string signal, T handler) where T : System.Delegate {
      kept.Add(handler);
      Gtk.Connect(it, signal, handler);
    }

    public GtkSurface(Settings settings, IOwner owner) {
      this.settings = settings;
      this.owner = owner;
      window = Gtk.gtk_window_new(0);
      Gtk.gtk_window_set_title(window, settings.title);
      Gtk.gtk_window_set_position(window, 1);   // in the middle of the screen
      SetIcon(settings.picture);

      var manager = Gtk.webkit_user_content_manager_new();
      On(manager, "script-message-received::plus", new OnMessage((_, result, _) => Gtk.Safely(() => owner.Said(TextOf(result)))));
      Gtk.webkit_user_content_manager_register_script_message_handler(manager, "plus");
      AddScript(manager, settings.start, 1);   // for the page
      AddScript(manager, Bodies.Script, 0);      // for the frames in it too

      view = Gtk.g_object_new(Gtk.webkit_web_view_get_type(), "web-context", GtkPlatform.Context(settings.data), "user-content-manager", manager, Ptr.Zero);
      Gtk.g_object_unref(manager);
      byView[view] = this;
      var web = Gtk.webkit_web_view_get_settings(view);
      Gtk.webkit_settings_set_enable_developer_extras(web, settings.devTools ? 1 : 0);
      Gtk.webkit_settings_set_enable_webgl(web, 1);
      Gtk.webkit_settings_set_javascript_can_access_clipboard(web, settings.hasStrangers ? 0 : 1);   // that is without asking
      Gtk.webkit_settings_set_hardware_acceleration_policy(web, settings.gpu == Gpu.Always ? 1 : settings.gpu == Gpu.Never ? 2 : 0);

      On(view, "load-changed", new OnLoad((_, what, _) => { if (what == 3) { Gtk.Safely(owner.Loaded); } }));
      On(view, "decide-policy", new OnDecide(Decide));
      On(view, "create", new OnCreate((_, action, _) => { Gtk.Safely(() => OpenNew(action)); return Ptr.Zero; }));   // window.open
      On(view, "web-process-terminated", new OnEnd((_, reason, _) => Gtk.Safely(() => {
        problem = reason == 1 ? "the page used too much memory" : "the web view ended unexpectedly";
        Platform.Here.Post(Close);   // WebKit goes on with the view after this signal
      })));
      On(view, "close", new OnClose((_, _) => Platform.Here.Post(Close)));   // window.close() in the page
      On(window, "destroy", new OnDestroy((_, _) => Gtk.Safely(() => {
        if (isGone) { return; }
        isGone = true;
        byView.Remove(view);
        foreach (var dialog in dialogs) { Gtk.gtk_native_dialog_destroy(dialog); }
        dialogs.Clear();
        owner.Closed(problem);
      })));

      Gtk.gtk_container_add(window, view);
      if (settings.resizable) {
        Gtk.gtk_widget_set_size_request(view, settings.minWidth, settings.minHeight);
        Gtk.gtk_window_set_default_size(window, settings.width, settings.height);
      } else {
        Gtk.gtk_widget_set_size_request(view, settings.width, settings.height);   // such a window is as large as what is in it
        Gtk.gtk_window_set_resizable(window, 0);
      }
      Reshape(settings.shape);
      Gtk.gtk_widget_grab_focus(view);
      Gtk.gtk_widget_show_all(window);
      Gtk.webkit_web_view_load_uri(view, settings.url);
    }

    public static string TextOf(Ptr message) {
      var text = Gtk.jsc_value_to_string(Gtk.webkit_javascript_result_get_js_value(message));
      try { return Gtk.Text(text); } finally { Gtk.g_free(text); }
    }

    private static void AddScript(Ptr manager, string text, int frames) {
      var script = Gtk.webkit_user_script_new(text, frames, 0, Ptr.Zero, Ptr.Zero);   // runs before the scripts of the page
      Gtk.webkit_user_content_manager_add_script(manager, script);
      Gtk.webkit_user_script_unref(script);
    }

    private void SetIcon(byte[] picture) {
      if (picture.Length == 0) { return; }
      var loader = Gtk.gdk_pixbuf_loader_new();
      Gtk.gdk_pixbuf_loader_write(loader, picture, (nuint)picture.Length, out var error);
      Gtk.gdk_pixbuf_loader_close(loader, out var second);
      if (error != Ptr.Zero) { Gtk.g_error_free(error); }
      if (second != Ptr.Zero) { Gtk.g_error_free(second); }
      var pixels = Gtk.gdk_pixbuf_loader_get_pixbuf(loader);
      if (pixels != Ptr.Zero) { Gtk.gtk_window_set_icon(window, pixels); }
      Gtk.g_object_unref(loader);
    }

    private static string UrlOf(Ptr action) { return Gtk.Text(Gtk.webkit_uri_request_get_uri(Gtk.webkit_navigation_action_get_request(action))); }

    // There is one window: what is for a new one is shown in it, or in the browser.
    private void OpenNew(Ptr action) {
      bool byUser = Gtk.webkit_navigation_action_is_user_gesture(action) != 0;
      var url = UrlOf(action);
      if (owner.MayGo(url, byUser) && byUser) { Gtk.webkit_web_view_load_uri(view, url); }
    }

    // 0: the page, or a frame in it, goes somewhere. 1: a link to a new window. 2: an answer has come.
    private int Decide(Ptr _, Ptr decision, int type, Ptr data) {
      if (type == 2) { return 0; }
      bool stays = false;
      Gtk.Safely(() => {
        var action = Gtk.webkit_navigation_policy_decision_get_navigation_action(decision);
        if (type == 1) { OpenNew(action); return; }
        // Only a link is a reason to open the browser: not a frame that loads while somebody clicks.
        stays = owner.MayGo(UrlOf(action), Gtk.webkit_navigation_action_is_user_gesture(action) != 0
                                           && Gtk.webkit_navigation_action_get_navigation_type(action) == 0);
      });
      if (stays) { return 0; }
      Gtk.webkit_policy_decision_ignore(decision);
      return 1;
    }

    // ---- requests of the page

    public void Answer(Ptr request) {
      var read = new Request {
        verb = Gtk.Text(Gtk.webkit_uri_scheme_request_get_http_method(request)), url = Gtk.Text(Gtk.webkit_uri_scheme_request_get_uri(request))
      };
      var headers = Gtk.webkit_uri_scheme_request_get_http_headers(request);
      if (headers != Ptr.Zero) {
        var iterator = new Ptr[4];
        var pinned = GCHandle.Alloc(iterator, GCHandleType.Pinned);
        try {
          Gtk.soup_message_headers_iter_init(iterator, headers);
          while (Gtk.soup_message_headers_iter_next(iterator, out var name, out var value) != 0) {
            read.headers.Add(new(Gtk.Text(name), Gtk.Text(value)));
          }
        } finally { pinned.Free(); }
      }
      if (!owner.MayAsk(read)) { Platform.Refused(read); Finish(request, new Answer { status = 403 }); return; }
      bool isSafe = Bodies.IsBytes(read);
      if (read.verb != "GET" && read.verb != "HEAD") {
        if (!isSafe) {
          Platform.Log("Plus.Desktop: a worker cannot send a body with WebKitGTK, only pages can: " + read.verb + " " + read.url);
          Finish(request, new Answer { status = 501 });
          return;
        }
        read.body = Read(Gtk.webkit_uri_scheme_request_get_http_body(request));
      }
      Gtk.g_object_ref(request);
      owner.Ask(read, answer => Platform.Here.Post(() => {
        try { if (!isGone) { Finish(request, answer); } } finally { Gtk.g_object_unref(request); }
      }));
    }

    private static byte[] Read(Ptr stream) {
      if (stream == Ptr.Zero) { return System.Array.Empty<byte>(); }
      var all = new System.IO.MemoryStream();
      var buffer = new byte[65536];
      while (true) {
        nint count = Gtk.g_input_stream_read(stream, buffer, (nuint)buffer.Length, Ptr.Zero, out var error);
        if (error != Ptr.Zero) { Gtk.g_error_free(error); }
        if (count <= 0) { break; }
        all.Write(buffer, 0, (int)count);
      }
      Gtk.g_object_unref(stream);
      return all.ToArray();
    }

    private static void Finish(Ptr request, Answer answer) {
      var bytes = Gtk.g_bytes_new(answer.body, (nuint)answer.body.Length);
      var stream = Gtk.g_memory_input_stream_new_from_bytes(bytes);
      Gtk.g_bytes_unref(bytes);
      var response = Gtk.webkit_uri_scheme_response_new(stream, answer.body.Length);
      Gtk.g_object_unref(stream);
      Gtk.webkit_uri_scheme_response_set_status(response, (uint)answer.status, null);
      var headers = Gtk.soup_message_headers_new(1);
      foreach (var header in answer.headers) { Gtk.soup_message_headers_append(headers, header.Key, header.Value); }
      Gtk.webkit_uri_scheme_response_set_http_headers(response, headers);   // it belongs to the response now
      var type = answer.Header("Content-Type");
      if (type != null) { Gtk.webkit_uri_scheme_response_set_content_type(response, type); }
      Gtk.webkit_uri_scheme_request_finish_with_response(request, response);
      Gtk.g_object_unref(response);
    }

    // ---- what the program wants

    public void Close() { if (!isGone) { Gtk.gtk_widget_destroy(window); } }
    public void SetTitle(string title) { Gtk.gtk_window_set_title(window, title); }

    public void Resize(int width, int height) {
      if (settings.resizable) { Gtk.gtk_window_resize(window, width, height); } else { Gtk.gtk_widget_set_size_request(view, width, height); }
    }

    public void Reshape(Shape shape) {
      if (shape == Shape.Fullscreen) { Gtk.gtk_window_fullscreen(window); return; }
      Gtk.gtk_window_unfullscreen(window);
      if (shape == Shape.Maximized) { Gtk.gtk_window_maximize(window); } else { Gtk.gtk_window_unmaximize(window); }
    }

    public void Minimize() { Gtk.gtk_window_iconify(window); }
    public void Focus() { Gtk.gtk_window_present(window); }
    public void Load(string url) { Gtk.webkit_web_view_load_uri(view, url); }

    public void Run(string script) {
      Gtk.webkit_web_view_evaluate_javascript(view, script, -1, Ptr.Zero, Ptr.Zero, Ptr.Zero, Ptr.Zero, Ptr.Zero);
    }

    public void Choose(Dialog wanted) {
      var dialog = Gtk.gtk_file_chooser_native_new(wanted.title == "" ? settings.title : wanted.title, window,
        wanted.what == Choice.NewFile ? 1 : wanted.what == Choice.Folder ? 2 : 0, Ptr.Zero, Ptr.Zero);
      Gtk.gtk_native_dialog_set_modal(dialog, 1);
      if (wanted.what == Choice.Files) { Gtk.gtk_file_chooser_set_select_multiple(dialog, 1); }
      if (wanted.what == Choice.NewFile) {
        Gtk.gtk_file_chooser_set_do_overwrite_confirmation(dialog, 1);
        Gtk.gtk_file_chooser_set_current_name(dialog, wanted.name);
      }
      if (wanted.folder != "") { Gtk.gtk_file_chooser_set_current_folder(dialog, System.IO.Path.GetFullPath(wanted.folder)); }
      foreach (var filter in wanted.filters) {
        var made = Gtk.gtk_file_filter_new();
        Gtk.gtk_file_filter_set_name(made, filter.Key);
        foreach (var ending in filter.Value) { Gtk.gtk_file_filter_add_pattern(made, "*." + InAnyCase(ending)); }
        Gtk.gtk_file_chooser_add_filter(dialog, made);
      }
      OnResponse answer = null;
      answer = (_, response, _) => Gtk.Safely(() => {
        var paths = response == -3 ? PathsOf(dialog) : System.Array.Empty<string>();
        dialogs.Remove(dialog);
        Gtk.gtk_native_dialog_destroy(dialog);
        Platform.Here.Post(() => { Gtk.g_object_unref(dialog); kept.Remove(answer); });   // not while it is still in its own signal
        wanted.done(paths);
      });
      On(dialog, "response", answer);
      dialogs.Add(dialog);
      Gtk.gtk_native_dialog_show(dialog);
    }

    // "png" as a pattern: "[pP][nN][gG]".
    private static string InAnyCase(string ending) {
      var pattern = new System.Text.StringBuilder();
      foreach (char c in ending) {
        if (char.IsAsciiLetter(c)) { pattern.Append('[').Append(char.ToLowerInvariant(c)).Append(char.ToUpperInvariant(c)).Append(']'); } else { pattern.Append(c); }
      }
      return pattern.ToString();
    }

    private static string[] PathsOf(Ptr dialog) {
      var paths = new List<string>();
      var list = Gtk.gtk_file_chooser_get_filenames(dialog);
      for (var node = list; node != Ptr.Zero; node = Marshal.ReadIntPtr(node, Ptr.Size)) {   // { data, next }
        var path = Marshal.ReadIntPtr(node);
        paths.Add(Gtk.Text(path));
        Gtk.g_free(path);
      }
      Gtk.g_slist_free(list);
      return paths.ToArray();
    }
  }
}
