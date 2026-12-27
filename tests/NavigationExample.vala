/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Marble.NavigationBar and Breadcrumbs in a window, for trying them by hand:
//   navigation-example [--files]
// or one state of them as the reference shots have it, saved as a picture:
//   navigation-example --state=STATE --shot=FILE
// STATE: rest, focused, typing, row-sel, row-hover, loading, unfocused, press-left, press-right, empty-focused,
// crumbs, shrunk or window. SCHEME=dark for the dark colours; ACCENT=#rrggbb as the system's accent would be;
// TEXT the address shown; ELEMENTARY=1 for the elementary stylesheet alone

private class Example : Gtk.Application {
    private string state = "";
    private string? shot = null;
    private bool files = false;
    private Marble.NavigationBar bar;
    private Marble.Breadcrumbs crumbs;
    private Gtk.Window window;
    private Gtk.Widget canvas;
    private Gtk.ListBox list;
    private string address;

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
        // With SYSTEM set, a Granite application as released ones are: the theme and scheme are the system's
        if (Environment.get_variable ("SYSTEM") != null) {
            Granite.init ();
        } else if (Environment.get_variable ("ELEMENTARY") == null) {
            Adw.init ();
            Granite.init ();
            Adw.StyleManager.get_default ().color_scheme = dark ? Adw.ColorScheme.FORCE_DARK
                                                                : Adw.ColorScheme.FORCE_LIGHT;
            settings.gtk_interface_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        } else {
            settings.gtk_application_prefer_dark_theme = dark;
        }

