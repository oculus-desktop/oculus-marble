// A window of settings pages: tabs in the header bar, search over the preference rows, subpages and toasts.
namespace Marble {

public class SettingsView : Adw.Bin {
    // One preference row the search can offer
    private class Result : Adw.ActionRow {
        public unowned Gtk.Widget page;
        public unowned Adw.PreferencesRow target;
    }

    private static bool styled = false;

    private Gtk.Overlay overlay;
    private Adw.NavigationView navigation;
    private Adw.NavigationPage root_page;
    private Adw.ToolbarView toolbar_view;
    private Adw.HeaderBar header_bar;
    private Gtk.StackSwitcher header_switcher;
    private Gtk.ToggleButton search_button;
    private Gtk.SearchBar search_bar;
    private Gtk.SearchEntry search_entry;
    private Gtk.Stack content;
    private Gtk.Stack pages;
    private Gtk.ListBox results;
    private Granite.Toast? toast = null;

    private bool _searchable = true;
    private bool _narrow = false;

    /** The title of the pages' header, seen when the tabs are not in it */
    public string title {
        get { return root_page.title; }
        set { root_page.title = value; }
    }

    public string? visible_page_name {
        get { return pages.visible_child_name; }
        set { pages.visible_child_name = value; }
    }

    /** Turn off where the pages have no preference rows to find */
    public bool searchable {
        get { return _searchable; }
        set {
            _searchable = value;
            search_button.visible = value;
            search_bar.key_capture_widget = value ? toolbar_view : null;
            if (!value) {
                search_bar.search_mode_enabled = false;
            }
        }
    }

    /** Moves the tabs to a bar at the bottom; set it from a breakpoint of the window or dialog */
    public bool narrow {
        get { return _narrow; }
        set {
            _narrow = value;
            header_bar.title_widget = value ? null : header_switcher;
            toolbar_view.reveal_bottom_bars = value;
        }
    }

