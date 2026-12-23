#!/usr/bin/python3 -I
"""Real key events into a headless mutter, through its RemoteDesktop service, so a test sees what a person's keyboard does
(a test that calls a widget's function directly cannot: GTK does not count a bare Tab as a valid accelerator, for one).

Run it under the same session bus as the compositor (dbus-run-session) and keep it alive while it types: the compositor
closes the session when this process exits.

usage: send-keys.py "wait 7" "chord Control_L End" "key y" "wait 2" "key Tab" "chord Control_L s"
steps: wait <seconds> | key <name> | chord <modifier> <name>... | run <command...>
       | move <dx> <dy> (the pointer, relative; move -5000 -5000 first to start at the screen's corner) | click (left button)
names: Control_L Alt_L Shift_L Tab Escape Return End Home BackSpace Up Down Left Right space, a single letter or digit
"""
import subprocess, sys, time
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

NAMES = {"Control_L": 0xffe3, "Alt_L": 0xffe9, "Shift_L": 0xffe1, "Tab": 0xff09, "Escape": 0xff1b, "Return": 0xff0d,
         "End": 0xff57, "Home": 0xff50, "BackSpace": 0xff08, "Up": 0xff52, "Down": 0xff54, "Left": 0xff51,
         "Right": 0xff53, "space": 0x20}

def keysym(name):
    if name in NAMES:
        return NAMES[name]
    if len(name) == 1:
        return ord(name)
    raise SystemExit("unknown key: " + name)

bus = Gio.bus_get_sync(Gio.BusType.SESSION)
RD = "org.gnome.Mutter.RemoteDesktop"
session = None
for _ in range(40):
    try:
        session = bus.call_sync(RD, "/org/gnome/Mutter/RemoteDesktop", RD, "CreateSession", None,
                                GLib.VariantType("(o)"), 0, -1).unpack()[0]
        break
    except GLib.Error:
        time.sleep(0.25)
if session is None:
    raise SystemExit("mutter's RemoteDesktop service is not on this session bus")
bus.call_sync(RD, session, RD + ".Session", "Start", None, None, 0, -1)

def sym(name, down):
    bus.call_sync(RD, session, RD + ".Session", "NotifyKeyboardKeysym", GLib.Variant("(ub)", (keysym(name), down)),
                  None, 0, -1)

def key(name):
    sym(name, True)
    sym(name, False)
    time.sleep(0.15)

for step in sys.argv[1:]:
    words = step.split()
    if words[0] == "wait":
        time.sleep(float(words[1]))
    elif words[0] == "key":
        key(words[1])
    elif words[0] == "chord":
        sym(words[1], True)
        for name in words[2:]:
            key(name)
        sym(words[1], False)
    elif words[0] == "move":
        # In steps, so each move arrives as its own event
        dx, dy = float(words[1]), float(words[2])
        n = max(1, int(max(abs(dx), abs(dy)) // 200) + 1)
        for _ in range(n):
            bus.call_sync(RD, session, RD + ".Session", "NotifyPointerMotionRelative", GLib.Variant("(dd)", (dx / n, dy / n)),
                          None, 0, -1)
            time.sleep(0.05)
        time.sleep(0.2)
    elif words[0] == "click":
        for down in (True, False):
            bus.call_sync(RD, session, RD + ".Session", "NotifyPointerButton", GLib.Variant("(ib)", (0x110, down)),
                          None, 0, -1)
            time.sleep(0.08)
        time.sleep(0.2)
    elif words[0] == "run":
        subprocess.run(words[1:])
    else:
        raise SystemExit("unknown step: " + step)