        settings.gtk_icon_theme_name = "elementary";
        address = Environment.get_variable ("TEXT") ?? "http://127.0.0.1:8765/a/page/of/this/computer.html";
        // As Granite sets the property from the system's accent
        var accent = Environment.get_variable ("ACCENT");
        if (accent != null) {
            style (":root { --accent-color: %s; }".printf (accent));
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
            build_window (dark);
        } else {
            build_canvas (dark);
        }
        window.present ();
        if (shot != null) {
            if (state == "window") {
                var width = Environment.get_variable ("WIDTH");
                // Less the window's own border, for a header as wide as the reference's
                window.set_default_size ((width == null ? 1024 : int.parse (width)) - 2, 600);
            }
            Timeout.add (600, save);
        }
    }

    private static void style (string rules) {
        var css = new Gtk.CssProvider ();
        css.load_from_string (rules);
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css,
                                                   Gtk.STYLE_PROVIDER_PRIORITY_USER);
    }

    // Suggestions as the browser lists them: 52 high, the icon's middle 20 in, the text 35 in
    private Gtk.Widget rows () {
        list = new Gtk.ListBox ();
        string[] titles = { "Bing", "DuckDuckGo", "Google" };
        string[] urls = { "https://www.bing.com/search?q=loc", "https://duckduckgo.com/?q=loc&kd=-1",
                          "https://www.google.com/search?q=loc" };
        for (int i = 0; i < titles.length; i++) {
            var row = new Gtk.Grid () { column_spacing = 7, row_spacing = 2, height_request = 52 };
            row.attach (new Gtk.Image.from_icon_name ("web-browser-symbolic") {
                pixel_size = 16, margin_start = 12, margin_top = 7, valign = Gtk.Align.START
            }, 0, 0);
            row.attach (new Gtk.Label (titles[i]) { xalign = 0, margin_top = 8 }, 1, 0);
            var url = new Gtk.Label (urls[i]) { xalign = 0 };
            url.add_css_class ("url");
            row.attach (url, 1, 1);
            list.append (row);
        }
        style (".url { opacity: 0.72; }");
        return list;
    }

    private void on_crumb (int index, Gdk.ModifierType modifiers) {
        Marble.Crumb[] kept = {};
        for (int i = 0; i <= index; i++) {
            kept += crumbs.get_crumb (i);
        }
        crumbs.set_crumbs (kept);
    }

    // The buttons beside the bar as the reference has them: flat, 30 apart, the window's bare and 24 apart
    private static Gtk.Button button (string icon) {
        var made = new Gtk.Button.from_icon_name (icon);
        made.add_css_class ("flat");
        made.add_css_class ("beside");
        return made;
    }

    // One of the file manager's header buttons, its middle where the original has it
    private static Gtk.Button tool (string icon, int size, int width, int before) {
        var made = new Gtk.Button () { child = new Gtk.Image.from_icon_name (icon) { pixel_size = size } };
        made.add_css_class ("flat");
        made.add_css_class ("tool");
        made.width_request = width;
        made.margin_start = before;
        made.valign = Gtk.Align.CENTER;
        return made;
    }

    // Close, back, forward, the three views, the path, settings and maximise, as the original lays them out
    private void build_files_header (bool dark) {
        var header = new Gtk.HeaderBar () { title_widget = bar, show_title_buttons = false };
        header.pack_start (tool ("window-close-symbolic", 16, 24, 0));
        var back = tool ("go-previous-symbolic", 24, 38, 16);
        var forward = tool ("go-next-symbolic", 24, 38, 0);
        back.sensitive = forward.sensitive = false;
        header.pack_start (back);
        header.pack_start (forward);
        var views = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { margin_start = 3, valign = Gtk.Align.CENTER };
        views.add_css_class ("linked");
        views.add_css_class ("views");
        Gtk.ToggleButton? first = null;
        foreach (unowned var icon in new string[] { "view-grid-symbolic", "view-list-symbolic",
                                                    "view-column-symbolic" }) {
            var view = new Gtk.ToggleButton () { icon_name = icon, group = first };
            first = first ?? view;
            views.append (view);
        }
        ((Gtk.ToggleButton) views.get_first_child ().get_next_sibling ()).active = true;
        header.pack_start (views);
        // Packed from the end
        var maximise = tool ("window-maximize-symbolic", 16, 24, 0);
        var settings = tool ("open-menu", 24, 30, 0);
        settings.margin_end = 20;
        header.pack_end (maximise);
        header.pack_end (settings);
        bar.margin_start = 18;
        bar.margin_end = 3;
        window.titlebar = header;
        style ("""
            headerbar, headerbar.navigation-header { min-height: 44px; padding: 0; box-shadow: none;
                background: linear-gradient(to bottom, %s, %s); border-bottom: 1px solid %s; }
            headerbar > windowhandle > box, headerbar.navigation-header > windowhandle > box {
                min-height: 44px; padding: 0 7px; border-spacing: 0; }
            headerbar > windowhandle > box > .start, headerbar > windowhandle > box > .end { border-spacing: 0; }
            headerbar button.tool { padding: 0; min-width: 0; min-height: 30px; color: %s; }
            headerbar button.tool:disabled { color: #999999; opacity: 1; filter: none; }
            headerbar button.tool:disabled > image { opacity: 1; filter: none; }
            headerbar .views > button { padding: 0; min-width: 24px; min-height: 24px; }
        """.printf (dark ? "#323232" : "#e5e5e5", dark ? "#2b2b2b" : "#e0e0e0", dark ? "#1f1f1f" : "#b9b9b9",
                    dark ? "#eeeeee" : "#333333"));
    }

    private void build_window (bool dark) {
        if (files) {
            bar.content = crumbs;
            bar.left_icon_name = "system-search-symbolic";
            bar.left_tooltip = "Search";
            bar.left_activated.connect (bar.start_search);
            bar.select_all_on_click = false;
            bar.keep_buttons_while_editing = true;
            bar.address = "/home/user/Documents";
            bar.fill_header = true;
            crumbs.set_crumbs ({ crumb ("home", "go-home-symbolic"),
                                 crumb ("Documents", "folder-documents-symbolic") });
            build_files_header (dark);
            canvas = window;
            window.child = new Gtk.Label ("Page") { focusable = true };
            window.set_default_size (1000, 600);
            return;
        } else {
            bar.left_tooltip = "Site Menu";
            bar.address = address;
            bar.content = summary ();
        }
        style ("""
            headerbar { background: %s; box-shadow: none; border-bottom: 1px solid %s; padding: 0; }
            headerbar > windowhandle > box { padding: 0 6px 0 3px; }
            headerbar > windowhandle > box > .start, headerbar > windowhandle > box > .end { border-spacing: 0; }
            headerbar button.beside, headerbar windowcontrols > button {
                margin: 0; padding: 0; min-width: 30px; min-height: 30px; border: none; background: none;
                box-shadow: none; color: %s; -gtk-icon-size: 16px;
            }
            headerbar windowcontrols { border-spacing: 0; margin-left: 21px; }
            headerbar windowcontrols > button { min-width: 24px; }
            headerbar windowcontrols > button > image {
                margin: 0; padding: 0; min-width: 16px; min-height: 16px; background: none; box-shadow: none;
            }
        """.printf (dark ? "#333333" : "#fafafa", dark ? "#282828" : "#d0d0d0", dark ? "#ffffff" : "#333333"));
        var header = new Gtk.HeaderBar () { title_widget = bar, decoration_layout = ":minimize,maximize,close" };
        // The room the reference leaves between the bar and the buttons
        bar.margin_start = 27;
        bar.margin_end = 27;
        var back = button ("go-previous-symbolic");
        var forward = button ("go-next-symbolic");
        back.sensitive = forward.sensitive = false;
        header.pack_start (back);
        header.pack_start (forward);
        header.pack_start (button ("list-add-symbolic"));
        header.pack_end (button ("open-menu-symbolic"));
        header.pack_end (button ("user-bookmarks-symbolic"));
        header.pack_end (button ("view-grid-symbolic"));
        window.titlebar = header;
        canvas = window;
        window.child = new Gtk.Label ("Page") { focusable = true };
        window.set_default_size (1024, 600);
    }

    private Gtk.Label summary () {
        return new Gtk.Label (address) {
            xalign = 0, ellipsize = Pango.EllipsizeMode.END, margin_start = 7, margin_end = 7
        };
    }

    private bool popover_state () {
        return state == "typing" || state == "row-sel" || state == "row-hover";
    }

    private void build_canvas (bool dark) {
        var fixed = new Gtk.Fixed ();
        if (state == "crumbs" || state == "shrunk") {
            fixed.add_css_class ("view");
            // The reference's field: 673 wide, 22 high inside its border
            crumbs.set_size_request (state == "shrunk" ? 520 : 300, 22);
            fixed.put (crumbs, 0, 4);
            window.set_default_size (700, 60);
        } else {
            // The reference's header from 264 to 920 of its 1280, the bar 642 wide from 7 in and 6 down
            int room = 642;
            while (Marble.NavigationBar.width_for (room) < 642) {
                room++;
            }
            bar.set_size_request (room, -1);
            if (state == "empty-focused") {
                bar.can_refresh = false;
            } else {
                bar.address = address;
                bar.content = summary ();
                bar.progress = state == "loading" ? 0.108 : 0;
            }
            var header = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            header.add_css_class ("header");
            header.set_size_request (656, 40);
            var page = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            page.add_css_class ("page");
            page.set_size_request (656, 170);
            fixed.put (header, 0, 0);
            fixed.put (page, 0, 40);
            fixed.put (bar, 7 - (room - 642) / 2, 6);
            style ("""
                .header { background: %s; box-shadow: inset 0 1px %s, inset 0 -1px %s; border-bottom: 1px solid %s; }
                .page { background: #808080; }
            """.printf (dark ? "#333333" : "#fafafa", dark ? "#3f3f3f" : "#fbfbfb", dark ? "#3b3b3b" : "#fbfbfb", dark ? "#333333" : "#6c6c6c"));
            window.set_default_size (700, popover_state () ? 260 : 60);
        }
        canvas = fixed;
        window.child = fixed;
        window.decorated = false;
    }

    private Gtk.Entry entry () {
        return (Gtk.Entry) bar.get_first_child ().get_first_child ().get_next_sibling ().get_last_child ();
    }

    // Puts the bar in the state, one step a frame or so
    private bool save () {
        var parts = bar.get_first_child ();
        switch (state) {
            case "window":
                Graphene.Rect at;
                parts.compute_bounds (window.titlebar, out at);
                Graphene.Rect alloc;
                bar.compute_bounds (window.titlebar, out alloc);
                print ("window %d bar %g..%g (%g) room %g..%g\n", window.titlebar.get_width (), at.origin.x,
                       at.origin.x + at.size.width, at.size.width, alloc.origin.x, alloc.origin.x + alloc.size.width);
                return write ();
            case "focused":
            case "empty-focused":
                bar.start_editing ();
                break;
            case "unfocused":
                bar.set_state_flags (Gtk.StateFlags.BACKDROP, false);
                break;
            case "press-left":
                parts.get_first_child ().set_state_flags (Gtk.StateFlags.ACTIVE, false);
                break;
            case "press-right":
                parts.get_last_child ().set_state_flags (Gtk.StateFlags.ACTIVE, false);
                break;
            case "typing":
            case "row-sel":
            case "row-hover":
                bar.suggestions.child = rows ();
                bar.start_editing ("", false);
                var typed = state == "row-sel" ? "https://www.bing.com/search?q=loc" : "loc";
                bar.text = typed.substring (0, typed.length - 1);
                // As if typed, for the clear icon
                int end = typed.length - 1;
                entry ().insert_text (typed.substring (end), -1, ref end);
                entry ().set_position (-1);
                if (state == "row-sel") {
                    list.select_row (list.get_row_at_index (0));
                } else if (state == "row-hover") {
                    list.get_row_at_index (0).set_state_flags (Gtk.StateFlags.PRELIGHT, false);
                }
                bar.show_suggestions ();
                state = "shown";
                return Source.CONTINUE;
            default:
                return write ();
        }
        state = "";
        return Source.CONTINUE;
    }

    private bool write () {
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
        // A window's header is a pixel wider than its content on each side
        var header = canvas == window ? 1 : 0;
        var texture = window.get_renderer ().render_texture (snapshot.to_node (),
                                                             { { -header, 0 }, { width + 2 * header, height } });
        texture.save_to_png (shot);
        quit ();
        return Source.REMOVE;
    }
}

public int main (string[] args) {
    return new Example (args).run ();
}
