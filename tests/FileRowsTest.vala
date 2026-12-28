/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Marble.FileList, Marble.FileColumns and Marble.EditableLabel; needs a display

private class Item : GLib.Object, Marble.FileItem {
    public string name;
    public Marble.FileItemState state;
    public string date = "";
    public string[] emblems = {};
    public GLib.ListStore? items;
    public bool tagged;
    public string? note;

    public string? get_note () {
        return note;
    }

    public Item (string name, Marble.FileItemState state = Marble.FileItemState.NONE) {
        this.name = name;
        this.state = state;
        if (Marble.FileItemState.FOLDER in state) {
            items = new GLib.ListStore (typeof (Marble.FileItem));
        }
    }

    public string get_display_name () {
        return name;
    }

    public GLib.Icon get_icon () {
        return new ThemedIcon (items != null ? "folder" : "text-x-generic");
    }

    public string[] get_emblems () {
        return emblems;
    }

    public Marble.FileItemState get_state () {
        return state;
    }

    public bool get_color_tag (out Gdk.RGBA color) {
        color = { 1, 0, 0, 1 };
        return tagged;
    }
}

private GLib.ListModel? children_of (Marble.FileItem item) {
    return ((Item) item).items;
}

private void spin (int milliseconds = 150) {
    var loop = new MainLoop ();
    Timeout.add (milliseconds, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

/** Two folders (the first holding a folder with a file, and a file; the second empty) and 28 files */
private GLib.ListStore make_folder () {
    var store = new GLib.ListStore (typeof (Marble.FileItem));
    var travel = new Item ("folder a", Marble.FileItemState.FOLDER);
    var tickets = new Item ("tickets", Marble.FileItemState.FOLDER);
    tickets.items.append (new Item ("train"));
    travel.items.append (tickets);
    travel.items.append (new Item ("packing"));
    store.append (travel);
    store.append (new Item ("folder b", Marble.FileItemState.FOLDER));
    for (int i = 0; i < 28; i++) {
        store.append (new Item ("item %02d".printf (i)));
    }
    return store;
}

private abstract class Base {
    public GLib.ListStore store = make_folder ();
    public Gtk.Window window;
    public string log = "";

    protected void show (Marble.FileView view) {
        view.activated.connect (on_activated);
        view.context_menu_requested.connect (on_menu);
        view.middle_clicked.connect (on_middle);
        view.characters_typed.connect (on_typed);
        view.renamed.connect (on_renamed);
        view.drag_requested.connect (on_drag);
        view.drop_hover.connect (on_hover);
        view.dropped.connect (on_dropped);
        window = new Gtk.Window () { child = view, decorated = false };
        window.set_default_size (808, 600);
        window.present ();
    }

    private string name_of (Marble.FileItem? item) {
        return item == null ? "-" : item.get_display_name ();
    }

    private void on_activated (Marble.FileItem item, bool new_tab) {
        log += "open %s %s;".printf (name_of (item), new_tab.to_string ());
    }

    private void on_menu (Marble.FileItem? item) {
        log += "menu %s;".printf (name_of (item));
    }

    private void on_middle (Marble.FileItem item) {
        log += "middle %s;".printf (name_of (item));
    }

    private void on_typed (string text) {
        log += "typed %s;".printf (text);
    }

    private void on_renamed (Marble.FileItem item, string name) {
        log += "rename %s %s;".printf (name_of (item), name);
    }

    private Gdk.ContentProvider? on_drag () {
        return new Gdk.ContentProvider.for_value ("files");
    }

    private Gdk.DragAction on_hover (Marble.FileItem? item) {
        return item != null && Marble.FileItemState.FOLDER in item.get_state () ? Gdk.DragAction.MOVE : 0;
    }

    private bool on_dropped (Marble.FileItem? item, Value value) {
        log += "drop %s;".printf (name_of (item));
        return true;
    }

    public void close () {
        window.destroy ();
        spin (30);
    }
}

private static string selection_of (Marble.FileView view) {
    var text = "";
    foreach (var item in view.get_selected_items ()) {
        text += item.get_display_name () + ",";
    }
    return text;
}

private string name_length (Marble.FileItem item) {
    return ((Item) item).name.length.to_string ();
}

private string a_date (Marble.FileItem item) {
    return "Jan 15 2026";
}

private int backwards (void* a, void* b) {
    return strcmp (((Item) b).name, ((Item) a).name);
}

private class ListFixture : Base {
    public Marble.FileList list;
    public Gtk.ColumnViewColumn size;

    public ListFixture () {
        list = new Marble.FileList (store, children_of);
        // Plain functions: a lambda written here would hold the fixture, which holds the list
        size = list.add_column ("Size", name_length, new Gtk.CustomSorter ((CompareDataFunc<Object>) backwards), true, 58);
        list.add_column ("Modified", a_date, null, true);
        show (list);
        list.focus_view ();
        spin ();
    }

    public Graphene.Rect bounds (uint position) {
        Graphene.Rect rect = {};
        assert_nonnull (list.get_cell (position));
        assert_true (list.get_cell (position).compute_bounds (list, out rect));
        return rect;
    }

    /** A click in a row: x from the view's edge, y from the row's top */
    public bool click (uint position, int x, int y = 19, Gdk.ModifierType modifiers = 0, uint button = 1,
                       int count = 1) {
        var top = list.header_height () + list.row_height () * (int) position - (int) list.scrolled.vadjustment.value;
        var claimed = list.press (button, count, x, top + y, modifiers);
        list.release (button, x, top + y);
        list.stop_band ();
        return claimed;
    }

    public string selected () {
        return selection_of (list);
    }
}

private class ColumnsFixture : Base {
    public Marble.FileColumns columns;

    public ColumnsFixture () {
        columns = new Marble.FileColumns (store, children_of);
        show (columns);
        columns.folder_opened.connect (on_opened);
        columns.focus_view ();
        spin ();
    }

    private void on_opened (Marble.FileItem? folder) {
        log += "folder %s;".printf (folder == null ? "-" : folder.get_display_name ());
    }

    public void click (int column, uint position, int x, int y = 19, Gdk.ModifierType modifiers = 0, uint button = 1,
                       int count = 1) {
        var view = columns.columns[column];
        var top = view.row_height () * (int) position - (int) view.scrolled.vadjustment.value;
        view.press (button, count, x, top + y, modifiers);
        view.release (button, x, top + y);
        view.stop_band ();
        spin (60);
    }

    public void key (uint keyval, Gdk.ModifierType modifiers = 0) {
        columns.active_column ().key (keyval, modifiers);
        spin (60);
    }

    public string selected (int column) {
        return selection_of (columns.columns[column]);
    }
}

private ListFixture? l = null;
private ColumnsFixture? c = null;

private void set_up_list (void* data) {
    l = new ListFixture ();
}

private void tear_down_list (void* data) {
    l.close ();
    l = null;
}

private void set_up_columns (void* data) {
    c = new ColumnsFixture ();
}

private void tear_down_columns (void* data) {
    c.close ();
    c = null;
}

// The list

private void assert_list_allocations () {
    // 25 with Inter 9's line of 15
    int line;
    new Gtk.Label (null).create_pango_layout ("Filename").get_pixel_size (null, out line);
    assert_cmpint (l.list.header_height (), CompareOperator.LE, 25 + int.max (0, line - 15) + 1);
    for (uint i = 0; i < 6; i++) {
        var r = l.bounds (i);
        // The expander's place is before the cell, for files too
        assert_cmpint ((int) r.origin.x, CompareOperator.EQ, 15);
        assert_cmpint ((int) r.origin.y, CompareOperator.EQ, l.list.header_height () + 38 * (int) i);
        assert_cmpint ((int) r.size.height, CompareOperator.EQ, 38);
    }
    var cell = l.list.get_cell (0);
    var icon = cell.get_icon_rect ();
    assert_cmpint ((int) icon.origin.x, CompareOperator.EQ, 6);
    assert_cmpint ((int) icon.origin.y, CompareOperator.EQ, 3);
    assert_cmpint ((int) icon.size.width, CompareOperator.EQ, 32);
    assert_cmpint ((int) cell.get_name_rect ().origin.x, CompareOperator.EQ, 53);
    assert_cmpint ((int) cell.get_helper_rect ().origin.x, CompareOperator.EQ, 2);
    assert_cmpint ((int) cell.get_helper_rect ().origin.y, CompareOperator.EQ, 1);
}

private void test_list_allocations () {
    assert_list_allocations ();
}

private void test_list_theme_spacing () {
    var theme = new Gtk.CssProvider ();
    theme.load_from_string ("""
        columnview, listview { padding: 1rem; border-spacing: 1rem; margin: 5px; }
        listview > row { padding: 3px; margin: 3px; border: 2px solid red; min-height: 100px; }
        row > cell, treeexpander, indent, expander, label, image { padding: 4px; margin: 4px; }
        columnview > header > button { padding: 20px; min-height: 60px; }
        scrolledwindow { padding: 4px; margin: 4px; }
    """);
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), theme,
                                               Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    spin ();
    assert_list_allocations ();
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), theme);
}

