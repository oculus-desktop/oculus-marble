/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Marble.NavigationBar and Breadcrumbs in a window, for trying them by hand:
//   navigation-example [--files]
// or one of them alone at the reference programs' sizes, saved as a picture:
//   navigation-example --state=rest|page|focus|loading|hover|crumbs|shrunk --shot=FILE
// SCHEME=dark for the dark colours; ELEMENTARY=1 for the elementary stylesheet alone

private class Example : Gtk.Application {
    private string state = "";
    private string? shot = null;
    private bool files = false;
    private Marble.NavigationBar bar;
    private Marble.Breadcrumbs crumbs;
    private Gtk.Window window;
    private Gtk.Widget canvas;

    public Example (string[] args) {
        Object (flags: ApplicationFlags.NON_UNIQUE);
        foreach (unowned var arg in args[1:]) {
            if (arg == "--files") {
                files = true;
            } else if (arg.has_prefix ("--state=")) {
                state = arg.substring (8);
            } else if (arg.has_prefix ("--shot=")) {
                shot = arg.substring (7);
            }
        }
    }

    private static Marble.Crumb crumb (string label, string? icon = null) {
        return new Marble.Crumb (label, icon == null ? null : new ThemedIcon (icon));
    }

    public override void activate () {
        var settings = Gtk.Settings.get_default ();
        // The file manager hints slightly, without rounding the letters' widths
        if (state == "crumbs" || state == "shrunk") {
            settings.gtk_xft_antialias = 1;
            settings.gtk_xft_hinting = 1;
            settings.gtk_xft_hintstyle = "hintslight";
            settings.gtk_font_rendering = Gtk.FontRendering.MANUAL;
            settings.gtk_hint_font_metrics = false;
        }
        var dark = Environment.get_variable ("SCHEME") == "dark";
        if (Environment.get_variable ("ELEMENTARY") == null) {
            Adw.init ();
            Granite.init ();
            Adw.StyleManager.get_default ().color_scheme = dark ? Adw.ColorScheme.FORCE_DARK
                                                                : Adw.ColorScheme.FORCE_LIGHT;
            settings.gtk_interface_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        } else {
            settings.gtk_application_prefer_dark_theme = dark;
        }

        crumbs = new Marble.Breadcrumbs ();
        if (state == "shrunk") {
            crumbs.set_crumbs ({ crumb ("home", "go-home-symbolic"), crumb ("Alpha project folder"),
                                 crumb ("Bravo collection of things"), crumb ("Charlie"),
                                 crumb ("Delta archive with a long name") });
        } else {
            crumbs.set_crumbs ({ crumb ("home", "go-home-symbolic"), crumb ("Documents", "folder-documents-symbolic"),
                                 crumb ("Travel"), crumb ("Tickets") });
        }
        crumbs.activated.connect (on_crumb);

        bar = new Marble.NavigationBar () {
            placeholder = "Search for websites, bookmarks, and open tabs",
            search_placeholder = "Search or Type Path"
        };

        window = new Gtk.Window () { application = this };
        if (shot == null || state == "window") {
            build_window ();
        } else {
            build_canvas (dark);
        }
        window.present ();
        if (shot != null) {
            Timeout.add (600, save);
        }
    }

    // Suggestions as the browser lists them
    private static Gtk.Widget rows () {
        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        string[] titles = { "xlocal — DuckDuckGo Search Suggestion", "local chat — DuckDuckGo Search Suggestion",
                            "Bing", "DuckDuckGo", "Google" };
        string[] urls = { "", "", "https://www.bing.com/search?q=xlocal", "https://duckduckgo.com/?q=xlocal&kd=-1",
                          "https://www.google.com/search?q=xlocal" };
        for (int i = 0; i < titles.length; i++) {
            var row = new Gtk.Grid () { column_spacing = 6, height_request = urls[i] == "" ? 34 : 50 };
            row.attach (new Gtk.Image.from_icon_name ("web-browser-symbolic") {
                pixel_size = 16, margin_start = 18, valign = urls[i] == "" ? Gtk.Align.CENTER : Gtk.Align.START,
                margin_top = urls[i] == "" ? 0 : 7
            }, 0, 0);
            var text = new Gtk.Box (Gtk.Orientation.VERTICAL, 2) { valign = Gtk.Align.CENTER, vexpand = true };
            text.append (new Gtk.Label (titles[i]) { xalign = 0, ellipsize = Pango.EllipsizeMode.END });
            if (urls[i] != "") {
                var url = new Gtk.Label (urls[i]) { xalign = 0 };
                url.add_css_class ("dim-label");
                url.add_css_class ("caption");
                text.append (url);
            }
            row.attach (text, 1, 0);
            box.append (row);
        }
        return box;
    }

    private void on_crumb (int index, Gdk.ModifierType modifiers) {
        Marble.Crumb[] kept = {};
        for (int i = 0; i <= index; i++) {
            kept += crumbs.get_crumb (i);
        }
        crumbs.set_crumbs (kept);
    }

