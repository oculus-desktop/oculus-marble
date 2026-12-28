/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// The places style of Marble.SourceList, drag and drop, the two header bars' buttons and the styled tab bar. Built
// with their sources, to reach what gestures would.

private class Section : Marble.SourceList.ExpandableItem, Marble.SourceListSortable {
    public bool sortable = true;

    public Section (string name) {
        base (name);
        expanded = true;
    }

    public bool allow_dnd_sorting () {
        return sortable;
    }

    // "Home" stays first
    public int compare (Marble.SourceList.Item a, Marble.SourceList.Item b) {
        return (a.name == "Home" ? 0 : 1) - (b.name == "Home" ? 0 : 1);
    }
}

private class Fixture {
    public Gtk.Window window;
    public Marble.SourceList list = new Marble.SourceList ();
    public Section bookmarks = new Section ("Bookmarks");
    public Section storage = new Section ("Storage");
    public Marble.SourceList.Item home;
    public Marble.SourceList.Item documents;
    public Marble.SourceList.Item music;
    public Marble.SourceList.Item disk;
    public string log = "";

    public Fixture () {
        home = item (bookmarks, "Home");
        home.drop_target = true;
        documents = item (bookmarks, "Documents");
        documents.drop_target = true;
        documents.insert_after = true;
        documents.editable = true;
        music = item (bookmarks, "Music");
        music.insert_after = true;
        disk = item (storage, "Disk");
        disk.usage = 0.5;
        list.root.add (bookmarks);
        list.root.add (storage);
        list.places_style = true;
        list.drag_and_drop = true;
        list.files_dropped.connect (on_dropped);
        list.files_inserted.connect (on_inserted);
        bookmarks.user_moved_item.connect (on_moved);
        window = new Gtk.Window () { default_width = 200, default_height = 400, child = list };
        window.present ();
        wait ();
    }

    ~Fixture () {
        window.destroy ();
    }

    private Marble.SourceList.Item item (Section parent, string name) {
        var result = new Marble.SourceList.Item (name) { icon = new ThemedIcon ("folder") };
        parent.add (result);
        return result;
    }

    private void on_dropped (Marble.SourceList.Item item, File[] files, Gdk.DragAction actions) {
        log += "into %s %d;".printf (item.name, files.length);
    }

    private void on_inserted (Marble.SourceList.ExpandableItem parent, int index, File[] files) {
        log += "insert %s %d %d;".printf (parent.name, index, files.length);
    }

    private void on_moved (Marble.SourceList.Item item) {
        log += "moved %s;".printf (item.name);
    }

    public string order () {
        var result = "";
        for (var item = list.get_first_child (bookmarks); item != null; item = list.get_next_item (item)) {
            result += item.name + " ";
        }
        return result.strip ();
    }
}

private class DropDetails : Object {
    public string seen = "";

    public void on_dropped (Marble.SourceList.Item item, File[] files, Gdk.DragAction actions, double x, double y,
                            Gdk.ModifierType state) {
        seen = "%u %d,%d %u".printf ((uint) actions, (int) x, (int) y, (uint) state);
    }
}

