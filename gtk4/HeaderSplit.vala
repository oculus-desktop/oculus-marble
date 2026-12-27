/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** Keeps two header bars to their sides of the window's button layout */
private class WindowControlsFollower : Object {
    private WeakRef start_bar;
    private WeakRef end_bar;
    private Gtk.Settings settings;

    public WindowControlsFollower (Gtk.Widget? start_bar, Gtk.Widget? end_bar) {
        this.start_bar = WeakRef (start_bar);
        this.end_bar = WeakRef (end_bar);
        settings = (start_bar ?? end_bar).get_settings ();
        // A method, so that the connection ends with this object
        settings.notify["gtk-decoration-layout"].connect (on_layout_changed);
        update ();
    }

    private void on_layout_changed (ParamSpec pspec) {
        update ();
    }

    private void update () {
        // "left:right", as GtkSettings:gtk-decoration-layout documents it
        var sides = (settings.gtk_decoration_layout ?? "").split (":", 2);
        var left = sides.length > 0 ? sides[0] : "";
        var right = sides.length > 1 ? sides[1] : "";
        var start = (Gtk.Widget?) start_bar.get ();
        var end = (Gtk.Widget?) end_bar.get ();
        if (start != null) {
            start.set_property ("decoration-layout", left + ":");
        }

        if (end != null) {
            end.set_property ("decoration-layout", ":" + right);
        }
    }
}

/**
 * For a window with two header bars side by side, one over the sidebar and one over the content: gives each the
 * window buttons of its side of the system's layout, now and whenever the setting changes. ''start_bar'' gets the part
 * before the colon, ''end_bar'' the part after it; both follow right-to-left mirroring as GTK does.
 *
 * Give null for a side whose header is elsewhere: a window with several headers over its content, shown in turn,
 * calls this once for each of them.
 *
 * Both must have a ''decoration-layout'' property, as Gtk.HeaderBar and Adw.HeaderBar do, and be left showing their
 * title buttons. The following lasts as long as ''start_bar'' does, or ''end_bar'' when that is the only one.
 */
public void follow_window_controls (Gtk.Widget? start_bar, Gtk.Widget? end_bar)
    requires (start_bar != null || end_bar != null) {
    (start_bar ?? end_bar).set_data<WindowControlsFollower> ("marble-window-controls",
                                                             new WindowControlsFollower (start_bar, end_bar));
}

}
