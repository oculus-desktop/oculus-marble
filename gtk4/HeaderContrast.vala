/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

namespace Marble {
    /**
     * Under Stained Glass the header bar is see-through, so what reads on it depends on what is behind the window.
     * The shell can see that and says whether light or dark text is better; the window gets `glass-light-text`
     * or `glass-dark-text` to match (see `Brand.css`). Under Watson, or with another shell, neither is set.
     */
    internal class HeaderContrast : Object {
        /** How solid the brand colour is, and how much darker: the values of Granite's Glass stylesheet. */
        private const double OPACITY = 0.6;
        private const double SHADE = 0.08;

        private const string NAMESPACE = "io.elementary.settings-daemon.interface";

        private weak Gtk.Window window;
        private Brand brand;
        private Wayland.ContrastWatch? watch = null;
        private DBusProxy? portal = null;
        private bool stained_glass = false;

        public HeaderContrast (Gtk.Window window, Brand brand) {
            this.window = window;
            this.brand = brand;

            window.map.connect (start);
            ((Gtk.Widget) window).unrealize.connect (() => watch = null);
            Adw.StyleManager.get_default ().notify["dark"].connect (update);
            Adw.StyleManager.get_default ().notify["high-contrast"].connect (update);

            try {
                portal = new DBusProxy.for_bus_sync (
                    BusType.SESSION, DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, null,
                    "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings"
                );
                portal.g_signal.connect (setting_changed);
                var reply = portal.call_sync ("Read", new Variant ("(ss)", NAMESPACE, "theme"), DBusCallFlags.NONE, 1000);
                var value = reply.get_child_value (0).get_variant ();
                if (value.is_of_type (VariantType.VARIANT)) {
                    value = value.get_variant ();
                }
                stained_glass = is_stained_glass (value);
            } catch (Error e) {
                debug ("No theme setting to follow: %s", e.message);
            }
        }

        private static bool is_stained_glass (Variant theme) {
            return theme.is_of_type (VariantType.STRING) && theme.get_string () == "stained-glass";
        }

        private void setting_changed (string? sender, string signal_name, Variant parameters) {
            if (signal_name != "SettingChanged") {
                return;
            }
            if (parameters.get_child_value (0).get_string () == NAMESPACE && parameters.get_child_value (1).get_string () == "theme") {
                stained_glass = is_stained_glass (parameters.get_child_value (2).get_variant ());
                update ();
            }
        }

        private static Gtk.Widget? find_header (Gtk.Widget widget) {
            if (widget.get_css_name () == "headerbar") {
                return widget;
            }
            for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
                var found = find_header (child);
                if (found != null) {
                    return found;
                }
            }
            return null;
        }

        private void start () {
            if (watch == null) {
                var header = find_header (window);
                if (header == null) {
                    return;
                }
                watch = Wayland.ContrastWatch.create (header, answered);
            }
            // The header has no size before the window's first frame
            window.add_tick_callback (() => {
                update ();
                return Source.REMOVE;
            });
        }

        private void answered (bool dark_text) {
            if (!stained_glass) {
                return;
            }
            window.remove_css_class (dark_text ? "glass-light-text" : "glass-dark-text");
            window.add_css_class (dark_text ? "glass-dark-text" : "glass-light-text");
        }

        private void update () {
            if (!stained_glass) {
                window.remove_css_class ("glass-light-text");
                window.remove_css_class ("glass-dark-text");
            }
            if (watch == null) {
                return;
            }

            var style = Adw.StyleManager.get_default ();
            var colour = Gdk.RGBA ();
            colour.parse (brand.primary (style.dark));
            var solid = style.high_contrast || !stained_glass;
            var shade = solid ? 1.0 : 1.0 - SHADE;
            watch.set_glass (colour.red * shade, colour.green * shade, colour.blue * shade, solid ? 1.0 : OPACITY);
        }
    }
}