private void wait (uint milliseconds = 150) {
    var loop = new MainLoop ();
    Timeout.add (milliseconds, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

private Gtk.Widget? find (Gtk.Widget widget, string css_name, string? css_class = null) {
    if (widget.get_css_name () == css_name && (css_class == null || widget.has_css_class (css_class))) {
        return widget;
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        var found = find (child, css_name, css_class);
        if (found != null) {
            return found;
        }
    }
    return null;
}

/** The row showing a name */
private Gtk.Widget row_of (Gtk.Widget widget, string name) {
    var label = find_label (widget, name);
    assert_nonnull (label);
    var row = label;
    while (!row.has_css_class ("source-row")) {
        row = row.get_parent ();
    }
    return row;
}

private Gtk.Widget? find_label (Gtk.Widget widget, string text) {
    if (widget is Gtk.Label && ((Gtk.Label) widget).label == text) {
        return widget;
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        var found = find_label (child, text);
        if (found != null) {
            return found;
        }
    }
    return null;
}

private T controller<T> (Gtk.Widget widget) {
    var controllers = widget.observe_controllers ();
    for (uint i = 0; i < controllers.get_n_items (); i++) {
        var one = controllers.get_item (i);
        if (one.get_type ().is_a (typeof (T))) {
            return (T) one;
        }
    }
    assert_not_reached ();
}

private Value file_list () {
    File[] files = { File.new_for_path ("/tmp/a") };
    var value = Value (typeof (Gdk.FileList));
    value.set_boxed (new Gdk.FileList.from_array (files));
    return value;
}

private Value content_of (Gdk.ContentProvider content) {
    var formats = content.ref_formats ();
    var value = Value (formats.get_gtypes ()[0]);
    try {
        content.get_value (ref value);
    } catch (Error e) {
        assert_not_reached ();
    }
    return value;
}

private void test_geometry () {
    var f = new Fixture ();
    assert_true (f.list.has_css_class ("source-list-places"));
    assert_cmpint (row_of (f.list, "Home").get_height (), CompareOperator.EQ, 28);
    assert_cmpint (row_of (f.list, "Disk").get_height (), CompareOperator.EQ, 30);
    assert_cmpint (row_of (f.list, "Storage").get_height (), CompareOperator.EQ, 27);
    assert_cmpint (f.list.width_request, CompareOperator.EQ, 133);

    Graphene.Rect bounds;
    var row = row_of (f.list, "Home");
    var icon = find (row, "image");
    while (!icon.visible) {
        icon = icon.get_next_sibling ();
    }
    assert_true (icon.compute_bounds (row, out bounds));
    assert_cmpfloat (bounds.origin.x, CompareOperator.EQ, 12);
    assert_true (find_label (row, "Home").compute_bounds (row, out bounds));
    assert_cmpfloat (bounds.origin.x, CompareOperator.EQ, 34);

    // Off again: as it was
    f.list.places_style = false;
    wait ();
    assert_false (f.list.has_css_class ("source-list-places"));
    assert_nonnull (find (f.list, "listview", "navigation-sidebar"));
    assert_cmpint (row_of (f.list, "Home").height_request, CompareOperator.EQ, -1);
    assert_cmpint (f.list.width_request, CompareOperator.EQ, -1);
}

private void test_eject_spinner_and_footer () {
    var f = new Fixture ();
    var row = row_of (f.list, "Disk");
    var bar = find (row, "levelbar");
    assert_true (bar.visible);
    assert_false (find (row, "button").visible);
    f.disk.activatable = new ThemedIcon ("media-eject-symbolic");
    assert_true (find (row, "button").visible);
    f.disk.busy = true;
    assert_false (find (row, "button").visible);
    assert_true (find (row, "spinner").visible);
    f.disk.usage = -1;
    assert_false (bar.visible);

    var clicks = 0;
    var button = f.list.add_footer_action ("Connect Server…", "video-display-symbolic");
    f.list.add_footer_action ("More", "list-add-symbolic");
    button.clicked.connect (() => clicks++);
    button.clicked ();
    assert_cmpint (clicks, CompareOperator.EQ, 1);
}

private void test_dark () {
    var f = new Fixture ();
    var css = new Gtk.CssProvider ();
    css.load_from_string (".source-list-places { color: white; }");
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css, 900);
    wait ();
    assert_true (f.list.has_css_class ("dark-scheme"));
    css.load_from_string (".source-list-places { color: black; }");
    wait ();
    assert_false (f.list.has_css_class ("dark-scheme"));
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), css);
}

private void test_click () {
    var f = new Fixture ();
    var activated = 0;
    f.documents.activated.connect (() => activated++);
    f.list.click_item (f.documents);
    assert_cmpint (activated, CompareOperator.EQ, 0);
    f.list.activate_on_single_click = true;
    f.list.click_item (f.documents);
    assert_cmpint (activated, CompareOperator.EQ, 1);
    assert_true (f.list.selected == f.documents);
    // Emitted without a button, the gesture opens nothing
    controller<Gtk.GestureClick> (row_of (f.list, "Music")).released (1, 5, 5);
    assert_true (f.list.selected == f.documents);
}

