#!/usr/bin/env python3
# SPDX-License-Identifier: LGPL-3.0-or-later
"""Run a command as the Oculus desktop sets a theme up, on the session bus it is started on:

  desktop.py <watson|stained-glass|tokyo> <light|dark> <command> [args...]

It answers the settings portal with the stylesheet, fonts, icons, color scheme, accent color and theme name, which is
where GTK (on Wayland only), Granite and Marble read them on the desktop."""
import os
import subprocess
import sys

from gi.repository import Gio, GLib

theme, mode, command = sys.argv[1], sys.argv[2], sys.argv[3:]
dark = mode == "dark"
stylesheet = "io.elementary.stylesheet.blueberry" + {"watson": "", "stained-glass": "-glass", "tokyo": "-tokyo"}[theme]
font = "JetBrains Mono 9" if theme == "tokyo" else "Inter 9"

SETTINGS = {
    "org.freedesktop.appearance": {
        "color-scheme": GLib.Variant("u", 1 if dark else 2),
        "accent-color": GLib.Variant("(ddd)", (0x36 / 255, 0x89 / 255, 0xe6 / 255)),
    },
    "io.elementary.settings-daemon.interface": {"theme": GLib.Variant("s", theme)},
    # On Wayland, GTK takes these from the portal too
    "org.gnome.desktop.interface": {
        "gtk-theme": GLib.Variant("s", stylesheet), "font-name": GLib.Variant("s", font),
        "icon-theme": GLib.Variant("s", "elementary"), "cursor-theme": GLib.Variant("s", "elementary"),
        "cursor-blink": GLib.Variant("b", False), "enable-animations": GLib.Variant("b", False),
    },
}

XML = """<node><interface name="org.freedesktop.portal.Settings">
  <method name="Read"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
  <method name="ReadOne"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
  <method name="ReadAll"><arg type="as" direction="in"/><arg type="a{sa{sv}}" direction="out"/></method>
  <property name="version" type="u" access="read"/>
</interface></node>"""


def call(connection, sender, path, interface, method, parameters, invocation):
    if method == "ReadAll":
        return invocation.return_value(GLib.Variant("(a{sa{sv}})", (SETTINGS,)))
    namespace, key = parameters.unpack()
    value = SETTINGS.get(namespace, {}).get(key)
    if value is None:
        return invocation.return_dbus_error("org.freedesktop.portal.Error.NotFound", "Requested setting not found")
    # Read, the older method, wraps the value once more
    invocation.return_value(GLib.Variant("(v)", (GLib.Variant("v", value) if method == "Read" else value,)))


loop = GLib.MainLoop()
status = [1]
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
bus.register_object("/org/freedesktop/portal/desktop", Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0],
                    call, lambda *a: GLib.Variant("u", 2), None)


def owned(connection, name):
    process = subprocess.Popen(command)

    def exited(pid, wait_status):
        status[0] = os.waitstatus_to_exitcode(wait_status)
        loop.quit()

    GLib.child_watch_add(GLib.PRIORITY_DEFAULT, process.pid, exited)


Gio.bus_own_name_on_connection(bus, "org.freedesktop.portal.Desktop", Gio.BusNameOwnerFlags.NONE, owned,
                               lambda *a: sys.exit("the settings portal name is taken: run on a private session bus"))
loop.run()
sys.exit(status[0])
