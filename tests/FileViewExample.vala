/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// A folder in a Marble view, for off-screen comparison shots and for trying the views by hand:
//   file-view-example [--view=grid|list|columns] [--hidden] [--zoom=N] [--cut=NAME] [--expand=PATH,…] [--items=N] [FOLDER]
// The window is full screen, with the view at 332,140 and 808×600.

private class Entry : GLib.Object, Marble.FileItem {
    public string name;
    public GLib.Icon icon;
    public File? file;
    public string[] emblems = {};
    public Marble.FileItemState state;
    public int64 size;
    public int count;
    public string kind = "";
    public DateTime? modified;

    public string get_display_name () {
        return name;
    }

    public GLib.Icon get_icon () {
        return icon;
    }

    public GLib.Icon get_open_icon () {
        // The theme's open folder, where the closed one is the plain folder
        var themed = icon as ThemedIcon;
        return themed != null && "folder" in themed.names ? new ThemedIcon.with_default_fallbacks ("folder-open") : icon;
    }

    public Gdk.Paintable? get_thumbnail (int size, int scale) {
        // Only with THUMBNAILS set: the reference has no thumbnailer to ask on a private bus
        if (file == null || !(Marble.FileItemState.IMAGE in state)
            || Environment.get_variable ("THUMBNAILS") == null) {
            return null;
        }
        unowned string folder = size * scale <= 128 ? "normal" : size * scale <= 256 ? "large" : "x-large";
        var path = Path.build_filename (Environment.get_user_cache_dir (), "thumbnails", folder,
                                        Checksum.compute_for_string (ChecksumType.MD5, file.get_uri ()) + ".png");
        try {
            return Gdk.Texture.from_filename (path);
        } catch (Error e) {
            return null;
        }
    }

    public string[] get_emblems () {
        return emblems;
    }

    public Marble.FileItemState get_state () {
        return state;
    }

    public bool is_folder () {
        return Marble.FileItemState.FOLDER in state;
    }

    public string size_text () {
        if (is_folder ()) {
            return count == 0 ? "Empty" : count == 1 ? "1 item" : "%d items".printf (count);
        }
        return size == 1 ? "1 byte" : format_size (size);
    }

    public string date_text () {
        if (modified == null) {
            return "";
        }
        var now = new DateTime.now_local ();
        var today = new DateTime.local (now.get_year (), now.get_month (), now.get_day_of_month (), 0, 0, 0);
        if (modified.compare (today) >= 0) {
            return modified.format ("Today at %H:%M");
        }
        if (modified.compare (today.add_days (-1)) >= 0) {
            return modified.format ("Yesterday at %H:%M");
        }
        if (modified.compare (today.add_days (-6)) >= 0) {
            return modified.format ("%A at %H:%M");
        }
        return modified.format ("%b %-e %Y");
    }

    public static int by_name_hidden_last (Entry a, Entry b) {
        var dots = (int) (Marble.FileItemState.HIDDEN in a.state) - (int) (Marble.FileItemState.HIDDEN in b.state);
        return dots != 0 ? dots : by_name (a, b);
    }

    public static int by_name (Entry a, Entry b) {
        return strcmp (a.name.collate_key_for_filename (), b.name.collate_key_for_filename ());
    }
}

private class Example : Gtk.Application {
    private string folder;
    private string view_name = "grid";
    private bool hidden = false;
    private int zoom = -1;
    private string? cut = null;
    private string[] expand = {};
    private int synthetic = 0;
    private GLib.ListStore store = new GLib.ListStore (typeof (Entry));
    private Marble.FileView view;

    public Example (string[] args) {
        Object (flags: ApplicationFlags.NON_UNIQUE);
        folder = Environment.get_home_dir ();
        foreach (unowned var arg in args[1:]) {
            if (arg == "--hidden") {
                hidden = true;
            } else if (arg.has_prefix ("--view=")) {
                view_name = arg.substring (7);
            } else if (arg.has_prefix ("--zoom=")) {
                zoom = int.parse (arg.substring (7));
            } else if (arg.has_prefix ("--cut=")) {
                cut = arg.substring (6);
            } else if (arg.has_prefix ("--expand=")) {
                expand = arg.substring (9).split (",");
            } else if (arg.has_prefix ("--items=")) {
                synthetic = int.parse (arg.substring (8));
            } else {
                folder = arg;
            }
        }
    }