    construct {
        load_style ();

        pages = new Gtk.Stack () {
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };

        header_switcher = new_switcher ();
        search_button = new Gtk.ToggleButton () {
            icon_name = "system-search-symbolic",
            tooltip_text = _("Search")
        };
        header_bar = new Adw.HeaderBar () {
            title_widget = header_switcher
        };
        header_bar.pack_start (search_button);

        search_entry = new Gtk.SearchEntry () {
            placeholder_text = _("Search settings"),
            hexpand = true
        };
        search_bar = new Gtk.SearchBar () {
            child = new Adw.Clamp () {
                child = search_entry,
                maximum_size = 400
            }
        };
        search_bar.connect_entry (search_entry);
        search_button.bind_property ("active", search_bar, "search-mode-enabled",
                                     BindingFlags.BIDIRECTIONAL | BindingFlags.SYNC_CREATE);

        results = new Gtk.ListBox () {
            selection_mode = Gtk.SelectionMode.NONE,
            valign = Gtk.Align.START,
            margin_top = 24,
            margin_bottom = 24,
            margin_start = 12,
            margin_end = 12
        };
        results.add_css_class ("boxed-list");

        var placeholder = new Granite.Placeholder (_("No Results")) {
            description = _("Try a different search.")
        };

        content = new Gtk.Stack () {
            vexpand = true
        };
        content.add_named (pages, "pages");
        content.add_named (new Gtk.ScrolledWindow () {
            child = new Adw.Clamp () { child = results },
            hscrollbar_policy = Gtk.PolicyType.NEVER
        }, "results");
        content.add_named (placeholder, "empty");

        var bottom_switcher = new_switcher ();
        // Four tabs have to fit a 360 px phone-sized window
        bottom_switcher.add_css_class ("compact");
        bottom_switcher.margin_top = bottom_switcher.margin_bottom = 6;
        bottom_switcher.margin_start = bottom_switcher.margin_end = 6;

        toolbar_view = new Adw.ToolbarView () {
            content = content,
            reveal_bottom_bars = false
        };
        toolbar_view.add_top_bar (header_bar);
        toolbar_view.add_top_bar (search_bar);
        toolbar_view.add_bottom_bar (bottom_switcher);
        search_bar.key_capture_widget = toolbar_view;

        root_page = new Adw.NavigationPage (toolbar_view, _("Settings"));
        navigation = new Adw.NavigationView ();
        navigation.add (root_page);

        overlay = new Gtk.Overlay () {
            child = navigation
        };
        child = overlay;

        // Methods, not closures: a closure would hold a reference on the view and it would never be freed
        var keys = new Gtk.EventControllerKey () {
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        keys.key_pressed.connect (on_key_pressed);
        ((Gtk.Widget) this).add_controller (keys);

        search_entry.search_changed.connect (on_search_changed);
        search_entry.activate.connect (on_search_activate);
        search_bar.notify["search-mode-enabled"].connect (on_search_mode_changed);
        results.row_activated.connect (on_result_activated);
        pages.notify["visible-child"].connect (on_page_changed);
    }

    public void add_page (Gtk.Widget page, string name, string page_title) {
        pages.add_titled (page, name, page_title);
    }

    public void remove_page (Gtk.Widget page) {
        clear_results ();
        search_bar.search_mode_enabled = false;
        pages.remove (page);
    }

    public void push_subpage (Adw.NavigationPage page) {
        navigation.push (page);
    }

    public void pop_subpage () {
        navigation.pop ();
    }

    /** Shows one toast at a time, over every page */
    public void add_toast (Granite.Toast new_toast) {
        if (toast != null) {
            drop_toast (toast);
        }
        toast = new_toast;
        toast.dismissed.connect (on_toast_dismissed);
        // Below the header, so that the tabs stay in reach
        toast.margin_top = header_bar.get_height ();
        overlay.add_overlay (toast);
        toast.send_notification ();
    }

    private void on_toast_dismissed (Granite.Toast old, Granite.Toast.DismissReason reason) {
        drop_toast (old);
    }

    private void drop_toast (Granite.Toast old) {
        if (old.parent == overlay) {
            overlay.remove_overlay (old);
        }
        if (toast == old) {
            toast = null;
        }
    }

    private Gtk.StackSwitcher new_switcher () {
        var switcher = new Gtk.StackSwitcher () {
            stack = pages,
            halign = Gtk.Align.CENTER
        };
        ((Gtk.BoxLayout) switcher.layout_manager).homogeneous = true;
        switcher.add_css_class ("marble-switcher");
        return switcher;
    }

    private bool on_key_pressed (uint keyval, uint keycode, Gdk.ModifierType state) {
        if (!searchable || navigation.visible_page != root_page) {
            return false;
        }
        if (Gdk.keyval_to_lower (keyval) == Gdk.Key.f && (state & Gdk.ModifierType.CONTROL_MASK) != 0) {
            search_bar.search_mode_enabled = true;
            search_entry.grab_focus ();
            return true;
        }
        // Escape closes the search first, not the dialog around the view
        if (keyval == Gdk.Key.Escape && search_bar.search_mode_enabled) {
            search_bar.search_mode_enabled = false;
            return true;
        }
        return false;
    }

    private void on_search_mode_changed () {
        if (search_bar.search_mode_enabled) {
            search_entry.grab_focus ();
        } else {
            search_entry.text = "";
            clear_results ();
            content.visible_child_name = "pages";
        }
    }

    private void on_page_changed () {
        search_bar.search_mode_enabled = false;
    }

    private void on_search_changed () {
        clear_results ();
        var query = search_entry.text.strip ().casefold ();
        if (query == "" || !search_bar.search_mode_enabled) {
            content.visible_child_name = "pages";
            return;
        }

        var found = 0;
        for (unowned Gtk.Widget? page = pages.get_first_child (); page != null; page = page.get_next_sibling ()) {
            if (pages.get_page (page).visible) {
                found += collect (page, page, query, null);
            }
        }
        content.visible_child_name = found > 0 ? "results" : "empty";
    }

    private int collect (Gtk.Widget page, Gtk.Widget widget, string query, Adw.ExpanderRow? expander) {
        var found = 0;
        var row = widget as Adw.PreferencesRow;
        var inner_expander = expander;

        if (row != null) {
            var row_title = plain (row, row.title);
            var subtitle = plain (row, subtitle_of (row));
            // An expander row draws its own heading with a second row of the same text
            var heading = expander != null && row.title == expander.title;

            if (!heading && row_title != ""
                && (row_title.casefold ().contains (query) || subtitle.casefold ().contains (query))) {
                add_result (page, row, row_title);
                found++;
            }
            if (row is Adw.ExpanderRow) {
                inner_expander = (Adw.ExpanderRow) row;
            }
        }

        for (unowned Gtk.Widget? child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            // visible is what the app asked for; rows of a page not on show still have it
            if (child.visible && !(child is Gtk.Popover)) {
                found += collect (page, child, query, inner_expander);
            }
        }
        return found;
    }

    private static string subtitle_of (Adw.PreferencesRow row) {
        if (row is Adw.ActionRow) {
            return ((Adw.ActionRow) row).subtitle ?? "";
        }
        if (row is Adw.ExpanderRow) {
            return ((Adw.ExpanderRow) row).subtitle;
        }
        return "";
    }

    // The text as it reads on screen, without markup or mnemonic underscores
    private static string plain (Adw.PreferencesRow row, string text) {
        var result = text;
        if (row.use_markup) {
            try {
                string parsed;
                Pango.parse_markup (result, -1, row.use_underline ? '_' : 0, null, out parsed, null);
                return parsed;
            } catch (Error e) {
                // Not markup after all
            }
        }
        if (row.use_underline) {
            result = result.replace ("__", "\x01").replace ("_", "").replace ("\x01", "_");
        }
        return result;
    }

    private void add_result (Gtk.Widget page, Adw.PreferencesRow target, string row_title) {
        var where = pages.get_page (page).title;
        var group = (Adw.PreferencesGroup?) target.get_ancestor (typeof (Adw.PreferencesGroup));
        if (group != null && group.title != "") {
            where = "%s › %s".printf (where, group.title);
        }

        var result = new Result () {
            use_markup = false,
            title = row_title,
            subtitle = where,
            activatable = true
        };
        result.page = page;
        result.target = target;
        results.append (result);
    }

    private void clear_results () {
        unowned Gtk.Widget? row;
        while ((row = results.get_first_child ()) != null) {
            results.remove (row);
        }
    }

    private void on_search_activate () {
        unowned var first = results.get_row_at_index (0);
        if (first != null) {
            on_result_activated (first);
        }
    }

    private void on_result_activated (Gtk.ListBoxRow row) {
        var result = (Result) row;
        Gtk.Widget page = result.page;
        Gtk.Widget target = result.target;

        search_bar.search_mode_enabled = false;
        pages.visible_child = page;

        for (var up = target.parent; up != null && up != page; up = up.parent) {
            if (up is Adw.ExpanderRow) {
                ((Adw.ExpanderRow) up).expanded = true;
            }
        }
        focus_when_shown (target);
    }

    // After the page, and any expander, have had a frame to show the row
    private static void focus_when_shown (Gtk.Widget target) {
        Timeout.add (100, () => {
            target.grab_focus ();
            var window = target.root as Gtk.Window;
            if (window != null) {
                window.focus_visible = true;
            }
            return Source.REMOVE;
        });
    }

    private static void load_style () {
        if (styled) {
            return;
        }
        var display = Gdk.Display.get_default ();
        if (display == null) {
            return;
        }
        styled = true;

        // Named colours only, so the tabs follow the accent colour and light or dark
        var provider = new Gtk.CssProvider ();
        provider.load_from_string ("""
            stackswitcher.marble-switcher > button { min-height: 0; padding: 5px 14px; }
            stackswitcher.marble-switcher.compact > button { padding: 5px 3px; }
            stackswitcher.marble-switcher > button:checked {
                background-color: @accent_color;
                background-image: linear-gradient(to bottom, alpha(white, 0.18), alpha(white, 0));
                border-color: mix(@accent_color, black, 0.25);
                box-shadow: inset 0 1px 0 0 alpha(white, 0.25), 0 1px 2px alpha(black, 0.25);
                color: white; font-weight: 600;
            }
            stackswitcher.marble-switcher > button:checked label { color: white; text-shadow: 0 1px 1px alpha(black, 0.3); }
            stackswitcher.marble-switcher > button:focus-visible { outline: 2px solid alpha(@accent_color, 0.5); }
        """);
        Gtk.StyleContext.add_provider_for_display (display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }
}

}