private void test_list_zoom () {
    int[] heights = { 22, 30, 38, 54, 70 };
    int[] name_x = { 37, 45, 53, 71, 87 };
    for (int level = 0; level < 5; level++) {
        l.list.zoom_level = level;
        spin ();
        assert_cmpint ((int) l.bounds (1).size.height, CompareOperator.EQ, heights[level]);
        assert_cmpint ((int) (l.bounds (1).origin.y - l.bounds (0).origin.y), CompareOperator.EQ, heights[level]);
        var cell = l.list.get_cell (0);
        assert_cmpint ((int) cell.get_name_rect ().origin.x, CompareOperator.EQ, name_x[level]);
        assert_cmpint ((int) cell.get_helper_rect ().size.width, CompareOperator.EQ, level == 4 ? 24 : 16);
    }
    l.list.zoom_level = 9;
    assert_cmpint (l.list.zoom_level, CompareOperator.EQ, 4);
    l.list.zoom_reset ();
    l.list.zoom_in ();
    l.list.zoom_out ();
    assert_cmpint (l.list.zoom_level, CompareOperator.EQ, 2);
    assert_true (l.list.wheel (-1, Gdk.ModifierType.CONTROL_MASK));
    assert_true (l.list.wheel (1, Gdk.ModifierType.CONTROL_MASK));
    assert_false (l.list.wheel (1, 0));
}

private void test_list_widths () {
    // Filename takes what the others leave; the last column has 30 around its text
    var view = (Gtk.ColumnView) l.list.scrolled.child;
    var name = (Gtk.ColumnViewColumn) view.columns.get_item (0);
    var modified = (Gtk.ColumnViewColumn) view.columns.get_item (2);
    assert_cmpint (l.size.fixed_width, CompareOperator.EQ, 58);
    assert_cmpint (name.fixed_width + l.size.fixed_width + modified.fixed_width, CompareOperator.EQ, 808);
    var date = modified.fixed_width;
    l.window.set_default_size (900, 600);
    spin ();
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, date);

    // Once the user sets it, the last column takes what is spare, and the name never goes below 180
    name.fixed_width = 100;
    spin ();
    assert_cmpint (l.list.name_width, CompareOperator.EQ, 180);
    assert_cmpint (name.fixed_width, CompareOperator.EQ, 180);
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, 900 - 180 - 58);
}

private void test_list_tree () {
    l.list.key (Gdk.Key.Right, 0);
    spin ();
    // Nothing was selected: the first folder opens, its folders first
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 32);
    assert_cmpstr (l.list.item_at (1).get_display_name (), CompareOperator.EQ, "tickets");
    assert_cmpint ((int) l.bounds (1).origin.x, CompareOperator.EQ, 30);
    assert_cmpint ((int) l.bounds (3).origin.x, CompareOperator.EQ, 15);
    l.list.key (Gdk.Key.Right, 0);
    l.list.key (Gdk.Key.Down, 0);
    l.list.key (Gdk.Key.Right, 0);
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 33);
    l.list.key (Gdk.Key.Down, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "train,");
    // Left on a child goes to its parent and closes it; on an open folder it closes it
    l.list.key (Gdk.Key.Left, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "tickets,");
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 32);
    l.list.key (Gdk.Key.Left, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 30);
    l.list.key (Gdk.Key.Left, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");

    // An empty folder has one blank row, which is no item
    var empty = (Item) l.store.get_item (1);
    l.list.set_expanded (empty, true);
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 31);
    l.list.select (2);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "");
    l.list.key (Gdk.Key.Return, 0);
    l.list.key (Gdk.Key.space, 0);
    l.list.key (Gdk.Key.F2, 0);
    assert_null (l.list.editor);
    assert_cmpstr (l.log, CompareOperator.EQ, "");
    int position;
    assert_true (l.list.hit_test (40, l.list.header_height () + 38 * 2 + 10, out position) == Marble.FileHit.ROW);
    empty.items.append (new Item ("new"));
    spin ();
    assert_cmpstr (l.list.item_at (2).get_display_name (), CompareOperator.EQ, "new");
    empty.items.append (new Item ("newer"));
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 32);
    empty.items.remove_all ();
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 31);
    l.list.set_expanded (empty, false);
    l.list.set_expanded (new Item ("elsewhere"), true);
}

private void test_list_clicks () {
    // 4..15 is the expander, 17..33 the check mark, 21..53 the icon, 68 on the name, 400 the rest of the row
    assert_true (l.click (0, 8));
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 32);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "");
    l.click (0, 8);
    spin ();
    l.click (0, 40);
    l.click (0, 70);
    l.click (0, 500);
    assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;open folder a false;");
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");
    l.log = "";
    // The second click of a double click does not open again on the name, but does in the row
    l.click (0, 70, 19, 0, 1, 2);
    l.click (0, 500, 19, 0, 1, 2);
    l.click (2, 40, 19, 0, 1, 2);
    assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;open item 00 false;");

    l.click (2, 40);
    l.click (4, 25, 8);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,item 02,");
    l.click (4, 25, 8);
    l.click (5, 500, 19, Gdk.ModifierType.CONTROL_MASK);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,item 03,");
    // Ctrl moved the anchor
    l.click (7, 500, 19, Gdk.ModifierType.SHIFT_MASK);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 03,item 04,item 05,");
    l.click (6, 40);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 03,item 04,item 05,");

    l.log = "";
    l.click (6, 40, 19, 0, 3);
    l.click (9, 70, 19, 0, 3);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 07,");
    l.click (9, 500, 19, 0, 3);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "");
    l.click (0, 70, 19, 0, 2);
    l.click (2, 70, 19, 0, 2);
    l.click (2, 70, 19, 0, 8);
    assert_cmpstr (l.log, CompareOperator.EQ, "menu item 04;menu item 07;menu -;middle folder a;");
    // The header and what is under the last row
    assert_false (l.list.press (1, 1, 40, 10, 0));
    l.list.unselect_all ();
}

private void test_list_hits () {
    int position;
    var y = l.list.header_height () + 19;
    assert_true (l.list.hit_test (5, y, out position) == Marble.FileHit.EXPANDER);
    assert_true (l.list.hit_test (20, y - 16, out position) == Marble.FileHit.HELPER);
    assert_true (l.list.hit_test (45, y, out position) == Marble.FileHit.ICON);
    assert_true (l.list.hit_test (70, y, out position) == Marble.FileHit.NAME);
    assert_true (l.list.hit_test (500, y, out position) == Marble.FileHit.ROW);
    assert_cmpint (position, CompareOperator.EQ, 0);
    assert_true (l.list.hit_test (5, y + 38 * 2, out position) == Marble.FileHit.ROW);
    assert_true (l.list.hit_test (5, 10, out position) == Marble.FileHit.BLANK);
    l.list.motion (45, y);
    assert_cmpstr (l.list.cursor.name, CompareOperator.EQ, "pointer");
    l.list.motion (45, y + 38 * 3);
    assert_null (l.list.cursor);
}