private void test_rename () {
    var f = new Fixture ();
    assert_true (f.list.start_editing_item (f.documents));
    var entry = (Gtk.Entry) find (row_of (f.list, "Documents"), "entry");
    assert_cmpstr (entry.text, CompareOperator.EQ, "Documents");
    var keys = controller<Gtk.EventControllerKey> (entry);
    bool handled;
    Signal.emit_by_name (keys, "key-pressed", (uint) Gdk.Key.a, 0u, 0, out handled);
    assert_false (handled);
    entry.text = "Papers";
    entry.activate ();
    assert_cmpstr (f.documents.name, CompareOperator.EQ, "Papers");

    wait ();
    assert_true (f.list.start_editing_item (f.documents));
    var again = (Gtk.Entry) find (row_of (f.list, "Papers"), "entry");
    again.text = "Nothing";
    Signal.emit_by_name (controller<Gtk.EventControllerKey> (again), "key-pressed", (uint) Gdk.Key.Escape, 0u, 0,
                         out handled);
    assert_true (handled);
    assert_cmpstr (f.documents.name, CompareOperator.EQ, "Papers");
}

private void test_reorder () {
    var f = new Fixture ();
    f.storage.sortable = false;
    assert_null (f.list.drag_content_of (f.disk));
    f.list.drag_and_drop = false;
    assert_null (f.list.drag_content_of (f.music));
    f.list.drag_and_drop = true;
    var content = f.list.drag_content_of (f.music);
    assert_nonnull (content);

    // Not before Home, not into another section, not onto itself
    assert_cmpint (f.list.drag_at (f.home, 4, f.music), CompareOperator.EQ, 0);
    assert_cmpint (f.list.drag_at (f.disk, 4, f.music), CompareOperator.EQ, 0);
    assert_cmpint (f.list.drag_at (f.music, 4, f.music), CompareOperator.EQ, 0);
    assert_false (f.list.finish_drop (content_of (content), Gdk.DragAction.MOVE));

    // Before Documents: the line opens under the row above it
    assert_cmpint (f.list.drag_at (f.documents, 4, f.music), CompareOperator.EQ, Gdk.DragAction.MOVE);
    assert_cmpint (row_of (f.list, "Home").margin_bottom, CompareOperator.EQ, 13);
    wait ();
    assert_true (f.list.finish_drop (content_of (content), Gdk.DragAction.MOVE));
    assert_cmpint (row_of (f.list, "Home").margin_bottom, CompareOperator.EQ, 0);
    assert_cmpstr (f.order (), CompareOperator.EQ, "Home Music Documents");
    assert_cmpstr (f.log, CompareOperator.EQ, "moved Music;");

    // And back, after it
    wait ();
    assert_cmpint (f.list.drag_at (f.documents, 20, f.music), CompareOperator.EQ, Gdk.DragAction.MOVE);
    assert_true (f.list.finish_drop (content_of (content), Gdk.DragAction.MOVE));
    assert_cmpstr (f.order (), CompareOperator.EQ, "Home Documents Music");

    f.bookmarks.sortable = false;
    assert_null (f.list.drag_content_of (f.music));
}

private void test_files () {
    var f = new Fixture ();
    // The upper part of a folder: into it
    assert_cmpint (f.list.drag_at (f.documents, 4, null), CompareOperator.EQ, Gdk.DragAction.COPY);
    assert_true (row_of (f.list, "Documents").has_css_class ("drop-into"));
    assert_true (f.list.finish_drop (file_list (), Gdk.DragAction.COPY));
    assert_false (row_of (f.list, "Documents").has_css_class ("drop-into"));
    // Its lower part: after it
    assert_cmpint (f.list.drag_at (f.documents, 20, null), CompareOperator.EQ, Gdk.DragAction.COPY);
    assert_cmpint (row_of (f.list, "Documents").margin_bottom, CompareOperator.EQ, 13);
    // Over the line's own room nothing changes
    assert_cmpint (f.list.drag_at (f.documents, 35, null), CompareOperator.EQ, Gdk.DragAction.COPY);
    assert_true (f.list.finish_drop (file_list (), Gdk.DragAction.COPY));
    // Home takes them over its whole height; a file's row only below itself
    assert_cmpint (f.list.drag_at (f.home, 20, null), CompareOperator.EQ, Gdk.DragAction.COPY);
    assert_true (row_of (f.list, "Home").has_css_class ("drop-into"));
    assert_cmpint (f.list.drag_at (f.music, 4, null), CompareOperator.EQ, 0);
    assert_cmpint (f.list.drag_at (f.disk, 4, null), CompareOperator.EQ, 0);
    assert_false (f.list.finish_drop (file_list (), Gdk.DragAction.COPY));
    assert_cmpstr (f.log, CompareOperator.EQ, "into Documents 1;insert Bookmarks 2 1;");
    // A source that only asks is answered with asking; where the drop was comes with it
    var details = new DropDetails ();
    f.list.files_dropped.connect (details.on_dropped);
    assert_cmpint (f.list.drag_at (f.documents, 4, null, Gdk.DragAction.ASK), CompareOperator.EQ, Gdk.DragAction.ASK);
    assert_true (f.list.finish_drop (file_list (), Gdk.DragAction.ASK, 7, 9, Gdk.ModifierType.ALT_MASK));
    assert_cmpstr (details.seen, CompareOperator.EQ,
                   "%u 7,9 %u".printf ((uint) Gdk.DragAction.ASK, (uint) Gdk.ModifierType.ALT_MASK));
}

