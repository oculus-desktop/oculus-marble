/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// A window with the places sidebar, the styled tab bar and two header bars, for off-screen comparison shots and for
// trying them by hand:
//   controls-example [--tabs=N] [--active=N] [--names=A,B,…] [--busy] [--eject] [--many] [--closed] [--custom]
//       [--rename=NAME] [--dump]
// The window is 1000×680.

private class Places : Marble.SourceList.ExpandableItem, Marble.SourceListSortable {
    public string[] first = {};
    public string[] last = {};

    public Places (string name) {
        base (name);
    }

    public bool allow_dnd_sorting () {
        return true;
    }

    public int compare (Marble.SourceList.Item a, Marble.SourceList.Item b) {
        return rank (a) - rank (b);
    }

    private int rank (Marble.SourceList.Item item) {
        return item.name in first ? -1 : item.name in last ? 1 : 0;
    }
}

private class Example : Gtk.Application {
    private int tabs = 1;
    private int active = 0;
    private string[] names = { "Documents" };
    private bool busy = false;
    private bool eject = false;
    private bool many = false;
    private bool closed = false;
    private bool dump = false;
    private bool custom = false;
    private string? rename = null;
    private Marble.SourceList places;
    private Marble.SourceList.ExpandableItem list_root;

    public Example (string[] args) {
        Object (flags: ApplicationFlags.NON_UNIQUE);
        foreach (unowned var arg in args[1:]) {
            if (arg.has_prefix ("--tabs=")) {
                tabs = int.parse (arg.substring (7));
            } else if (arg.has_prefix ("--active=")) {
                active = int.parse (arg.substring (9));
            } else if (arg.has_prefix ("--names=")) {
                names = arg.substring (8).split (",");
            } else if (arg == "--busy") {
                busy = true;
            } else if (arg == "--eject") {
                eject = true;
            } else if (arg == "--many") {
                many = true;
            } else if (arg == "--closed") {
                closed = true;
            } else if (arg == "--custom") {
                custom = true;
            } else if (arg.has_prefix ("--rename=")) {
                rename = arg.substring (9);
            } else if (arg == "--dump") {
                dump = true;
            }
        }
    }

    private Marble.SourceList.Item place (Places parent, string name, string icon, bool folder = true) {
        var item = new Marble.SourceList.Item (name) {
            icon = new ThemedIcon (icon), tooltip = "/home/oculus/" + name, drop_target = folder,
            insert_after = folder && name != "Home", editable = name != "Home" && name != "Trash"
        };
        item.activated.connect (on_activated);
        item.middle_clicked.connect (on_middle_clicked);
        parent.add (item);
        return item;
    }

    private void on_moved (Marble.SourceList.Item item) {
        printerr ("moved %s\n", item.name);
    }

    private void on_activated (Marble.SourceList.Item item) {
        printerr ("activated %s\n", item.name);
    }

    private void on_middle_clicked (Marble.SourceList.Item item) {
        printerr ("new tab %s\n", item.name);
    }

    private Marble.SourceList sidebar () {
        var list = new Marble.SourceList () {
            places_style = true, drag_and_drop = true, select_on_secondary_click = false,
            activate_on_single_click = true
        };
        var bookmarks = new Places ("Bookmarks") {
            expanded = true, tooltip = "Your common places plus saved folders and files"
        };
        bookmarks.first = { "Home" };
        bookmarks.last = { "Trash" };
        var home = place (bookmarks, "Home", "user-home");
        Marble.SourceList.Item? current = null;
        if (many) {
            for (int i = 1; i <= 30; i++) {
                place (bookmarks, "Item%02d".printf (i), "folder");
            }
        } else if (custom) {
            current = null;
            place (bookmarks, "Recipes", "folder");
            place (bookmarks, "My Trips", "folder");
            place (bookmarks, "Missing", "dialog-question", false).insert_after = true;
            place (bookmarks, "Letter.txt", "text-x-generic", false).insert_after = true;
            place (bookmarks, "x", "dialog-question", false).insert_after = true;
            place (bookmarks, "Trash", "user-trash", false);
        } else {
            string[] folders = { "Documents", "folder-documents", "Downloads", "folder-download", "Music",
                                 "folder-music", "Public", "folder-publicshare", "Pictures", "folder-pictures",
                                 "Templates", "folder-templates", "Videos", "folder-videos" };
            for (int i = 0; i < folders.length; i += 2) {
                var item = place (bookmarks, folders[i], folders[i + 1]);
                current = current ?? item;
            }
            place (bookmarks, "Trash", "user-trash", false).drop_target = false;
        }

        var storage = new Places ("Storage") {
            expanded = true, tooltip = "Internal and connected storage devices"
        };
        var disk = new Marble.SourceList.Item ("File System") {
            icon = new ThemedIcon ("drive-harddisk"), usage = 0.146, tooltip = "/\n551.7 GB free"
        };
        storage.add (disk);
        if (eject || busy) {
            storage.add (new Marble.SourceList.Item ("Stick") {
                icon = new ThemedIcon ("drive-removable-media"), usage = 0.4, busy = busy,
                activatable = new ThemedIcon ("media-eject-symbolic"), activatable_tooltip = "Unmount 'Stick'"
            });
        }

        var network = new Places ("Network") { expanded = true, tooltip = "" };
        network.add (new Marble.SourceList.Item ("Entire Network") {
            icon = new ThemedIcon ("network-workgroup"), tooltip = "network://"
        });
        list.root.add (bookmarks);
        list.root.add (storage);
        list.root.add (network);
        list.selected = many || names[active.clamp (0, names.length - 1)] == "home" ? home : current;
        bookmarks.user_moved_item.connect (on_moved);
        list.files_dropped.connect ((item, files) => printerr ("dropped %d on %s\n", files.length, item.name));
        list.files_inserted.connect ((parent, index, files) => printerr ("insert %d at %d\n", files.length, index));
        var footer = list.add_footer_action ("Connect Server…", "video-display-symbolic");
        footer.tooltip_text = "Alt + C";
        return list;
    }