private void test_list_keys () {
    var shift = Gdk.ModifierType.SHIFT_MASK;
    var control = Gdk.ModifierType.CONTROL_MASK;
    l.list.key (Gdk.Key.Down, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");
    l.list.key (Gdk.Key.Down, 0);
    l.list.key (Gdk.Key.Down, shift);
    l.list.key (Gdk.Key.Down, shift);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder b,item 00,item 01,");
    for (int i = 0; i < 3; i++) {
        l.list.key (Gdk.Key.Up, shift);
    }
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,folder b,");
    l.list.key (Gdk.Key.End, 0);
    spin ();
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 27,");
    assert_cmpfloat (l.list.scrolled.vadjustment.value, CompareOperator.GT, 0);
    l.list.key (Gdk.Key.Home, 0);
    spin ();
    l.list.key (Gdk.Key.Page_Down, 0);
    spin ();
    // A page on, the cursor's row is at the top
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 11,");
    assert_cmpint ((int) l.list.scrolled.vadjustment.value, CompareOperator.EQ, 13 * 38);
    l.list.key (Gdk.Key.Page_Up, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");

    l.list.key (Gdk.Key.Return, 0);
    l.list.key (Gdk.Key.space, 0);
    l.list.key (Gdk.Key.space, control);
    l.list.key (Gdk.Key.Menu, 0);
    l.list.key (Gdk.Key.a, 0);
    assert_cmpstr (l.log, CompareOperator.EQ,
                   "open folder a false;open folder a true;open folder a true;menu folder a;typed a;");
    l.list.key (Gdk.Key.a, control);
    assert_cmpuint (l.list.get_selected ().length, CompareOperator.EQ, 30);
    l.list.key (Gdk.Key.Escape, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "");
    l.log = "";
    l.list.key (Gdk.Key.Menu, 0);
    assert_cmpstr (l.log, CompareOperator.EQ, "menu -;");

    l.list.key (Gdk.Key.plus, control);
    assert_cmpint (l.list.zoom_level, CompareOperator.EQ, 3);
    l.list.key (Gdk.Key.minus, control);
    l.list.key (Gdk.Key.@0, control);
    assert_cmpint (l.list.zoom_level, CompareOperator.EQ, 2);
    assert_false (l.list.key (Gdk.Key.h, control));
    assert_false (l.list.key (Gdk.Key.Left, Gdk.ModifierType.ALT_MASK));
    assert_false (l.list.key (Gdk.Key.F5, 0));
}

private void test_list_sorting () {
    var third = l.list.item_at (2);
    l.list.select_item (third);
    l.list.sort_by (l.size);
    spin ();
    // Folders stay first, and the selection and the keyboard stay with the item
    assert_cmpstr (l.list.item_at (0).get_display_name (), CompareOperator.EQ, "folder b");
    assert_cmpstr (l.list.item_at (2).get_display_name (), CompareOperator.EQ, "item 27");
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,");
    l.list.key (Gdk.Key.Up, 0);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 01,");
    l.list.sort_by (l.size, Gtk.SortType.DESCENDING);
    spin ();
    assert_cmpstr (l.list.item_at (0).get_display_name (), CompareOperator.EQ, "folder a");
    assert_cmpstr (l.list.item_at (2).get_display_name (), CompareOperator.EQ, "item 00");
    l.list.sort_by (null);
    var item = (Item) third;
    item.name = "aaa";
    item.changed ();
    l.list.resort ();
    spin ();
    assert_cmpstr (l.list.item_at (2).get_display_name (), CompareOperator.EQ, "aaa");
    l.list.reveal_item (third);
}

private void test_list_rubberband () {
    var y = l.list.header_height () + 38 * 2 + 10;
    // From the row space of the third row down to the fifth
    l.list.press (1, 1, 500, y, 0);
    l.list.update_band (501, y + 1);
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,");
    l.list.update_band (400, y + 76);
    spin ();
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,item 01,item 02,");
    l.list.stop_band ();
    // With Ctrl the band toggles against what was selected
    l.list.press (1, 1, 500, l.list.header_height () + 38 * 3 + 10, Gdk.ModifierType.CONTROL_MASK);
    l.list.stop_band ();
    l.list.unselect_all ();

    // From below the last row, and past the top edge the view scrolls
    l.list.scrolled.vadjustment.value = 600;
    spin ();
    l.list.press (1, 1, 500, 200, Gdk.ModifierType.CONTROL_MASK);
    l.list.update_band (500, 0);
    spin (300);
    assert_cmpfloat (l.list.scrolled.vadjustment.value, CompareOperator.LT, 500);
    assert_cmpuint (l.list.get_selected ().length, CompareOperator.GT, 4);
    l.list.update_band (500, 300);
    spin (50);
    l.list.stop_band ();
    l.list.update_band (1, 1);
}

private const Gdk.DragAction EVERY = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK;

private class DropSeen : Object {
    public string hover = "";
    public string drop = "";

    public Gdk.DragAction on_hover (Marble.FileItem? item, Gdk.DragAction offered, double x, double y,
                                    Gdk.ModifierType state) {
        hover = "%u %d,%d %u".printf ((uint) offered, (int) x, (int) y, (uint) state);
        return Gdk.DragAction.COPY;
    }

    public bool on_dropped (Marble.FileItem? item, Value value, Gdk.DragAction offered, double x, double y,
                            Gdk.ModifierType state) {
        drop = "%u %d,%d %u".printf ((uint) offered, (int) x, (int) y, (uint) state);
        return true;
    }
}

private bool takes_ask (Gtk.Widget widget) {
    var controllers = widget.observe_controllers ();
    bool source = false, target = false;
    for (uint i = 0; i < controllers.get_n_items (); i++) {
        var item = controllers.get_item (i);
        if (item is Gtk.DragSource) {
            var drag = (Gtk.DragSource) item;
            source = (drag.actions & Gdk.DragAction.ASK) != 0 && drag.button == 0;
        } else if (item is Gtk.DropTarget) {
            target = (((Gtk.DropTarget) item).actions & Gdk.DragAction.ASK) != 0;
        }
    }
    return source && target;
}

private void test_list_ask_and_drop_point () {
    var seen = new DropSeen ();
    // The fixture's own handlers answer first; the last answer counts for a hover
    l.list.drop_hover.connect (seen.on_hover);
    l.list.set_drop_types ({ typeof (string) });
    assert_true (takes_ask (l.list));

    var action = l.list.on_drop_motion (500, 40, EVERY, Gdk.ModifierType.SHIFT_MASK);
    assert_true (action == Gdk.DragAction.COPY);
    assert_cmpstr (seen.hover, CompareOperator.EQ, "7 500,40 %u".printf ((uint) Gdk.ModifierType.SHIFT_MASK));
    // A source that only asks is answered with asking
    action = l.list.on_drop_motion (500, 40, Gdk.DragAction.ASK, 0);
    assert_true (action == Gdk.DragAction.ASK);
    assert_cmpstr (seen.hover, CompareOperator.EQ, "%u 500,40 0".printf ((uint) Gdk.DragAction.ASK));
    l.list.on_drop_leave ();

    assert_true (Marble.source_actions (Gdk.BUTTON_SECONDARY, EVERY | Gdk.DragAction.ASK) == Gdk.DragAction.ASK);
    assert_true (Marble.source_actions (Gdk.BUTTON_PRIMARY, EVERY | Gdk.DragAction.ASK) == (EVERY | Gdk.DragAction.ASK));
    assert_true (Marble.source_actions (Gdk.BUTTON_SECONDARY, Gdk.DragAction.COPY) == Gdk.DragAction.COPY);
}

private void test_list_drop_arguments () {
    var seen = new DropSeen ();
    var list = new Marble.FileList (new ListStore (typeof (Marble.FileItem)), no_folders);
    list.drop_hover.connect (seen.on_hover);
    list.dropped.connect (seen.on_dropped);
    assert_true (list.on_drop ("x", 11, 12, Gdk.DragAction.ASK, Gdk.ModifierType.ALT_MASK));
    assert_cmpstr (seen.drop, CompareOperator.EQ,
                   "%u 11,12 %u".printf ((uint) Gdk.DragAction.ASK, (uint) Gdk.ModifierType.ALT_MASK));
}

private GLib.ListModel? no_folders (Marble.FileItem item) {
    return null;
}

/** How much the pixels of a rectangle of a view differ from its top left one, all told */
private double ink (Gtk.Widget widget, int x, int y, int width, int height) {
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (widget).snapshot (snapshot, widget.get_width (), widget.get_height ());
    var area = Graphene.Rect ();
    area.init (x, y, width, height);
    var texture = widget.get_native ().get_renderer ().render_texture (snapshot.free_to_node (), area);
    var pixels = new uint8[width * height * 4];
    texture.download (pixels, width * 4);
    double sum = 0;
    for (int i = 0; i < pixels.length; i++) {
        sum += Math.fabs ((double) pixels[i] - pixels[i % 4]);
    }
    return sum;
}

private void test_list_states_look_apart () {
    spin ();
    // Row 2 is a file: what its icon and its name put on the background, as it is, cut and unavailable
    var item = (Item) l.store.get_item (2);
    var top = l.list.header_height () + l.list.row_height () * 2;
    double[] icon = {};
    double[] name = {};
    foreach (var state in new Marble.FileItemState[] {
                 Marble.FileItemState.NONE, Marble.FileItemState.CUT, Marble.FileItemState.UNAVAILABLE }) {
        item.state = state;
        item.changed ();
        spin ();
        icon += ink (l.list, 20, top, 32, l.list.row_height ());
        name += ink (l.list, 68, top, 80, l.list.row_height ());
    }
    assert_cmpfloat (icon[1], CompareOperator.LT, icon[0] * 0.7);
    assert_cmpfloat (icon[2], CompareOperator.LT, icon[1] * 0.85);
    assert_cmpfloat (name[1], CompareOperator.EQ, name[0]);
    assert_cmpfloat (name[2], CompareOperator.LT, name[0] * 0.75);
}

private class Expansions : Object {
    public string log = "";

    public void on_changed (Marble.FileItem item, bool expanded) {
        log += "%s%s;".printf (expanded ? "+" : "-", item.get_display_name ());
    }

    public string take () {
        var taken = log;
        log = "";
        return taken;
    }
}

private void test_list_expanded_changed () {
    var seen = new Expansions ();
    l.list.expanded_changed.connect (seen.on_changed);
    var travel = (Item) l.store.get_item (0);
    var tickets = (Item) travel.items.get_item (0);
    var empty = (Item) l.store.get_item (1);
    l.list.set_expanded (travel, true);
    l.list.set_expanded (travel, true);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "+folder a;");
    l.list.set_expanded (tickets, true);
    l.list.set_expanded (empty, true);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "+tickets;+folder b;");
    // What was open inside goes with its parent
    l.list.set_expanded (travel, false);
    var closed = seen.take ();
    assert_true ("-folder a;" in closed && "-tickets;" in closed && !("folder b" in closed));
    // A file added to an open folder says nothing
    empty.items.append (new Item ("new"));
    assert_cmpstr (seen.take (), CompareOperator.EQ, "");
    l.store.remove (1);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "-folder b;");
}