private class Hover : Object {
    public Gdk.DragAction answer = 0;
    public string seen = "";

    public Gdk.DragAction on_hover (Marble.SourceList.Item item, int index, File[] files, Gdk.DragAction offered) {
        seen = "%s %d %d %u".printf (item.name, index, files.length, (uint) offered);
        return answer;
    }
}

private void test_files_hover () {
    var f = new Fixture ();
    // With nothing to say, a source that only moves is not turned away
    assert_cmpint (f.list.drag_at (f.documents, 4, null, Gdk.DragAction.MOVE), CompareOperator.EQ,
                   Gdk.DragAction.MOVE);
    assert_cmpint (f.list.drag_at (f.documents, 4, null, Gdk.DragAction.LINK), CompareOperator.EQ,
                   Gdk.DragAction.LINK);
    var every = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK;
    var hover = new Hover ();
    f.list.files_hover.connect (hover.on_hover);
    // Refused: nothing lights and nothing can be dropped
    assert_cmpint (f.list.drag_at (f.documents, 4, null), CompareOperator.EQ, 0);
    assert_false (row_of (f.list, "Documents").has_css_class ("drop-into"));
    assert_cmpint (row_of (f.list, "Documents").margin_bottom, CompareOperator.EQ, 0);
    assert_false (f.list.finish_drop (file_list (), Gdk.DragAction.COPY));
    assert_cmpstr (hover.seen, CompareOperator.EQ, "Documents -1 0 %u".printf ((uint) every));

    hover.answer = Gdk.DragAction.MOVE;
    assert_cmpint (f.list.drag_at (f.documents, 4, null), CompareOperator.EQ, Gdk.DragAction.MOVE);
    assert_true (row_of (f.list, "Documents").has_css_class ("drop-into"));
    // Below it: into the section, after it
    assert_cmpint (f.list.drag_at (f.documents, 20, null), CompareOperator.EQ, Gdk.DragAction.MOVE);
    assert_cmpstr (hover.seen, CompareOperator.EQ, "Bookmarks 2 0 %u".printf ((uint) every));
    // An answer the source does not offer
    assert_cmpint (f.list.drag_at (f.documents, 4, null, Gdk.DragAction.COPY), CompareOperator.EQ, 0);
    assert_cmpint (f.list.drag_at (f.documents, 4, null, Gdk.DragAction.ASK), CompareOperator.EQ, Gdk.DragAction.ASK);
}

private void test_pinned_rename_and_selection () {
    var f = new Fixture ();
    assert_nonnull (f.list.drag_content_of (f.music));
    f.music.draggable = false;
    assert_null (f.list.drag_content_of (f.music));

    // Leaving a name being edited keeps it, unless told otherwise
    foreach (var keep in new bool[] { true, false }) {
        f.documents.name = "Documents";
        f.list.commit_on_focus_leave = keep;
        wait ();
        assert_true (f.list.start_editing_item (f.documents));
        wait ();
        var entry = (Gtk.Entry) find (row_of (f.list, "Documents"), "entry");
        entry.text = "Typed";
        f.window.set_focus (null);
        wait ();
        assert_false (f.list.editing);
        assert_cmpstr (f.documents.name, CompareOperator.EQ, keep ? "Typed" : "Documents");
    }

    // Selecting inside a closed section without opening it
    f.storage.expanded = false;
    wait ();
    f.list.expand_on_select = false;
    f.list.selected = f.disk;
    wait ();
    assert_true (f.list.selected == f.disk);
    assert_false (f.storage.expanded);
    f.list.selected = null;
    f.list.expand_on_select = true;
    f.list.selected = f.disk;
    assert_true (f.storage.expanded);
}