    public override void activate () {
        // As the toolkit this is compared with draws text
        var settings = Gtk.Settings.get_default ();
        settings.gtk_font_rendering = Gtk.FontRendering.MANUAL;
        settings.gtk_hint_font_metrics = true;
        if (Environment.get_variable ("RTL") != null) {
            Gtk.Widget.set_default_direction (Gtk.TextDirection.RTL);
        }
        // A Granite 9 application with libadwaita, as the real one; with ELEMENTARY set, the elementary stylesheet alone
        var dark = Environment.get_variable ("SCHEME") == "dark";
        // With SYSTEM set, a Granite application as released ones are: the theme and scheme are the system's
        if (Environment.get_variable ("SYSTEM") != null) {
            Granite.init ();
        } else if (Environment.get_variable ("ELEMENTARY") == null) {
            Adw.init ();
            Granite.init ();
            // libadwaita ignores gtk-application-prefer-dark-theme
            Adw.StyleManager.get_default ().color_scheme = dark ? Adw.ColorScheme.FORCE_DARK
                                                                : Adw.ColorScheme.FORCE_LIGHT;
            settings.gtk_interface_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        } else {
            settings.gtk_application_prefer_dark_theme = dark;
        }

        load (store, File.new_for_path (folder));
        view = make_view ();
        if (zoom >= 0) {
            view.zoom_level = zoom;
        }
        view.set_size_request (808, 600);
        view.renamed.connect (on_renamed);
        view.activated.connect (on_activated);
        view.context_menu_requested.connect ((item) => print ("menu %s\n", item == null ? "-" : item.get_display_name ()));
        view.characters_typed.connect ((text) => print ("typed %s\n", text));

        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);

        var css = new Gtk.CssProvider ();
        css.load_from_string (".preview-text, .preview-text > text { background: var(--bg-level-1, @base_color); }");
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css,
                                                   Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