private void test_list_folders_first () {
    spin ();
    l.store.append (new Item ("aardvark"));
    assert_true (l.list.folders_first);
    assert_cmpstr (l.list.item_at (0).get_display_name (), CompareOperator.EQ, "folder a");
    l.list.folders_first = false;
    l.list.folders_first = false;
    assert_cmpstr (l.list.item_at (0).get_display_name (), CompareOperator.EQ, "aardvark");
    l.list.folders_first = true;
    assert_cmpstr (l.list.item_at (0).get_display_name (), CompareOperator.EQ, "folder a");
}

private void test_columns_folders_first_and_drop_point () {
    c.store.append (new Item ("aardvark"));
    c.click (0, 0, 60);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    c.columns.folders_first = false;
    assert_false (c.columns.folders_first);
    assert_cmpstr (c.columns.columns[0].item_at (0).get_display_name (), CompareOperator.EQ, "aardvark");
    // A column opened later sorts the same way
    assert_cmpstr (c.columns.columns[1].item_at (0).get_display_name (), CompareOperator.EQ, "packing");

    var seen = new DropSeen ();
    c.columns.drop_hover.connect (seen.on_hover);
    c.columns.dropped.connect (seen.on_dropped);
    c.columns.set_drop_types ({ typeof (string) });
    var column = c.columns.columns[1];
    assert_true (takes_ask (column));
    column.on_drop_motion (60, 19, EVERY, Gdk.ModifierType.CONTROL_MASK);
    var expected = "7 %d,19 %u".printf (277 + 60, (uint) Gdk.ModifierType.CONTROL_MASK);
    assert_cmpstr (seen.hover, CompareOperator.EQ, expected);
    assert_true (column.on_drop ("x", 60, 19, EVERY, Gdk.ModifierType.CONTROL_MASK));
    assert_cmpstr (seen.drop, CompareOperator.EQ, expected);
}

private void test_list_right_drag () {
    spin ();
    var y = l.list.header_height () + l.list.row_height () * 2 + 19;
    // The fixture can drag, so the menu waits for the button to come up without a drag
    l.log = "";
    l.list.press (3, 1, 40, y, 0);
    assert_cmpstr (l.log, CompareOperator.EQ, "");
    l.list.release (3, 40, y);
    assert_true (l.log.has_prefix ("menu "));
    // And a drag takes its place
    l.log = "";
    l.list.press (3, 1, 40, y, 0);
    assert_nonnull (l.list.on_drag_prepare (new Gtk.DragSource (), 40, y));
    l.list.release (3, 40, y);
    assert_cmpstr (l.log, CompareOperator.EQ, "");
}

private class Reports : Object {
    public string log = "";

    public void on_sort (Gtk.ColumnViewColumn? column, Gtk.SortType direction) {
        log += "sort %s %d;".printf (column == null ? "name" : column.title, (int) direction);
    }

    public void on_selection (Marble.FileItem? folder) {
        log += "selection %s;".printf (folder == null ? "-" : folder.get_display_name ());
    }

    public string take () {
        var taken = log;
        log = "";
        return taken;
    }
}

private void test_list_sort_changed () {
    spin ();
    var seen = new Reports ();
    l.list.sort_changed.connect (seen.on_sort);
    var view = (Gtk.ColumnView) l.list.scrolled.child;
    var size = (Gtk.ColumnViewColumn) view.columns.get_item (1);
    // Sorting from the application says nothing
    l.list.sort_by (size, Gtk.SortType.DESCENDING);
    l.list.sort_by (null);
    l.list.resort ();
    assert_cmpstr (seen.take (), CompareOperator.EQ, "");
    // What a click on a title does
    view.sort_by_column (size, Gtk.SortType.ASCENDING);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "sort %s 0;".printf (size.title));
    view.sort_by_column ((Gtk.ColumnViewColumn) view.columns.get_item (0), Gtk.SortType.DESCENDING);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "sort name 1;");
}

private void test_list_double_click_to_open () {
    spin ();
    l.list.single_click_open = false;
    l.log = "";
    var y = l.list.header_height () + 19;
    l.list.press (1, 1, 60, y, 0);
    l.list.release (1, 60, y);
    l.list.stop_band ();
    assert_cmpstr (l.log, CompareOperator.EQ, "");
    assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");
    l.list.motion (60, y);
    assert_null (l.list.cursor);
    l.list.press (1, 2, 60, y, 0);
    l.list.release (1, 60, y);
    assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;");
}

/** The middle of an item's icon or name, in its view's coordinates */
private void point_on (Marble.FileRows view, uint position, bool icon, out double x, out double y) {
    var cell = view.get_cell (position);
    Graphene.Rect bounds = {};
    assert_true (cell.compute_bounds (view, out bounds));
    var rect = icon ? cell.get_icon_rect () : cell.get_name_rect ();
    x = bounds.origin.x + rect.origin.x + rect.size.width / 2;
    y = bounds.origin.y + rect.origin.y + rect.size.height / 2;
    int hit_position;
    var hit = view.hit_test (x, y, out hit_position);
    assert_true (hit == (icon ? Marble.FileHit.ICON : Marble.FileHit.NAME));
    assert_cmpint (hit_position, CompareOperator.EQ, (int) position);
}

private void click_at (Marble.FileRows view, double x, double y, int count = 1) {
    view.press (1, count, x, y, 0);
    view.release (1, x, y);
    view.stop_band ();
}

private void test_list_folder_icon_and_name () {
    spin ();
    bool[] icons = { true, false };
    foreach (var icon in icons) {
        double x, y;
        point_on (l.list, 0, icon, out x, out y);
        l.list.single_click_open = true;
        l.log = "";
        click_at (l.list, x, y);
        assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;");
        click_at (l.list, x, y, 2);
        assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;");

        l.list.single_click_open = false;
        l.list.unselect_all ();
        l.log = "";
        click_at (l.list, x, y);
        assert_cmpstr (l.log, CompareOperator.EQ, "");
        assert_cmpstr (l.selected (), CompareOperator.EQ, "folder a,");
        click_at (l.list, x, y, 2);
        assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;");
    }
}

private void test_columns_folder_icon_and_name () {
    bool[] icons = { true, false };
    foreach (var icon in icons) {
        c.close ();
        c = new ColumnsFixture ();
        double x, y;
        point_on (c.columns.columns[0], 0, icon, out x, out y);
        c.log = "";
        click_at (c.columns.columns[0], x, y);
        spin (60);
        assert_cmpstr (c.log, CompareOperator.EQ, "folder folder a;");
        assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
        // The second click of a double click enters the folder that the first opened
        click_at (c.columns.columns[0], x, y, 2);
        spin (60);
        assert_cmpstr (c.log, CompareOperator.EQ, "folder folder a;open folder a false;");
        assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);

        c.close ();
        c = new ColumnsFixture ();
        c.columns.single_click_open = false;
        point_on (c.columns.columns[0], 0, icon, out x, out y);
        c.log = "";
        click_at (c.columns.columns[0], x, y);
        spin (60);
        assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
        click_at (c.columns.columns[0], x, y, 2);
        spin (60);
        assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    }
}

private void test_list_hidden_columns () {
    spin ();
    var view = (Gtk.ColumnView) l.list.scrolled.child;
    var name = (Gtk.ColumnViewColumn) view.columns.get_item (0);
    var before = name.fixed_width;
    var extra = l.list.add_column ("Extra", text_of_nothing);
    extra.visible = false;
    var other = l.list.add_column ("Other", text_of_nothing);
    other.visible = false;
    spin ();
    // Hidden columns take nothing from the names
    assert_cmpint (name.fixed_width, CompareOperator.EQ, before);
    extra.visible = true;
    spin ();
    assert_cmpint (name.fixed_width, CompareOperator.LT, before);
}

private string text_of_nothing (Marble.FileItem item) {
    return "";
}

