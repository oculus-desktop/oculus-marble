/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// The Tokyo desktop theme: flat, square corners, no shadows. A widget whose own style sheet has shadows, rounded
// corners, gradients or fixed colours gives rules to lay over it here. They are loaded only while the theme is Tokyo,
// which is what GTK's theme name says (as Granite tells it), so under Watson nothing is different. The colours are the
// Tokyo stylesheet's own, light and dark.
namespace Marble.Tokyo {
    private GenericArray<Gtk.CssProvider>? sheets = null;
    /** Whether the theme is Tokyo, for what is drawn in code */
    internal bool active = false;

    internal void add_rules (string rules) {
        var display = Gdk.Display.get_default ();
        if (display == null) {
            return;
        }
        var settings = Gtk.Settings.get_for_display (display);
        if (sheets == null) {
            sheets = new GenericArray<Gtk.CssProvider> ();
            active = is_tokyo (settings);
            settings.notify["gtk-theme-name"].connect (follow);
        }
        var sheet = new Gtk.CssProvider ();
        sheet.load_from_string (rules);
        sheets.add (sheet);
        if (active) {
            load (display, sheet);
        }
    }

    private bool is_tokyo (Gtk.Settings settings) {
        var name = settings.gtk_theme_name;
        return name != null && name.has_suffix ("-tokyo");
    }

    // Above every sheet of Marble's own
    private void load (Gdk.Display display, Gtk.CssProvider sheet) {
        Gtk.StyleContext.add_provider_for_display (display, sheet, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 2);
    }

    private void follow (Object settings, ParamSpec property) {
        var tokyo = is_tokyo ((Gtk.Settings) settings);
        if (tokyo == active) {
            return;
        }
        active = tokyo;
        var display = Gdk.Display.get_default ();
        for (uint i = 0; i < sheets.length; i++) {
            if (tokyo) {
                load (display, sheets[i]);
            } else {
                Gtk.StyleContext.remove_provider_for_display (display, sheets[i]);
            }
        }
    }
}
