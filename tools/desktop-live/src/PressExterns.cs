// The hands of a user, for the test: chooses items of menus, presses keys, and closes windows, with the functions of each system.
// All of it on the thread of the windows. This file is part of the test and not of the package.
namespace Live {
  using System.Collections.Generic;
  using System.Runtime.InteropServices;
  using Plus.DesktopNative;
  using Ptr = System.IntPtr;

  public static class PressExterns {
    // What a system can do. "" when it is not there.
    private abstract class Hands {
      public abstract string Choose(string window, string item);   // an item of the menu; "ok" or ""
      public abstract string Look(string window, string item);     // "enabled ticked", in words
      public abstract string Key(string window, char letter);      // Ctrl or Cmd and the letter
      public abstract string Close(string window);                 // the button for it
      public abstract string IsShown(string window);               // "yes" or "no"
    }

    private static readonly Hands hands = System.OperatingSystem.IsWindows() ? new OnWindows() : System.OperatingSystem.IsMacOS() ? new OnMac() : new OnLinux();

    public static Dafny.ISequence<Dafny.Rune> Press(Dafny.ISequence<Dafny.Rune> how, Dafny.ISequence<Dafny.Rune> window, Dafny.ISequence<Dafny.Rune> item) {
      string what = Plus.Interop.ToNet(how), where = Plus.Interop.ToNet(window), which = Plus.Interop.ToNet(item);
      var done = new System.Threading.Tasks.TaskCompletionSource<string>(System.Threading.Tasks.TaskCreationOptions.RunContinuationsAsynchronously);
      Platform.Here.Post(() => {
        try {
          done.SetResult(what switch {
            "choose" => hands.Choose(where, which), "look" => hands.Look(where, which), "key" => hands.Key(where, which[0]),
            "close" => hands.Close(where), _ => hands.IsShown(where)
          });
        } catch (System.Exception e) { done.SetResult(e.ToString()); }
      });
      return Plus.Interop.ToDafny(done.Task.Wait(10000) ? done.Task.Result : "no answer");
    }

    private static string Say(bool enabled, bool ticked) { return (enabled ? "enabled" : "disabled") + (ticked ? " ticked" : ""); }

    private sealed class OnLinux : Hands {
      private const string Gtk3 = "libgtk-3.so.0", Gdk = "libgdk-3.so.0";
      [DllImport(Gtk3)] private static extern Ptr gtk_window_list_toplevels();
      [DllImport(Gtk3)] private static extern Ptr gtk_window_get_title(Ptr window);
      [DllImport(Gtk3)] private static extern void gtk_window_close(Ptr window);
      [DllImport(Gtk3)] private static extern Ptr gtk_container_get_children(Ptr container);
      [DllImport(Gtk3)] private static extern Ptr gtk_bin_get_child(Ptr bin);
      [DllImport(Gtk3)] private static extern Ptr gtk_menu_item_get_label(Ptr item);
      [DllImport(Gtk3)] private static extern Ptr gtk_menu_item_get_submenu(Ptr item);
      [DllImport(Gtk3)] private static extern void gtk_menu_item_activate(Ptr item);
      [DllImport(Gtk3)] private static extern int gtk_widget_get_sensitive(Ptr widget);
      [DllImport(Gtk3)] private static extern int gtk_widget_get_visible(Ptr widget);
      [DllImport(Gtk3)] private static extern Ptr gtk_widget_get_name(Ptr widget);
      [DllImport(Gtk3)] private static extern int gtk_check_menu_item_get_active(Ptr item);
      [DllImport(Gtk3)] private static extern int gtk_accel_groups_activate(Ptr window, uint key, uint modifiers);
      [DllImport("libglib-2.0.so.0")] private static extern uint g_list_length(Ptr list);
      [DllImport("libglib-2.0.so.0")] private static extern Ptr g_list_nth_data(Ptr list, uint n);