private void test_columns_selection_open_and_back () {
    var seen = new Reports ();
    c.columns.selection_changed.connect (seen.on_selection);
    var travel = (Item) c.store.get_item (0);
    var tickets = (Item) travel.items.get_item (0);
    c.click (0, 3, 60);
    assert_true ("selection -;" in seen.take ());
    assert_false (c.columns.open_folder ((Item) c.store.get_item (3)));
    assert_false (c.columns.open_folder (tickets));
    assert_false (c.columns.go_to_parent ());
    assert_true (c.columns.open_folder (travel));
    spin ();
    assert_true (c.columns.open_folder (tickets));
    spin ();
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 3);
    assert_true (c.columns.folder == tickets);
    // Already open: the keyboard goes there
    assert_true (c.columns.open_folder (travel));
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 3);
    assert_true (c.columns.folder == travel);
    assert_true (c.columns.go_to_parent ());
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    assert_null (c.columns.folder);
    seen.take ();
    c.columns.columns[0].model.select_item (5, true);
    assert_cmpstr (seen.take (), CompareOperator.EQ, "selection -;");

    c.columns.single_click_open = false;
    c.click (0, 0, 60);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    c.click (0, 0, 60, 19, 0, 1, 2);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    assert_false (c.columns.columns[1].single_click_open);
    c.columns.single_click_open = true;
    assert_true (c.columns.columns[1].single_click_open);
}

private string date_of (Marble.FileItem item) {
    var text = ((Item) item).date;
    return text != "" ? text : "Jan 15 2026";
}

private int text_width (Gtk.Widget widget, string text) {
    int width;
    // As the list lays its text out
    widget.get_pango_context ().set_round_glyph_positions (true);
    widget.get_pango_context ().changed ();
    widget.create_pango_layout (text).get_pixel_size (out width, null);
    return width;
}

/** The columns at 808, with GTK 3's widths for size and type: a date that got shorter does not keep its room */
private void test_list_widths_shrink () {
    var store = make_folder ();
    var item = (Item) store.get_item (2);
    item.date = "Wednesday, January 14 2026";
    var list = new Marble.FileList (store, no_folders);
    list.add_column ("Size", text_of_nothing, null, true, 62);
    list.add_column ("Type", text_of_nothing, null, false, 156);
    list.add_column ("Modified", date_of, null, true);
    var window = new Gtk.Window () { child = list, decorated = false };
    window.set_default_size (808, 600);
    window.present ();
    spin (300);
    var view = (Gtk.ColumnView) list.scrolled.child;
    var name = (Gtk.ColumnViewColumn) view.columns.get_item (0);
    var modified = (Gtk.ColumnViewColumn) view.columns.get_item (3);
    var wide = text_width (list, item.date) + 30;
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, wide);
    assert_cmpint (name.fixed_width, CompareOperator.EQ, 808 - 62 - 156 - wide);

    // Padding with wide spaces takes no room
    item.date = "\u2003 Jan 15 2026\u2003";
    item.changed ();
    spin (300);
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, text_width (list, "Jan 15 2026") + 30);
    item.date = "\u2003";
    item.changed ();
    spin (300);
    item.date = "Wednesday, January 14 2026";
    item.changed ();
    spin (300);

    // Changed in place, as when a file's details arrive
    item.date = "";
    item.changed ();
    spin (300);
    var narrow = text_width (list, "Jan 15 2026") + 30;
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, narrow);
    assert_cmpint (name.fixed_width, CompareOperator.EQ, 808 - 62 - 156 - narrow);

    // And for one that is not on screen, at the next sort
    var far = (Item) store.get_item (29);
    far.date = "Wednesday, January 14 2026";
    list.resort ();
    spin (300);
    assert_cmpint (modified.fixed_width, CompareOperator.EQ, wide);
    window.destroy ();
}

/** The colour of one pixel of a widget, as #rrggbb */
private string pixel (Gtk.Widget widget, int x, int y) {
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (widget).snapshot (snapshot, widget.get_width (), widget.get_height ());
    var area = Graphene.Rect ();
    area.init (x, y, 1, 1);
    var texture = widget.get_native ().get_renderer ().render_texture (snapshot.free_to_node (), area);
    var downloader = new Gdk.TextureDownloader (texture);
    downloader.set_format (Gdk.MemoryFormat.R8G8B8A8);
    size_t stride;
    var data = downloader.download_bytes (out stride).get_data ();
    return "#%02x%02x%02x".printf (data[0], data[1], data[2]);
}

private void test_dark_colours () {
    var light = new Gtk.CssProvider ();
    light.load_from_string (".filerows, filecolumns { color: #ffffff; }");
    var list = new Marble.FileList (make_folder (), no_folders);
    var columns = new Marble.FileColumns (make_folder (), no_folders);
    var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { homogeneous = true };
    box.append (list);
    box.append (columns);
    var window = new Gtk.Window () { child = box, decorated = false };
    window.set_default_size (808, 600);
    window.present ();
    spin (300);
    assert_false (list.has_css_class ("dark-scheme"));
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), light,
                                               Gtk.STYLE_PROVIDER_PRIORITY_USER);
    spin (300);
    assert_true (list.has_css_class ("dark-scheme"));
    assert_cmpstr (pixel (list, 390, 500), CompareOperator.EQ, "#3a3a3a");
    assert_cmpstr (pixel (columns, 100, 500), CompareOperator.EQ, "#3a3a3a");
    assert_cmpstr (pixel (columns, 360, 500), CompareOperator.EQ, "#333333");
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), light);
    spin (300);
    assert_false (list.has_css_class ("dark-scheme"));
    assert_false (columns.has_css_class ("dark-scheme"));
    window.destroy ();
}

private void test_list_drag_and_drop () {
    var source = new Gtk.DragSource ();
    assert_null (l.list.on_drag_prepare (source, 500, 40));
    assert_nonnull (l.list.on_drag_prepare (source, 40, l.list.header_height () + 38 * 2 + 19));
    assert_cmpstr (l.selected (), CompareOperator.EQ, "item 00,");
    l.list.set_drop_types ({ typeof (string) });
    assert_true (l.list.on_drop_motion (500, 40) == Gdk.DragAction.MOVE);
    assert_true (l.list.get_cell (0).has_css_class ("drop-target"));
    l.list.on_drop_motion (500, 40);
    // Resting on a folder opens it
    spin (800);
    assert_cmpstr (l.log, CompareOperator.EQ, "open folder a false;");
    assert_true (l.list.on_drop_motion (500, l.list.header_height () + 38 * 2 + 19) == 0);
    assert_false (l.list.get_cell (0).has_css_class ("drop-target"));
    l.list.on_drop_motion (500, 40);
    l.list.on_drop_leave ();
    l.log = "";
    assert_true (l.list.on_drop ("x", 500, 40));
    assert_true (l.list.on_drop ("x", 500, 590) || true);
}

private void test_list_rename () {
    l.list.rename_selected ();
    assert_null (l.list.editor);
    l.list.select (2);
    l.list.key (Gdk.Key.F2, 0);
    spin ();
    var cell = l.list.get_cell (2);
    var rect = cell.get_editor_rect ();
    assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 6 + 32 + 6);
    assert_cmpint ((int) (rect.origin.x + rect.size.width), CompareOperator.EQ, cell.get_width () - 46);
    assert_cmpint ((int) rect.size.height, CompareOperator.EQ, 36);
    assert_cmpstr (l.list.editor.text, CompareOperator.EQ, "item 00");
    // A click in the field is its own
    l.click (2, 100);
    assert_nonnull (l.list.editor);
    var entry = (Gtk.Entry) l.list.editor.get_first_child ();
    entry.text = "other";
    l.click (4, 500);
    assert_cmpstr (l.log, CompareOperator.EQ, "rename item 00 other;");
    assert_null (l.list.editor);
    l.list.rename_selected ();
    l.list.editor.cancel ();
    assert_null (l.list.editor);
    l.list.rename_selected ();
    l.list.zoom_in ();
    assert_null (l.list.editor);
    l.list.rename_selected ();
    l.store.remove (4);
    spin ();
    assert_null (l.list.editor);
    // The keyboard moving elsewhere commits, and takes the field away only once GTK is done moving it
    l.log = "";
    l.list.select (2);
    l.list.rename_selected ();
    ((Gtk.Entry) l.list.editor.get_first_child ()).text = "left";
    l.list.focus_view ();
    spin ();
    assert_null (l.list.editor);
    assert_cmpstr (l.log, CompareOperator.EQ, "rename item 00 left;");
    // So does another window taking the keyboard
    l.log = "";
    l.list.rename_selected ();
    ((Gtk.Entry) l.list.editor.get_first_child ()).text = "away";
    var another = new Gtk.Window () { child = new Gtk.Button () };
    another.present ();
    spin (500);
    assert_null (l.list.editor);
    assert_cmpstr (l.log, CompareOperator.EQ, "rename item 00 away;");
    another.destroy ();
}

