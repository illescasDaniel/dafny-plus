#!/usr/bin/env python3
# The two services of a desktop that Plus.Desktop talks to on Linux, for the test in a session without one: it prints the notifications, and the
# icons next to the clock. Needs python3-dbus and python3-gi. Run it with dbus-run-session, before the program.
import dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
class Notes(dbus.service.Object):
    @dbus.service.method("org.freedesktop.Notifications", in_signature="", out_signature="as")
    def GetCapabilities(self): return ["body", "body-markup"]
    @dbus.service.method("org.freedesktop.Notifications", in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, id, icon, title, body, actions, hints, time):
        print("NOTIFICATION", repr(str(app)), repr(str(title)), repr(str(body)), flush=True); return 1
class Watcher(dbus.service.Object):
    @dbus.service.method("org.kde.StatusNotifierWatcher", in_signature="s", sender_keyword="sender")
    def RegisterStatusNotifierItem(self, path, sender=None):
        print("TRAY", path, flush=True)
        def look():
            item = bus.get_object(sender, path)
            p = dbus.Interface(item, "org.freedesktop.DBus.Properties")
            get = lambda k: p.Get("org.kde.StatusNotifierItem", k)
            def ok(v): print("TRAY", {str(k): str(x) for k, x in v.items() if k in ("Title", "Status", "Menu", "IconName")}, flush=True)
            p.GetAll("org.kde.StatusNotifierItem", reply_handler=ok, error_handler=lambda e: print("TRAY error", e, flush=True))
            return False
        GLib.timeout_add(300, look)
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, i, k): return dbus.Boolean(True) if k != "ProtocolVersion" else dbus.Int32(0)
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, i): return {"IsStatusNotifierHostRegistered": dbus.Boolean(True), "ProtocolVersion": dbus.Int32(0)}
n1 = dbus.service.BusName("org.freedesktop.Notifications", bus); n2 = dbus.service.BusName("org.kde.StatusNotifierWatcher", bus)
a = Notes(bus, "/org/freedesktop/Notifications"); b = Watcher(bus, "/StatusNotifierWatcher")
GLib.timeout_add_seconds(100, lambda: GLib.MainLoop().quit())
GLib.MainLoop().run()
