/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// A folder in a Marble.FileGrid, for off-screen comparison shots and for trying it by hand:
//   file-grid-example [--hidden] [--zoom=N] [--cut=NAME] [--items=N] [FOLDER]
// The window is full screen, with the grid at 332,140 and 808×600.

private class Entry : GLib.Object, Marble.FileItem {
    public string name;
    public GLib.Icon icon;
    public string? path;
    public string[] emblems = {};
    public Marble.FileItemState state;

    public string get_display_name () {
        return name;
    }

    public GLib.Icon get_icon () {
        return icon;
    }

    public Gdk.Paintable? get_thumbnail (int size, int scale) {
        // Only with THUMBNAILS set: the reference has no thumbnailer to ask on a private bus
        if (path == null || Environment.get_variable ("THUMBNAILS") == null) {
            return null;
        }
        unowned string folder = size * scale <= 128 ? "normal" : size * scale <= 256 ? "large" : "x-large";
        var file = Path.build_filename (Environment.get_user_cache_dir (), "thumbnails", folder,
                                        Checksum.compute_for_string (ChecksumType.MD5, path) + ".png");
        try {
            return Gdk.Texture.from_filename (file);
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
}

private class Example : Gtk.Application {
    private string folder;
    private bool hidden = false;
    private int zoom = 1;
    private string? cut = null;
    private int synthetic = 0;
    private GLib.ListStore store = new GLib.ListStore (typeof (Entry));
    private Marble.FileGrid grid;

    public Example (string[] args) {
        Object (flags: ApplicationFlags.NON_UNIQUE);
        folder = Environment.get_home_dir ();
        foreach (unowned var arg in args[1:]) {
            if (arg == "--hidden") {
                hidden = true;
            } else if (arg.has_prefix ("--zoom=")) {
                zoom = int.parse (arg.substring (7));
            } else if (arg.has_prefix ("--cut=")) {
                cut = arg.substring (6);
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
        if (Environment.get_variable ("ELEMENTARY") == null) {
            Adw.init ();
            Granite.init ();
            // libadwaita ignores gtk-application-prefer-dark-theme
            Adw.StyleManager.get_default ().color_scheme = dark ? Adw.ColorScheme.FORCE_DARK
                                                                : Adw.ColorScheme.FORCE_LIGHT;
            settings.gtk_interface_color_scheme = dark ? Gtk.InterfaceColorScheme.DARK : Gtk.InterfaceColorScheme.LIGHT;
        } else {
            settings.gtk_application_prefer_dark_theme = dark;
        }

        load ();
        grid = new Marble.FileGrid (new Gtk.MultiSelection (store));
        grid.zoom_level = zoom;
        grid.set_size_request (808, 600);
        grid.rename_requested.connect (rename);
        grid.activated.connect ((position, new_tab) => print ("activated %u %s\n", position, new_tab.to_string ()));
        grid.context_menu_requested.connect ((position) => print ("menu %d\n", position));
        grid.characters_typed.connect ((text) => print ("typed %s\n", text));

        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);

        var fixed = new Gtk.Fixed ();
        fixed.put (grid, 332, 140);
        var window = new Gtk.ApplicationWindow (this) { child = fixed, decorated = false };
        ((Gtk.Widget) window).add_controller (keys);
        window.fullscreen ();
        window.present ();
        grid.grab_focus ();
    }

    private bool on_key (uint keyval, uint keycode, Gdk.ModifierType modifiers) {
        if (keyval == Gdk.Key.h && Gdk.ModifierType.CONTROL_MASK in modifiers) {
            hidden = !hidden;
            load ();
            return true;
        }
        return false;
    }

    private void rename (uint position, Marble.FileCell cell) {
        var text = new Gtk.TextView () {
            wrap_mode = Gtk.WrapMode.WORD_CHAR,
            justification = Gtk.Justification.CENTER
        };
        var name = cell.item.get_display_name ();
        text.buffer.text = name;
        Gtk.TextIter start, end;
        text.buffer.get_start_iter (out start);
        var dot = name.last_index_of_char ('.');
        text.buffer.get_iter_at_offset (out end, dot > 0 ? name.substring (0, dot).char_count () : -1);
        text.buffer.select_range (start, end);
        var frame = new Gtk.Frame (null) { child = text };
        cell.set_editor (frame);
        text.grab_focus ();
    }

    private void load () {
        store.remove_all ();
        if (synthetic > 0) {
            var items = new GLib.Object[synthetic];
            for (int i = 0; i < synthetic; i++) {
                items[i] = new Entry () { name = "file %06d.txt".printf (i), icon = new ThemedIcon ("text-x-generic") };
            }
            store.splice (0, 0, items);
            return;
        }

        var entries = new GenericArray<Entry> ();
        try {
            var children = File.new_for_path (folder).enumerate_children (
                "standard::*,access::can-write,access::can-read", FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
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
                    info = file.query_info ("standard::*,access::can-write,access::can-read", FileQueryInfoFlags.NONE);
                }
                var entry = new Entry () { name = name, icon = info.get_icon () };
                if (info.get_file_type () == FileType.DIRECTORY) {
                    entry.state |= Marble.FileItemState.FOLDER;
                } else if (info.get_content_type ().has_prefix ("image/")) {
                    entry.state |= Marble.FileItemState.IMAGE;
                    entry.path = file.get_uri ();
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
                }
                if (!info.get_attribute_boolean (FileAttribute.ACCESS_CAN_READ)) {
                    emblems += "emblem-unreadable";
                } else if (!info.get_attribute_boolean (FileAttribute.ACCESS_CAN_WRITE)) {
                    emblems += "emblem-readonly";
                }
                entry.emblems = emblems;
                entries.add (entry);
            }
        } catch (Error e) {
            warning ("%s", e.message);
        }
        entries.sort_with_data ((a, b) => {
            var folders = (int) (Marble.FileItemState.FOLDER in b.state) - (int) (Marble.FileItemState.FOLDER in a.state);
            if (folders != 0) {
                return folders;
            }
            var dots = (int) (Marble.FileItemState.HIDDEN in a.state) - (int) (Marble.FileItemState.HIDDEN in b.state);
            return dots != 0 ? dots : strcmp (a.name.casefold (), b.name.casefold ());
        });
        for (uint i = 0; i < entries.length; i++) {
            store.append (entries[i]);
        }
    }
}

public int main (string[] args) {
    return new Example (args).run ();
}