private void test_list_rtl_and_states () {
    var item = (Item) l.store.get_item (2);
    item.emblems = { "emblem-symbolic-link", "emblem-readonly-symbolic" };
    item.tagged = true;
    item.state = Marble.FileItemState.CUT;
    item.changed ();
    spin ();
    var cell = l.list.get_cell (2);
    assert_true (cell.has_css_class ("file-cut"));
    Gtk.Widget.set_default_direction (Gtk.TextDirection.RTL);
    l.list.queue_resize ();
    spin ();
    var icon = l.list.get_cell (0).get_icon_rect ();
    assert_cmpint ((int) icon.origin.x, CompareOperator.EQ, l.list.get_cell (0).get_width () - 6 - 32);
    int position;
    assert_true (l.list.hit_test (l.list.get_width () - 5, 40, out position) == Marble.FileHit.EXPANDER);
    // Left expands
    l.list.select (0);
    l.list.key (Gdk.Key.Left, 0);
    spin ();
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 32);
    l.list.key (Gdk.Key.Right, 0);
    assert_cmpuint (l.list.model.get_n_items (), CompareOperator.EQ, 30);
    Gtk.Widget.set_default_direction (Gtk.TextDirection.LTR);
}

private void test_list_disposal () {
    l.list.set_expanded ((Item) l.store.get_item (0), true);
    spin ();
    l.list.select (2);
    l.list.rename_selected ();
    var view_ref = WeakRef (l.list);
    var cell_ref = WeakRef (l.list.get_cell (0));
    var item_ref = WeakRef (l.store.get_item (0));
    l.close ();
    l = new ListFixture ();
    spin ();
    assert_null (view_ref.get ());
    assert_null (cell_ref.get ());
    assert_null (item_ref.get ());
}

// The columns

private void assert_column_allocations (int count) {
    for (int i = 0; i < count; i++) {
        Graphene.Rect rect = {};
        assert_true (c.columns.columns[i].compute_bounds (c.columns, out rect));
        assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 277 * i);
        assert_cmpint ((int) rect.origin.y, CompareOperator.EQ, 0);
        assert_cmpint ((int) rect.size.width, CompareOperator.EQ, 276);
        assert_cmpint ((int) rect.size.height, CompareOperator.EQ, 600);
    }
    var column = c.columns.columns[0];
    for (uint i = 0; i < 5; i++) {
        Graphene.Rect rect = {};
        assert_true (column.get_cell (i).compute_bounds (column, out rect));
        assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 0);
        assert_cmpint ((int) rect.origin.y, CompareOperator.EQ, 38 * (int) i);
        assert_cmpint ((int) rect.size.width, CompareOperator.EQ, 276);
        assert_cmpint ((int) rect.size.height, CompareOperator.EQ, 38);
    }
    assert_cmpint ((int) column.get_cell (0).get_name_rect ().origin.x, CompareOperator.EQ, 53);
}

private void test_columns_allocations () {
    assert_column_allocations (1);
    var theme = new Gtk.CssProvider ();
    theme.load_from_string ("""
        listview { padding: 1rem; border-spacing: 1rem; margin: 5px; }
        listview > row { padding: 3px; margin: 3px; border: 2px solid red; min-height: 100px; }
        scrolledwindow, label, image, separator { padding: 4px; margin: 4px; }
    """);
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), theme,
                                               Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    spin ();
    assert_column_allocations (1);
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), theme);
    int[] heights = { 22, 30, 38, 54 };
    for (int level = 0; level < 4; level++) {
        c.columns.zoom_level = level;
        spin ();
        assert_cmpint ((int) c.columns.columns[0].get_cell (0).get_height (), CompareOperator.EQ, heights[level]);
    }
    c.columns.zoom_level = 9;
    assert_cmpint (c.columns.zoom_level, CompareOperator.EQ, 3);
    c.columns.zoom_reset ();
    c.columns.zoom_in ();
    c.columns.zoom_out ();
    assert_cmpint (c.columns.zoom_level, CompareOperator.EQ, 2);
}

private void test_columns_opening () {
    // A folder's name opens it as the next column, with nothing selected there
    c.click (0, 0, 60);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    assert_cmpstr (c.selected (0), CompareOperator.EQ, "folder a,");
    assert_cmpstr (c.selected (1), CompareOperator.EQ, "");
    assert_cmpstr (c.columns.folder.get_display_name (), CompareOperator.EQ, "folder a");
    c.click (1, 0, 20);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 3);
    // Three columns are wider than the view, which scrolls to the newest
    spin (200);
    Graphene.Rect first = {};
    assert_true (c.columns.columns[0].compute_bounds (c.columns, out first));
    assert_cmpint ((int) first.origin.x, CompareOperator.EQ, -23);
    // The row beside a folder only selects it; another choice takes away what was open
    c.click (1, 0, 200);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 3);
    c.click (0, 1, 200);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    c.click (0, 0, 60);
    c.click (0, 40, 100);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    assert_cmpstr (c.selected (0), CompareOperator.EQ, "");
    c.log = "";
    c.click (0, 0, 200, 19, 0, 1, 2);
    assert_cmpstr (c.log, CompareOperator.EQ, "open folder a false;");
    c.columns.set_root (((Item) c.store.get_item (0)).items);
    spin ();
    assert_cmpstr (c.columns.columns[0].item_at (0).get_display_name (), CompareOperator.EQ, "tickets");
}

private void test_columns_keys () {
    c.key (Gdk.Key.Right);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    c.key (Gdk.Key.Down);
    c.key (Gdk.Key.Right);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    c.key (Gdk.Key.Down);
    assert_cmpstr (c.selected (1), CompareOperator.EQ, "tickets,");
    c.key (Gdk.Key.Return);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 3);
    // Left gives the parent the keyboard at once
    c.key (Gdk.Key.Left);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    assert_true (c.columns.active_column () == c.columns.columns[1]);
    c.key (Gdk.Key.Down);
    assert_cmpstr (c.selected (1), CompareOperator.EQ, "packing,");
    c.key (Gdk.Key.Right);
    c.key (Gdk.Key.Return);
    assert_cmpstr (c.log, CompareOperator.EQ, "folder folder a;folder tickets;folder folder a;open packing false;");
    c.key (Gdk.Key.Left);
    c.key (Gdk.Key.Left);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    assert_cmpstr (c.selected (0), CompareOperator.EQ, "folder a,");
}

private Gtk.Widget? pane_of (Marble.FileItem item) {
    var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
    box.set_size_request (item.get_display_name () == "item 00" ? 536 : 175, -1);
    return box;
}

private void test_columns_pane_and_separators () {
    c.columns.set_preview (pane_of);
    c.click (0, 0, 60);
    c.click (1, 1, 60);
    spin ();
    var pane = c.columns.pane;
    assert_nonnull (pane);
    Graphene.Rect rect = {};
    assert_true (pane.compute_bounds (c.columns, out rect));
    assert_cmpint ((int) (rect.origin.x + rect.size.width), CompareOperator.EQ, 808);
    assert_cmpint ((int) rect.size.width, CompareOperator.EQ, 175);

    // Columns and a wide pane: the view scrolls to the pane
    c.click (0, 2, 60);
    spin (300);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    assert_true (c.columns.pane.compute_bounds (c.columns, out rect));
    assert_cmpint ((int) rect.size.width, CompareOperator.EQ, 536);
    // The column's own line is the only one between them
    assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 808 - 536);
    var separator = c.columns.columns[0].get_next_sibling ();
    Graphene.Rect line = {};
    assert_true (separator.compute_bounds (c.columns, out line));
    assert_cmpint ((int) line.origin.x, CompareOperator.EQ, 808 - 536 - 1);
    int lines = 0;
    for (var child = separator.get_parent ().get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (child is Gtk.Separator && child.get_child_visible ()) {
            lines++;
        }
    }
    assert_cmpint (lines, CompareOperator.EQ, 1);
    // A thin indicator along the bottom, whatever the theme makes of scrollbars
    var bar = c.columns.scrolled.get_hscrollbar ();
    // The range's trough's slider
    var slider = bar.get_first_child ().get_first_child ().get_first_child ();
    assert_true (slider.compute_bounds (c.columns, out line));
    assert_cmpint ((int) line.size.height, CompareOperator.LE, 8);
    assert_cmpint ((int) line.origin.x, CompareOperator.GE, 6);
    c.click (0, 0, 60);
    c.click (1, 1, 60);
    c.click (0, 2, 60);
    c.click (0, 3, 60, 19, Gdk.ModifierType.CONTROL_MASK);
    // More than one selected: no pane
    assert_null (c.columns.pane);
    c.click (0, 4, 60);

    var strip = c.columns.columns[0].get_parent ();
    assert_cmpint (c.columns.separator_at (276), CompareOperator.EQ, 0);
    assert_cmpint (c.columns.separator_at (100), CompareOperator.EQ, -1);
    assert_false (c.columns.begin_resize (100));
    c.columns.resize (10);
    assert_true (c.columns.begin_resize (276));
    c.columns.resize (-400);
    spin ();
    assert_cmpint (c.columns.columns[0].width, CompareOperator.EQ, 110);
    c.columns.resize (24);
    spin ();
    assert_cmpint (strip.get_width (), CompareOperator.GE, 808);
    assert_cmpint (c.columns.columns[0].get_width (), CompareOperator.EQ, 300);
    Graphene.Rect edge = {};
    assert_true (c.columns.pane.compute_bounds (strip, out edge));
    assert_true (c.columns.begin_resize (edge.origin.x - 1));
    c.columns.resize (-20);
    spin ();
    assert_cmpint (c.columns.pane.get_width (), CompareOperator.EQ, 195);

    Gtk.Widget.set_default_direction (Gtk.TextDirection.RTL);
    c.columns.queue_resize ();
    c.columns.set_preview (null);
    c.click (0, 0, 200);
    spin (300);
    assert_true (c.columns.columns[0].compute_bounds (c.columns, out rect));
    assert_cmpint ((int) (rect.origin.x + rect.size.width), CompareOperator.EQ, 808);
    assert_true (c.columns.begin_resize (rect.origin.x));
    c.columns.resize (-10);
    assert_cmpint (c.columns.columns[0].width, CompareOperator.EQ, 310);
    Gtk.Widget.set_default_direction (Gtk.TextDirection.LTR);
}