      private static IEnumerable<Ptr> All(Ptr list) { for (uint i = 0; i < g_list_length(list); i++) { yield return g_list_nth_data(list, i); } }
      private static Ptr Window(string title) {
        foreach (var each in All(gtk_window_list_toplevels())) { if (Marshal.PtrToStringUTF8(gtk_window_get_title(each)) == title) { return each; } }
        return Ptr.Zero;
      }
      private static bool IsA(Ptr widget, string type) { return Marshal.PtrToStringUTF8(gtk_widget_get_name(widget)) == type; }
      private static Ptr Find(Ptr menu, string title) {
        foreach (var each in All(gtk_container_get_children(menu))) {
          if (IsA(each, "GtkSeparatorMenuItem")) { continue; }
          var inside = gtk_menu_item_get_submenu(each);
          if (inside == Ptr.Zero) { if (Marshal.PtrToStringUTF8(gtk_menu_item_get_label(each)) == title) { return each; } continue; }
          var found = Find(inside, title);
          if (found != Ptr.Zero) { return found; }
        }
        return Ptr.Zero;
      }
      private static Ptr Item(string window, string title) {
        foreach (var each in All(gtk_container_get_children(gtk_bin_get_child(Window(window))))) { if (IsA(each, "GtkMenuBar")) { return Find(each, title); } }
        return Ptr.Zero;
      }
      public override string Choose(string window, string item) {
        var it = Item(window, item);
        if (it == Ptr.Zero) { return ""; }
        if (gtk_widget_get_sensitive(it) != 0) { gtk_menu_item_activate(it); }
        return "ok";
      }
      public override string Look(string window, string item) {
        var it = Item(window, item);
        return it == Ptr.Zero ? "" : Say(gtk_widget_get_sensitive(it) != 0, IsA(it, "GtkCheckMenuItem") && gtk_check_menu_item_get_active(it) != 0);
      }
      public override string Key(string window, char letter) { return gtk_accel_groups_activate(Window(window), char.ToLowerInvariant(letter), 4) != 0 ? "ok" : ""; }
      public override string Close(string window) { gtk_window_close(Window(window)); return "ok"; }
      public override string IsShown(string window) { return gtk_widget_get_visible(Window(window)) != 0 ? "yes" : "no"; }
    }

    private sealed class OnMac : Hands {
      private static Ptr App => Mac.Do(Mac.Class("NSApplication"), "sharedApplication");
      private static Ptr Window(string title) {
        var all = Mac.Do(App, "windows");
        for (long i = 0; i < (long)Mac.Do(all, "count"); i++) {
          var each = Mac.Do(all, "objectAtIndex:", (Ptr)i);
          if (Mac.FromText(Mac.Do(each, "title")) == title) { return each; }
        }
        return Ptr.Zero;
      }
      private static (Ptr menu, long place) Find(Ptr menu, string title) {
        for (long i = 0; i < (long)Mac.Do(menu, "numberOfItems"); i++) {
          var item = Mac.Do(menu, "itemAtIndex:", (Ptr)i);
          var inside = Mac.Do(item, "submenu");
          if (inside == Ptr.Zero) { if (Mac.FromText(Mac.Do(item, "title")) == title) { return (menu, i); } continue; }
          var found = Find(inside, title);
          if (found.menu != Ptr.Zero) { return found; }
        }
        return (Ptr.Zero, 0);
      }
      public override string Choose(string window, string item) {
        var (menu, place) = Find(Mac.Do(App, "mainMenu"), item);
        if (menu == Ptr.Zero) { return ""; }
        Mac.Do(menu, "performActionForItemAtIndex:", (Ptr)place);
        return "ok";
      }
      public override string Look(string window, string item) {
        var (menu, place) = Find(Mac.Do(App, "mainMenu"), item);
        if (menu == Ptr.Zero) { return ""; }
        var it = Mac.Do(menu, "itemAtIndex:", (Ptr)place);
        return Say(Mac.Is(it, "isEnabled"), (long)Mac.Do(it, "state") == 1);
      }
      [DllImport("/usr/lib/libobjc.A.dylib", EntryPoint = "objc_msgSend")] private static extern Ptr SendKey(
        Ptr it, Ptr name, nint type, Mac.Size place, nint flags, double time, nint window, Ptr context, Ptr letters, Ptr plain, byte again, ushort code);
      public override string Key(string window, char letter) {
        var text = Mac.Text(char.ToLowerInvariant(letter).ToString());
        var press = SendKey(Mac.Class("NSEvent"),
          Mac.Name("keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:"),
          10, default, 1 << 20, 0, 0, Ptr.Zero, text, text, 0, 40);
        return Mac.Do(Mac.Do(App, "mainMenu"), "performKeyEquivalent:", press) != Ptr.Zero ? "ok" : "";
      }
      public override string Close(string window) { Mac.Do(Window(window), "performClose:", Ptr.Zero); return "ok"; }
      public override string IsShown(string window) { return Mac.Is(Window(window), "isVisible") ? "yes" : "no"; }
    }