    private void build_window () {
        if (files) {
            bar.content = crumbs;
            bar.left_icon_name = "system-search-symbolic";
            bar.left_tooltip = "Search";
            bar.left_activated.connect (bar.start_search);
            bar.select_all_on_click = false;
            bar.keep_buttons_while_editing = true;
            bar.address = "/home/user/Documents/Travel/Tickets";
        } else {
            bar.left_tooltip = "Site Menu";
            bar.address = "http://127.0.0.1:8765/";
            bar.content = new Gtk.Label ("Not Secure — 127.0.0.1<span alpha='60%'>:8765</span>") {
                use_markup = true, ellipsize = Pango.EllipsizeMode.END
            };
        }
        var header = new Gtk.HeaderBar () { title_widget = bar };
        header.pack_start (new Gtk.Button.from_icon_name ("go-previous-symbolic"));
        header.pack_start (new Gtk.Button.from_icon_name ("go-next-symbolic"));
        header.pack_end (new Gtk.Button.from_icon_name ("open-menu-symbolic"));
        window.titlebar = header;
        canvas = window;
        window.child = new Gtk.Label ("Page") { focusable = true };
        window.set_default_size (1024, 600);
    }

    private void build_canvas (bool dark) {
        var fixed = new Gtk.Fixed ();
        fixed.add_css_class ("view");
        if (state == "crumbs" || state == "shrunk") {
            // The reference's field: 673 wide, 22 high inside its border
            crumbs.set_size_request (state == "shrunk" ? 520 : 300, 22);
            fixed.put (crumbs, 0, 4);
        } else {
            // The browser's bar in a 1024 wide window: 464×34
            bar.set_size_request (464, -1);
            if (state != "rest" && state != "focus" && state != "backdrop-focus" && state != "popover") {
                bar.content = new Gtk.Label ("Not Secure — 127.0.0.1<span alpha='60%'>:8765</span>") { use_markup = true };
                bar.loading = state == "loading";
                bar.progress = state == "loading" ? 0.11 : 0;
            } else {
                bar.can_refresh = false;
            }
            fixed.put (bar, 8, 8);
            // The reference's header colour behind it
            var behind = state.has_prefix ("backdrop") ? (dark ? "#222226" : "#fafafb") : (dark ? "#2e2e32" : "#ffffff");
            var css = new Gtk.CssProvider ();
            css.load_from_string (".canvas { background: %s; }".printf (behind));
            Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css,
                                                       Gtk.STYLE_PROVIDER_PRIORITY_USER);
            fixed.add_css_class ("canvas");
        }
        canvas = fixed;
        window.child = fixed;
        window.decorated = false;
        window.set_default_size (700, state == "popover" ? 300 : 60);
    }

    private bool save () {
        if (state == "focus") {
            bar.start_editing ();
            state = "";
            return Source.CONTINUE;
        }
        if (state == "backdrop-focus") {
            bar.start_editing ("");
            state = "backdrop";
            return Source.CONTINUE;
        }
        if (state == "backdrop") {
            bar.set_state_flags (Gtk.StateFlags.BACKDROP, false);
            state = "";
            return Source.CONTINUE;
        }
        if (state == "popover") {
            bar.suggestions.child = rows ();
            bar.start_editing ("", false);
            bar.text = "xloca";
            // As if typed, for the clear icon
            var entry = (Gtk.Entry) bar.get_first_child ().get_first_child ().get_next_sibling ().get_last_child ();
            int end = 5;
            entry.insert_text ("l", -1, ref end);
            entry.set_position (-1);
            bar.show_suggestions ();
            state = "shown";
            return Source.CONTINUE;
        }
        if (state == "hover") {
            var left = bar.get_first_child ().get_first_child ();
            left.set_state_flags (Gtk.StateFlags.PRELIGHT, false);
            state = "";
            return Source.CONTINUE;
        }
        int width = canvas.get_width (), height = canvas.get_height ();
        var snapshot = new Gtk.Snapshot ();
        new Gtk.WidgetPaintable (canvas).snapshot (snapshot, width, height);
        if (state == "shown") {
            // The popover is a surface of its own: draw it where it was put
            var popup = (Gdk.Popup) bar.suggestions.get_surface ();
            double x, y;
            bar.suggestions.get_surface_transform (out x, out y);
            snapshot.translate ({ popup.get_position_x () + (float) x, popup.get_position_y () + (float) y });
            new Gtk.WidgetPaintable (bar.suggestions).snapshot (snapshot, bar.suggestions.get_width (),
                                                               bar.suggestions.get_height ());
        }
        var texture = window.get_renderer ().render_texture (snapshot.to_node (), { { 0, 0 }, { width, height } });
        texture.save_to_png (shot);
        quit ();
        return Source.REMOVE;
    }
}

public int main (string[] args) {
    return new Example (args).run ();
}