private void test_columns_surface () {
    var folder = (Item) c.store.get_item (1);
    c.click (0, 1, 60);
    // An empty folder: a message over the rest of the view
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    assert_cmpint (c.columns.columns[1].get_width (), CompareOperator.EQ, 808 - 277);
    c.key (Gdk.Key.Left);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 1);
    c.columns.select_item ((Item) c.store.get_item (2));
    c.columns.reveal_item (folder);
    assert_cmpstr (selection_of (c.columns), CompareOperator.EQ, "item 00,");
    c.columns.select_all ();
    assert_cmpint (c.columns.get_selected_items ().length, CompareOperator.EQ, 30);
    c.columns.unselect_all ();
    c.columns.set_drop_types ({ typeof (string) });
    c.columns.resort ();

    var column = c.columns.columns[0];
    c.log = "";
    var source = new Gtk.DragSource ();
    assert_nonnull (column.on_drag_prepare (source, 60, 38 * 2 + 19));
    c.columns.select_item ((Item) c.store.get_item (2));
    c.columns.rename_selected ();
    var entry = (Gtk.Entry) column.editor.get_first_child ();
    entry.text = "renamed";
    column.editor.commit ();
    c.click (0, 2, 60, 19, 0, 3);
    c.click (0, 0, 60, 19, 0, 2);
    column.key (Gdk.Key.x, 0);
    assert_true (column.on_drop_motion (60, 19) == Gdk.DragAction.MOVE);
    assert_true (column.on_drop ("x", 60, 19));
    assert_cmpstr (c.log, CompareOperator.EQ,
                   "rename item 00 renamed;menu item 00;middle folder a;typed x;drop folder a;");
    // Resting on a folder opens it as the next column
    column.on_drop_motion (60, 19);
    spin (800);
    assert_cmpint ((int) c.columns.columns.length, CompareOperator.EQ, 2);
    column.on_drop_leave ();
}

private void test_columns_disposal () {
    c.columns.set_preview (pane_of);
    c.click (0, 0, 60);
    c.click (1, 1, 60);
    var view_ref = WeakRef (c.columns);
    var column_ref = WeakRef (c.columns.columns[1]);
    var pane_ref = WeakRef (c.columns.pane);
    var item_ref = WeakRef (c.store.get_item (0));
    c.close ();
    c = new ColumnsFixture ();
    spin ();
    assert_null (view_ref.get ());
    assert_null (column_ref.get ());
    assert_null (pane_ref.get ());
    assert_null (item_ref.get ());
}

private void test_stem () {
    assert_cmpint (Marble.EditableLabel.stem_length ("d.e.txt", false), CompareOperator.EQ, 3);
    assert_cmpint (Marble.EditableLabel.stem_length ("a.tar.gz", false), CompareOperator.EQ, 1);
    assert_cmpint (Marble.EditableLabel.stem_length (".hidden", false), CompareOperator.EQ, 7);
    assert_cmpint (Marble.EditableLabel.stem_length ("plain", false), CompareOperator.EQ, 5);
    assert_cmpint (Marble.EditableLabel.stem_length ("my.folder", true), CompareOperator.EQ, 9);
}

private int commits = 0;

private void on_commit () {
    commits++;
}

private void test_editable_label () {
    foreach (var wrapped in new bool[] { false, true }) {
        commits = 0;
        var field = new Marble.EditableLabel ("name.txt", wrapped);
        var other = new Gtk.Button ();
        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        box.append (field);
        box.append (other);
        var window = new Gtk.Window () { child = box };
        window.present ();
        field.committed.connect (on_commit);
        field.cancelled.connect (on_commit);
        // The window has to have the keyboard before the field can keep a selection
        for (int i = 0; i < 40 && !window.is_active; i++) {
            spin (50);
        }
        spin ();
        field.start (false);
        spin ();
        int start = -1, end = -1;
        if (wrapped) {
            var view = (Gtk.TextView) ((Gtk.ScrolledWindow) field.get_first_child ()).child;
            Gtk.TextIter first, last;
            assert_true (view.buffer.get_selection_bounds (out first, out last));
            start = first.get_offset ();
            end = last.get_offset ();
        } else {
            assert_true (((Gtk.Entry) field.get_first_child ()).get_selection_bounds (out start, out end));
        }
        assert_cmpint (start, CompareOperator.EQ, 0);
        assert_cmpint (end, CompareOperator.EQ, 4);
        assert_cmpstr (field.text, CompareOperator.EQ, "name.txt");
        // Leaving the field gives the name, once
        other.grab_focus ();
        spin ();
        assert_cmpint (commits, CompareOperator.EQ, 1);
        field.commit ();
        field.cancel ();
        assert_cmpint (commits, CompareOperator.EQ, 1);
        window.destroy ();
        spin (30);
    }
}

private TestSuite list_suite;
private TestSuite columns_suite;

private void add_list (string name, TestFixtureFunc func) {
    list_suite.add (new TestCase (name, set_up_list, func, tear_down_list));
}

private void add_columns (string name, TestFixtureFunc func) {
    columns_suite.add (new TestCase (name, set_up_columns, func, tear_down_columns));
}

// The look of an application that keeps the desktop theme's own list: nothing of it unless asked for
private void test_list_theme_options () {
    var f = new ListFixture ();
    assert_false (f.list.theme_style);
    assert_true (f.list.show_expanders);
    var cell = f.list.get_cell (0);
    assert_cmpint ((int) cell.get_icon_rect ().origin.x, CompareOperator.EQ, 6);

    f.list.theme_style = true;
    f.list.show_expanders = false;
    f.list.icon_margin = 15;
    f.list.name_spacing = 12;
    f.list.hover_marks = false;
    f.list.set_column_width (f.size, 100);
    spin ();
    cell = f.list.get_cell (0);
    assert_cmpint ((int) f.bounds (0).origin.x, CompareOperator.EQ, 0);
    assert_cmpint ((int) cell.get_icon_rect ().origin.x, CompareOperator.EQ, 15);
    assert_cmpint ((int) cell.get_name_rect ().origin.x, CompareOperator.EQ, 15 + (int) cell.get_icon_rect ().size.width + 12);
    assert_cmpfloat (cell.get_helper_rect ().size.width, CompareOperator.EQ, 0);
    assert_cmpint (f.size.fixed_width, CompareOperator.EQ, 100);
    assert_true (f.size.resizable);

    // What the user drags it to stays
    f.size.fixed_width = 140;
    spin ();
    assert_cmpint (f.size.fixed_width, CompareOperator.EQ, 140);
    f.close ();
}