private void test_drop_target () {
    var f = new Fixture ();
    var view = find (f.list, "listview");
    var target = controller<Gtk.DropTarget> (view);
    var row = row_of (f.list, "Documents");
    Graphene.Point at;
    assert_true (row.compute_point (view, { 50, 4 }, out at));
    Gdk.DragAction action;
    Signal.emit_by_name (target, "motion", (double) at.x, (double) at.y, out action);
    assert_cmpint (action, CompareOperator.EQ, Gdk.DragAction.COPY);
    assert_true (row.has_css_class ("drop-into"));
    Signal.emit_by_name (target, "leave");
    assert_false (row.has_css_class ("drop-into"));
    // Below the last row there is nothing to drop onto
    Signal.emit_by_name (target, "enter", 50.0, 390.0, out action);
    assert_cmpint (action, CompareOperator.EQ, 0);
    bool taken;
    Signal.emit_by_name (target, "drop", file_list (), 50.0, 390.0, out taken);
    assert_false (taken);
    f.list.drag_and_drop = false;
    Signal.emit_by_name (target, "motion", (double) at.x, (double) at.y, out action);
    assert_cmpint (action, CompareOperator.EQ, 0);
}

private void test_move_child () {
    var f = new Fixture ();
    assert_cmpint (f.bookmarks.index_of_child (f.music), CompareOperator.EQ, 2);
    f.bookmarks.move_child (f.music, 1);
    wait ();
    assert_cmpstr (f.order (), CompareOperator.EQ, "Home Music Documents");
}

private void test_source_list_is_freed () {
    var list = new Marble.SourceList ();
    var section = new Section ("Bookmarks");
    var item = new Marble.SourceList.Item ("a");
    section.add (item);
    list.root.add (section);
    list.places_style = true;
    list.add_footer_action ("x", "folder");
    var window = new Gtk.Window () { child = list };
    window.present ();
    wait ();
    var freed = false;
    list.weak_ref (() => freed = true);
    window.destroy ();
    window = null;
    list = null;
    wait ();
    assert_true (freed);
}

private void test_header_split () {
    var settings = Gtk.Settings.get_default ();
    settings.gtk_decoration_layout = "close:maximize";
    var start = new Gtk.HeaderBar ();
    var end = new Adw.HeaderBar ();
    Marble.follow_window_controls (start, end);
    assert_cmpstr (start.decoration_layout, CompareOperator.EQ, "close:");
    assert_cmpstr (end.decoration_layout, CompareOperator.EQ, ":maximize");
    settings.gtk_decoration_layout = ":minimize,close";
    assert_cmpstr (start.decoration_layout, CompareOperator.EQ, ":");
    assert_cmpstr (end.decoration_layout, CompareOperator.EQ, ":minimize,close");
    settings.gtk_decoration_layout = "menu";
    assert_cmpstr (start.decoration_layout, CompareOperator.EQ, "menu:");
    assert_cmpstr (end.decoration_layout, CompareOperator.EQ, ":");

    // Either bar may go first
    end = null;
    settings.gtk_decoration_layout = "close:";
    assert_cmpstr (start.decoration_layout, CompareOperator.EQ, "close:");
    var freed = false;
    start.weak_ref (() => freed = true);
    start = null;
    assert_true (freed);
    settings.gtk_decoration_layout = "close:maximize";
}

