/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {
    /**
     * The desktop theme the person chose, for the colours an app draws itself (a terminal's palette, an editor's scheme):
     * GTK's theme already styles the widgets. Read through the settings portal, so it works in a Flatpak app too, and
     * followed: `notify["name"]` fires when the person switches.
     */
    public class DesktopTheme : Object {
        public const string WATSON = "watson";
        public const string STAINED_GLASS = "stained-glass";
        public const string TOKYO = "tokyo";

        private const string NAMESPACE = "io.elementary.settings-daemon.interface";
        private const string KEY = "theme";

        private static DesktopTheme? instance = null;

        /** "watson", "stained-glass" or "tokyo": Watson where the desktop says nothing, or names a theme not known here. */
        public string name { get; private set; default = WATSON; }

        private DBusProxy? portal = null;

        public static unowned DesktopTheme get_default () {
            if (instance == null) {
                instance = new DesktopTheme ();
            }
            return instance;
        }

        public DesktopTheme () {
            try {
                portal = new DBusProxy.for_bus_sync (
                    BusType.SESSION, DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, null,
                    "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings"
                );
                portal.g_signal.connect (setting_changed);
                var reply = portal.call_sync ("Read", new Variant ("(ss)", NAMESPACE, KEY), DBusCallFlags.NONE, 1000);
                name = parse (reply.get_child_value (0).get_variant ());
            } catch (Error e) {
                debug ("No theme setting to follow: %s", e.message);
            }
        }

        private void setting_changed (string? sender, string signal_name, Variant parameters) {
            if (signal_name != "SettingChanged" || !parameters.is_of_type (new VariantType ("(ssv)"))) {
                return;
            }
            if (parameters.get_child_value (0).get_string () != NAMESPACE || parameters.get_child_value (1).get_string () != KEY) {
                return;
            }
            var value = parse (parameters.get_child_value (2).get_variant ());
            // Only a real change, so that listeners don't redraw for nothing
            if (value != name) {
                name = value;
            }
        }

        // The portal's Read wraps the value in one more variant than its SettingChanged signal does
        private static string parse (Variant wrapped) {
            var value = wrapped.is_of_type (VariantType.VARIANT) ? wrapped.get_variant () : wrapped;
            var theme = value.is_of_type (VariantType.STRING) ? value.get_string () : "";
            return theme == STAINED_GLASS || theme == TOKYO ? theme : WATSON;
        }
    }
}