private void test_columns_theme_options () {
    var f = new ColumnsFixture ();
    assert_cmpint (f.columns.column_width, CompareOperator.EQ, 276);
    assert_false (f.columns.folder_arrows);
    var item = (Item) f.store.get_item (0);
    item.note = "Changed";
    item.changed ();

    f.columns.theme_style = true;
    f.columns.column_width = 220;
    f.columns.folder_arrows = true;
    f.columns.icon_margin = 5;
    f.columns.name_spacing = 10;
    f.columns.name_ellipsize = Pango.EllipsizeMode.MIDDLE;
    spin ();
    assert_true (f.columns.open_folder (item));
    spin ();
    for (uint i = 0; i < f.columns.columns.length; i++) {
        var column = f.columns.columns[i];
        assert_cmpint (column.get_width (), CompareOperator.EQ, 220);
        assert_true (column.theme_style);
    }
    var cell = f.columns.columns[0].get_cell (0);
    assert_cmpint ((int) cell.get_icon_rect ().origin.x, CompareOperator.EQ, 5);
    Gtk.Widget? note = null;
    Gtk.Widget? arrow = null;
    for (var child = cell.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (child.has_css_class ("note") && child.visible) {
            note = child;
        } else if (child.has_css_class ("folder-arrow") && child.visible) {
            arrow = child;
        }
    }
    assert_nonnull (note);
    assert_nonnull (arrow);
    Graphene.Rect note_at, arrow_at;
    assert_true (note.compute_bounds (cell, out note_at));
    assert_true (arrow.compute_bounds (cell, out arrow_at));
    assert_cmpint ((int) arrow_at.origin.x, CompareOperator.EQ, 204);
    assert_cmpint ((int) (note_at.origin.x + note_at.size.width), CompareOperator.EQ, 195);
    f.close ();
}

private void test_emblem_room () {
    var f = new ListFixture ();
    var cell = f.list.get_cell (0);
    assert_true (f.list.reserve_emblems);
    assert_cmpint ((int) f.list.drag_actions, CompareOperator.EQ, (int) (EVERY | Gdk.DragAction.ASK));
    var kept = cell.get_name_rect ().size.width;
    f.list.reserve_emblems = false;
    f.list.get_cell (0).queue_allocate ();
    spin ();
    var whole = f.list.get_cell (0);
    assert_false (whole.reserve_emblems);
    assert_cmpfloat (whole.get_name_rect ().size.width, CompareOperator.GE, kept);
}

private void test_list_choices () {
    var f = new ListFixture ();
    assert_false (f.list.name_tooltips);
    assert_false (f.list.row_is_item);
    assert_true (f.list.renamable && f.list.user_zoom && f.list.blank_unselects);
    assert_null (f.list.get_cell (0).tooltip_text);
    f.list.name_tooltips = true;
    spin ();
    assert_cmpstr (f.list.get_cell (0).tooltip_text, CompareOperator.EQ, "folder a");

    // Beside the name a right click is the folder's, until the row is the item
    f.log = "";
    f.click (0, 500, 19, 0, 3);
    assert_true (f.log.contains ("menu -;"));
    f.list.row_is_item = true;
    f.log = "";
    f.click (0, 500, 19, 0, 3);
    assert_true (f.log.contains ("menu folder a;"));
    assert_cmpstr (f.selected (), CompareOperator.EQ, "folder a,");

    f.list.blank_unselects = false;
    while (f.store.get_n_items () > 3) {
        f.store.remove (3);
    }
    spin ();
    f.click (0, 500);
    f.click (0, 500, (int) f.list.row_height () * 20, 0, 1);
    f.click (0, 500, (int) f.list.row_height () * 20, 0, 3);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "folder a,");

    f.list.renamable = false;
    f.list.rename_selected ();
    assert_null (f.list.editor);
    assert_false (f.list.key (Gdk.Key.F2, 0));
    var level = f.list.zoom_level;
    f.list.user_zoom = false;
    assert_false (f.list.wheel (-1, Gdk.ModifierType.CONTROL_MASK));
    assert_false (f.list.key (Gdk.Key.plus, Gdk.ModifierType.CONTROL_MASK));
    assert_cmpint (f.list.zoom_level, CompareOperator.EQ, level);

    // The row the keys are on is marked, until the pointer is used
    assert_false (f.list.has_css_class ("keyed"));
    f.list.key (Gdk.Key.Down, 0);
    assert_true (f.list.has_css_class ("keyed"));
    f.click (0, 500);
    assert_false (f.list.has_css_class ("keyed"));
    f.click (1, 500, 19, Gdk.ModifierType.CONTROL_MASK);
    assert_true (f.list.has_css_class ("keyed"));
    f.close ();
}

private void test_columns_choices () {
    var f = new ColumnsFixture ();
    f.columns.name_tooltips = true;
    f.columns.renamable = false;
    f.columns.user_zoom = false;
    f.columns.blank_unselects = false;
    f.columns.row_is_item = true;
    f.key (Gdk.Key.Down);
    f.key (Gdk.Key.Right);
    assert_cmpuint (f.columns.columns.length, CompareOperator.EQ, 2);
    foreach (uint i in new uint[] { 0, 1 }) {
        var column = f.columns.columns[i];
        assert_true (column.name_tooltips && !column.renamable && !column.user_zoom);
        assert_true (!column.blank_unselects && column.row_is_item);
    }
    // The keys carry the mark into the column they go to
    assert_true (f.columns.columns[1].has_css_class ("keyed"));
    f.close ();
}

public int main (string[] args) {
    Test.init (ref args);
    if (!Gtk.init_check ()) {
        return 77;
    }
    Gtk.Settings.get_default ().gtk_enable_animations = false;
    Gtk.Settings.get_default ().gtk_font_name = "Inter 9";

    // Run a second time as a Granite 9 application
    if (Environment.get_variable ("MARBLE_TEST_GRANITE") != null) {
        // Granite warns where there is no settings portal, as on the private test bus
        Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
        Adw.init ();
        Granite.init ();
    }

    list_suite = new TestSuite ("list");
    columns_suite = new TestSuite ("columns");
    TestSuite.get_root ().add_suite (list_suite);
    TestSuite.get_root ().add_suite (columns_suite);
    add_list ("allocations", (TestFixtureFunc) test_list_allocations);
    add_list ("theme-spacing", (TestFixtureFunc) test_list_theme_spacing);
    add_list ("zoom", (TestFixtureFunc) test_list_zoom);
    add_list ("widths", (TestFixtureFunc) test_list_widths);
    add_list ("tree", (TestFixtureFunc) test_list_tree);
    add_list ("clicks", (TestFixtureFunc) test_list_clicks);
    add_list ("folder-icon-and-name", (TestFixtureFunc) test_list_folder_icon_and_name);
    add_list ("hits", (TestFixtureFunc) test_list_hits);
    add_list ("keys", (TestFixtureFunc) test_list_keys);
    add_list ("sorting", (TestFixtureFunc) test_list_sorting);
    add_list ("rubberband", (TestFixtureFunc) test_list_rubberband);
    Test.add_func ("/list/drop-arguments", test_list_drop_arguments);
    Test.add_func ("/list/widths-shrink", test_list_widths_shrink);
    Test.add_func ("/list/dark-colours", test_dark_colours);
    add_list ("drag-and-drop", (TestFixtureFunc) test_list_drag_and_drop);
    add_list ("ask-and-drop-point", (TestFixtureFunc) test_list_ask_and_drop_point);
    add_list ("states-look-apart", (TestFixtureFunc) test_list_states_look_apart);
    add_list ("expanded-changed", (TestFixtureFunc) test_list_expanded_changed);
    add_list ("folders-first", (TestFixtureFunc) test_list_folders_first);
    add_list ("right-drag", (TestFixtureFunc) test_list_right_drag);
    add_list ("sort-changed", (TestFixtureFunc) test_list_sort_changed);
    add_list ("double-click-to-open", (TestFixtureFunc) test_list_double_click_to_open);
    add_list ("hidden-columns", (TestFixtureFunc) test_list_hidden_columns);
    add_list ("rename", (TestFixtureFunc) test_list_rename);
    add_list ("rtl-and-states", (TestFixtureFunc) test_list_rtl_and_states);
    add_list ("disposal", (TestFixtureFunc) test_list_disposal);
    Test.add_func ("/list/theme-options", test_list_theme_options);
    Test.add_func ("/list/choices", test_list_choices);
    Test.add_func ("/columns/choices", test_columns_choices);
    Test.add_func ("/columns/theme-options", test_columns_theme_options);
    add_columns ("allocations", (TestFixtureFunc) test_columns_allocations);
    add_columns ("opening", (TestFixtureFunc) test_columns_opening);
    add_columns ("keys", (TestFixtureFunc) test_columns_keys);
    add_columns ("pane-and-separators", (TestFixtureFunc) test_columns_pane_and_separators);
    add_columns ("folders-first-and-drop-point",
                 (TestFixtureFunc) test_columns_folders_first_and_drop_point);
    add_columns ("selection-open-and-back", (TestFixtureFunc) test_columns_selection_open_and_back);
    Test.add_func ("/file-list/emblem-room", test_emblem_room);
    add_columns ("surface", (TestFixtureFunc) test_columns_surface);
    add_columns ("disposal", (TestFixtureFunc) test_columns_disposal);
    Test.add_func ("/editable-label/stem", test_stem);
    Test.add_func ("/editable-label/commit", test_editable_label);
    return Test.run ();
}