    private Gtk.Widget tab_bar (out Adw.TabView view) {
        view = new Adw.TabView () { vexpand = true };
        var bar = new Adw.TabBar () { view = view };
        Marble.style_tab_bar (bar);
        var add = new Gtk.Button () { child = new Gtk.Image.from_icon_name ("list-add-symbolic") };
        add.tooltip_text = "New Tab";
        var history = new Gtk.Button () {
            child = new Gtk.Image.from_icon_name ("document-open-recent-symbolic") { pixel_size = 16 },
            sensitive = closed
        };
        history.tooltip_text = "Closed Tabs";
        bar.start_action_widget = add;
        bar.end_action_widget = history;
        for (int i = 0; i < tabs; i++) {
            var page = view.append (new Gtk.Box (Gtk.Orientation.VERTICAL, 0));
            page.title = i < names.length ? names[i] : names[0];
        }
        view.selected_page = view.get_nth_page (active);
        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) { hexpand = true };
        box.append (bar);
        box.append (view);
        box.add_css_class ("view");
        // Something to drag a file from
        var files = new Gtk.DragSource ();
        files.prepare.connect (on_drag_prepare);
        view.add_controller (files);
        return box;
    }

    private Gdk.ContentProvider? on_drag_prepare (double x, double y) {
        File[] files = { File.new_for_path ("/tmp/Letter.txt") };
        var value = Value (typeof (Gdk.FileList));
        value.set_boxed (new Gdk.FileList.from_array (files));
        return new Gdk.ContentProvider.for_value (value);
    }

    public override void activate () {
        var settings = Gtk.Settings.get_default ();
        settings.gtk_font_rendering = Gtk.FontRendering.MANUAL;
        settings.gtk_hint_font_metrics = true;
        if (Environment.get_variable ("RTL") != null) {
            Gtk.Widget.set_default_direction (Gtk.TextDirection.RTL);
        }
        var dark = Environment.get_variable ("SCHEME") == "dark";
        // With SYSTEM set, a Granite application as released ones are: the theme and scheme are the system's
        if (Environment.get_variable ("SYSTEM") != null) {
            Granite.init ();
        } else {
            Adw.init ();
            Granite.init ();
            Adw.StyleManager.get_default ().color_scheme = dark ? Adw.ColorScheme.FORCE_DARK
                                                                : Adw.ColorScheme.FORCE_LIGHT;
            settings.gtk_interface_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        }

        var css = new Gtk.CssProvider ();
        css.load_from_string ("""
            headerbar { min-height: 0; padding: 0; border-bottom: 1px solid var(--border-color); box-shadow: none; }
            headerbar > windowhandle > box { padding-top: 0; padding-bottom: 0; }
        """);
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css,
                                                   Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
        var list = sidebar ();
        places = list;
        list_root = list.root;
        Adw.TabView view;
        var content = tab_bar (out view);
        var side_header = new Gtk.HeaderBar () { title_widget = new Gtk.Label (""), height_request = 44 };
        var content_header = new Gtk.HeaderBar () { title_widget = new Gtk.Label (""), height_request = 45 };
        var side = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        side.append (side_header);
        side.append (list);
        list.vexpand = true;
        var main = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        main.append (content_header);
        main.append (content);
        content.vexpand = true;
        var paned = new Gtk.Paned (Gtk.Orientation.HORIZONTAL) {
            start_child = side, end_child = main, position = 191, shrink_start_child = false,
            resize_start_child = false
        };
        Marble.follow_window_controls (side_header, content_header);

        var window = new Gtk.ApplicationWindow (this) {
            child = paned, default_width = 1000, default_height = 680,
            titlebar = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) { visible = false }
        };
        window.present ();
        Timeout.add (200, () => {
            places.vadjustment.value = 0;
            return Source.REMOVE;
        });
        if (rename != null) {
            Timeout.add (300, () => {
                foreach (var child in ((Marble.SourceList.ExpandableItem) list_root.children.to_array ()[0]).children) {
                    if (child.name == rename) {
                        places.start_editing_item (child);
                    }
                }
                return Source.REMOVE;
            });
        }
        if (dump) {
            Timeout.add (500, () => {
                print_tree (content.get_first_child (), 0);
                print_tree (list, 0);
                return Source.REMOVE;
            });
        }
    }

    private static void print_tree (Gtk.Widget widget, int depth) {
        Graphene.Rect bounds;
        widget.compute_bounds (widget.get_root (), out bounds);
        print ("%s%s.%s %g,%g %gx%g\n", string.nfill (depth * 2, ' '), widget.get_css_name (),
               string.joinv (".", widget.get_css_classes ()), bounds.origin.x, bounds.origin.y, bounds.size.width,
               bounds.size.height);
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            print_tree (child, depth + 1);
        }
    }
}

public int main (string[] args) {
    return new Example (args).run ();
}