    private sealed class OnWindows : Hands {
      [DllImport("user32", CharSet = CharSet.Unicode)] private static extern Ptr FindWindowW(string type, string title);
      [DllImport("user32")] private static extern Ptr GetMenu(Ptr window);
      [DllImport("user32")] private static extern Ptr GetSubMenu(Ptr menu, int place);
      [DllImport("user32")] private static extern int GetMenuItemCount(Ptr menu);
      [DllImport("user32")] private static extern uint GetMenuItemID(Ptr menu, int place);
      [DllImport("user32")] private static extern uint GetMenuState(Ptr menu, uint id, uint flags);
      [DllImport("user32", CharSet = CharSet.Unicode)] private static extern int GetMenuStringW(Ptr menu, uint id, System.Text.StringBuilder text, int most, uint flags);
      [DllImport("user32")] private static extern int IsWindowVisible(Ptr window);
      [DllImport("user32")] private static extern void keybd_event(byte code, byte scan, uint flags, Ptr extra);

      private static Ptr Window(string title) { return FindWindowW("PlusWindow", title); }
      private static uint Find(Ptr menu, string title) {
        for (int i = 0; i < GetMenuItemCount(menu); i++) {
          var inside = GetSubMenu(menu, i);
          if (inside != Ptr.Zero) {
            uint found = Find(inside, title);
            if (found != 0) { return found; }
            continue;
          }
          var text = new System.Text.StringBuilder(200);
          GetMenuStringW(menu, (uint)i, text, 200, 0x400);
          if (text.ToString().Split('\t')[0] == title) { return GetMenuItemID(menu, i); }
        }
        return 0;
      }
      public override string Choose(string window, string item) {
        uint id = Find(GetMenu(Window(window)), item);
        if (id == 0) { return ""; }
        Win.PostMessageW(Window(window), 0x111, (Ptr)id, Ptr.Zero);
        return "ok";
      }
      public override string Look(string window, string item) {
        var menu = GetMenu(Window(window));
        uint id = Find(menu, item);
        if (id == 0) { return ""; }
        uint state = GetMenuState(menu, id, 0);
        return Say((state & 3) == 0, (state & 8) != 0);
      }
      public override string Key(string window, char letter) {   // real ones, to the page, which has the focus
        Win.SetForegroundWindow(Window(window));
        byte code = (byte)char.ToUpperInvariant(letter);
        keybd_event(0x11, 0, 0, Ptr.Zero); keybd_event(code, 0, 0, Ptr.Zero); keybd_event(code, 0, 2, Ptr.Zero); keybd_event(0x11, 0, 2, Ptr.Zero);
        return "ok";
      }
      public override string Close(string window) { Win.PostMessageW(Window(window), 0x10, Ptr.Zero, Ptr.Zero); return "ok"; }
      public override string IsShown(string window) { return IsWindowVisible(Window(window)) != 0 ? "yes" : "no"; }
    }
  }
}