private void test_tab_bar_lined () {
    var view = new Adw.TabView ();
    var bar = new Adw.TabBar ();
    var manager = Adw.StyleManager.get_default ();
    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
    Marble.style_tab_bar (bar, Marble.TabStyle.LINED);
    assert_true (bar.has_css_class ("marble-lined"));
    // The close button goes to the side the window's is on
    var settings = bar.get_settings ();
    var layout = settings.gtk_decoration_layout;
    settings.gtk_decoration_layout = "close:maximize";
    assert_true (bar.inverted);
    settings.gtk_decoration_layout = ":minimize,maximize,close";
    assert_false (bar.inverted);
    settings.gtk_decoration_layout = layout;
    bar.view = view;
    var pinned = view.append_pinned (new Gtk.Label ("pinned"));
    pinned.icon = new ThemedIcon ("text-html-symbolic");
    view.append (new Gtk.Label ("one"));
    view.append (new Gtk.Label ("two"));
    view.selected_page = view.append (new Gtk.Label ("three"));
    var window = new Gtk.Window () { child = bar, default_width = 900, decorated = false };
    window.present ();
    var loop = new MainLoop ();
    Timeout.add (300, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
    assert_cmpint (bar.get_height (), CompareOperator.EQ, 36);
    // The line under the header bar, and the one below it
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (window).snapshot (snapshot, window.get_width (), window.get_height ());
    var texture = window.get_renderer ().render_texture (snapshot.to_node (), null);
    var downloader = new Gdk.TextureDownloader (texture);
    downloader.set_format (Gdk.MemoryFormat.R8G8B8A8);
    size_t stride;
    var data = downloader.download_bytes (out stride).get_data ();
    assert_cmpint (data[stride * 0 + 4 * 700], CompareOperator.EQ, 0x13);
    assert_cmpint (data[stride * 1 + 4 * 700], CompareOperator.EQ, 0x24);
    Marble.style_tab_bar (bar);
    assert_false (bar.has_css_class ("marble-lined"));
    window.destroy ();
}

private void test_tab_bar () {
    var view = new Adw.TabView ();
    var bar = new Adw.TabBar ();
    var manager = Adw.StyleManager.get_default ();
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    Marble.style_tab_bar (bar);
    assert_true (bar.has_css_class ("marble-tabs"));
    assert_false (bar.autohide);
    assert_false (bar.expand_tabs);
    assert_true (bar.inverted);
    bar.view = view;
    var window = new Gtk.Window () { child = bar, default_width = 700 };
    window.present ();
    view.append (new Gtk.Label ("one"));
    view.append (new Gtk.Label ("two"));
    wait (400);
    var tab = find (bar, "tab");
    assert_cmpint (tab.get_height (), CompareOperator.EQ, 30); // and its border
    assert_cmpint (tab.get_width (), CompareOperator.EQ, 217);
    assert_true (tab.get_parent ().overflow == Gtk.Overflow.VISIBLE);

    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
    assert_true (bar.has_css_class ("dark-scheme"));
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    assert_false (bar.has_css_class ("dark-scheme"));

    var other = new Adw.TabView ();
    bar.view = other;
    other.append (new Gtk.Label ("three"));
    wait ();

    var freed = false;
    bar.weak_ref (() => freed = true);
    window.destroy ();
    window = null;
    bar = null;
    tab = null;
    wait ();
    assert_true (freed);
    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
}

public int main (string[] args) {
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.init (ref args);
    Adw.init ();
    Test.add_func ("/places/geometry", test_geometry);
    Test.add_func ("/places/eject-spinner-footer", test_eject_spinner_and_footer);
    Test.add_func ("/places/dark", test_dark);
    Test.add_func ("/places/click", test_click);
    Test.add_func ("/places/rename", test_rename);
    Test.add_func ("/places/reorder", test_reorder);
    Test.add_func ("/places/files", test_files);
    Test.add_func ("/places/drop-target", test_drop_target);
    Test.add_func ("/places/files-hover", test_files_hover);
    Test.add_func ("/places/pinned-rename-selection", test_pinned_rename_and_selection);
    Test.add_func ("/places/move-child", test_move_child);
    Test.add_func ("/places/freed", test_source_list_is_freed);
    Test.add_func ("/header-split/follows-the-layout", test_header_split);
    Test.add_func ("/tab-bar/style", test_tab_bar);
    Test.add_func ("/tab-bar-lined/style", test_tab_bar_lined);
    return Test.run ();
}