        var fixed = new Gtk.Fixed ();
        fixed.put (view, 332, 140);
        var window = new Gtk.ApplicationWindow (this) { child = fixed, decorated = false };
        ((Gtk.Widget) window).add_controller (keys);
        window.fullscreen ();
        window.present ();
        var list = view as Marble.FileList;
        if (list != null) {
            foreach (unowned var path in expand) {
                expand_path (list, path);
            }
            list.focus_view ();
        } else if (view is Marble.FileColumns) {
            ((Marble.FileColumns) view).focus_view ();
        } else {
            view.grab_focus ();
        }
    }

    private Marble.FileView make_view () {
        if (view_name == "list") {
            var list = new Marble.FileList (store, children, new Gtk.CustomSorter ((a, b) => {
                return Entry.by_name_hidden_last ((Entry) a, (Entry) b);
            }));
            list.add_column ("Size", (item) => ((Entry) item).size_text (), new Gtk.CustomSorter ((a, b) => {
                var x = (Entry) a;
                var y = (Entry) b;
                var order = x.is_folder () ? x.count - y.count : (x.size < y.size ? 1 : x.size > y.size ? -1 : 0);
                return order != 0 ? order : Entry.by_name (x, y);
            }), true, 58);
            list.add_column ("Type", (item) => ((Entry) item).kind, new Gtk.CustomSorter ((a, b) => {
                var order = ((Entry) a).kind.collate (((Entry) b).kind);
                return order != 0 ? order : Entry.by_name ((Entry) a, (Entry) b);
            }), false, 70);
            list.add_column ("Modified", (item) => ((Entry) item).date_text (), new Gtk.CustomSorter ((a, b) => {
                var order = ((Entry) b).modified.compare (((Entry) a).modified);
                return order != 0 ? order : Entry.by_name ((Entry) a, (Entry) b);
            }), true);
            return list;
        }
        if (view_name == "columns") {
            var columns = new Marble.FileColumns (store, children, new Gtk.CustomSorter ((a, b) => {
                return Entry.by_name_hidden_last ((Entry) a, (Entry) b);
            }));
            columns.empty_text = "This Folder does not contain any files";
            columns.set_preview (preview);
            return columns;
        }
        var grid = new Marble.FileGrid (new Gtk.MultiSelection (sorted_grid ()));
        return grid;
    }

    private GLib.ListModel sorted_grid () {
        return new Gtk.SortListModel (store, new Gtk.CustomSorter ((a, b) => {
            var x = (Entry) a;
            var y = (Entry) b;
            var folders = (int) y.is_folder () - (int) x.is_folder ();
            if (folders != 0) {
                return folders;
            }
            var dots = (int) (Marble.FileItemState.HIDDEN in x.state) - (int) (Marble.FileItemState.HIDDEN in y.state);
            return dots != 0 ? dots : strcmp (x.name.casefold (), y.name.casefold ());
        }));
    }

    private GLib.ListModel? children (Marble.FileItem item) {
        var entry = (Entry) item;
        if (entry.file == null) {
            return null;
        }
        var model = new GLib.ListStore (typeof (Entry));
        load (model, entry.file);
        return model;
    }

    private void expand_path (Marble.FileList list, string path) {
        var parts = path.split ("/");
        for (uint i = 0; i < list.model.get_n_items (); i++) {
            var row = (Gtk.TreeListRow) list.model.get_item (i);
            var entry = (Entry) row.item;
            if (entry.name == parts[parts.length - 1] && (int) row.get_depth () == parts.length - 1) {
                row.expanded = true;
                return;
            }
        }
    }

    private Gtk.Widget? preview (Marble.FileItem item) {
        var entry = (Entry) item;
        var image = Marble.FileItemState.IMAGE in entry.state;
        var text = entry.kind.has_prefix ("Plain text");
        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) { margin_top = 12, margin_start = 12, margin_end = 12 };
        if (image && entry.file != null) {
            var picture = new Gtk.Picture.for_file (entry.file) { can_shrink = true };
            picture.set_size_request (512, 512);
            box.append (picture);
        } else if (text && entry.file != null) {
            var view = new Gtk.TextView () { editable = false, left_margin = 12, top_margin = 12 };
            view.add_css_class ("preview-text");
            try {
                uint8[] contents;
                entry.file.load_contents (null, out contents, null);
                view.buffer.text = ((string) contents).make_valid ();
            } catch (Error e) {
                warning ("%s", e.message);
            }
            var scrolled = new Gtk.ScrolledWindow () { child = view };
            scrolled.set_size_request (512, 512);
            box.append (scrolled);
        } else {
            box.append (new Gtk.Image.from_gicon (entry.icon) { pixel_size = 48, margin_top = 167 });
            box.set_size_request (151, -1);
        }
        // Under a preview the rows sit towards the start, their colons in one place; in the narrow pane, in the middle
        var wide = (image || text) && entry.file != null;
        var facts = new Gtk.Grid () {
            column_spacing = 6, row_spacing = 6, halign = wide ? Gtk.Align.START : Gtk.Align.CENTER
        };
        string[] labels = { "Name:", "Size:", "Modified:" };
        string[] values = { entry.name, entry.size_text (), entry.date_text () };
        for (int i = 0; i < labels.length; i++) {
            facts.attach (new Gtk.Label (labels[i]) { xalign = 1, width_request = wide ? 78 : -1 }, 0, i);
            facts.attach (new Gtk.Label (values[i]) { xalign = 0, ellipsize = Pango.EllipsizeMode.END }, 1, i);
        }
        box.append (facts);
        return box;
    }

    private void on_activated (Marble.FileItem item, bool new_tab) {
        print ("activated %s %s\n", item.get_display_name (), new_tab.to_string ());
        var entry = (Entry) item;
        var columns = view as Marble.FileColumns;
        if (columns != null && !new_tab && entry.is_folder ()) {
            columns.set_root (children (item));
            columns.focus_view ();
        }
    }

    private void on_renamed (Marble.FileItem item, string name) {
        // Only the model: the files are left alone
        ((Entry) item).name = name;
        item.changed ();
        if (view is Marble.FileList) {
            ((Marble.FileList) view).resort ();
        } else if (view is Marble.FileColumns) {
            ((Marble.FileColumns) view).resort ();
        }
    }

    private bool on_key (uint keyval, uint keycode, Gdk.ModifierType modifiers) {
        if (keyval == Gdk.Key.h && Gdk.ModifierType.CONTROL_MASK in modifiers) {
            hidden = !hidden;
            load (store, File.new_for_path (folder));
            return true;
        }
        return false;
    }

    private void load (GLib.ListStore model, File directory) {
        model.remove_all ();
        if (synthetic > 0) {
            var items = new GLib.Object[synthetic];
            var when = new DateTime.utc (2026, 1, 15, 12, 0, 0);
            for (int i = 0; i < synthetic; i++) {
                items[i] = new Entry () { name = "file %06d.txt".printf (i), icon = new ThemedIcon ("text-x-generic"),
                                          kind = "Plain text document", modified = when };
            }
            model.splice (0, 0, items);
            return;
        }

        GLib.Object[] entries = {};
        try {
            var attributes = "standard::*,access::can-write,access::can-read,time::modified";
            var children = directory.enumerate_children (attributes, FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
            FileInfo? info;
            while ((info = children.next_file ()) != null) {
                var name = info.get_name ();
                var dot = name.has_prefix (".") || name.has_suffix ("~");
                if (dot && !hidden) {
                    continue;
                }
                var file = children.get_child (info);
                var link = info.get_file_type () == FileType.SYMBOLIC_LINK;
                if (link) {
                    info = file.query_info (attributes, FileQueryInfoFlags.NONE);
                }
                var entry = new Entry () { name = name, icon = info.get_icon (), file = file, size = info.get_size (),
                                           modified = info.get_modification_date_time ().to_local () };
                var type = ContentType.get_description (info.get_content_type ());
                entry.kind = type.substring (0, type.index_of_nth_char (1)).up ()
                             + type.substring (type.index_of_nth_char (1));
                if (info.get_file_type () == FileType.DIRECTORY) {
                    entry.state |= Marble.FileItemState.FOLDER;
                    entry.kind = "Folder";
                    try {
                        var inside = file.enumerate_children ("standard::name", FileQueryInfoFlags.NONE);
                        FileInfo? child;
                        while ((child = inside.next_file ()) != null) {
                            entry.count += child.get_name ().has_prefix (".") ? 0 : 1;
                        }
                    } catch (Error e) {
                        warning ("%s", e.message);
                    }
                } else if (info.get_content_type ().has_prefix ("image/")) {
                    entry.state |= Marble.FileItemState.IMAGE;
                }
                if (dot) {
                    entry.state |= Marble.FileItemState.HIDDEN;
                }
                if (name == cut) {
                    entry.state |= Marble.FileItemState.CUT;
                }
                string[] emblems = {};
                if (link) {
                    emblems += "emblem-symbolic-link";
                    entry.kind = "link to " + entry.kind;
                }
                if (!info.get_attribute_boolean (FileAttribute.ACCESS_CAN_READ)) {
                    emblems += "emblem-unreadable";
                } else if (!info.get_attribute_boolean (FileAttribute.ACCESS_CAN_WRITE)) {
                    emblems += "emblem-readonly";
                }
                entry.emblems = emblems;
                entries += entry;
            }
        } catch (Error e) {
            warning ("%s", e.message);
        }
        model.splice (0, 0, entries);
    }
}

public int main (string[] args) {
    return new Example (args).run ();
}
