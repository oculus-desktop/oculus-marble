/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

private class Item : GLib.Object, Marble.FileItem {
    public string name;
    public Marble.FileItemState state;
    public string[] emblems = {};
    public Gdk.Paintable? thumbnail;
    public bool tagged;
    public string? note;

    public string? get_note () {
        return note;
    }

    public string? tip;

    public string? get_tooltip () {
        return tip;
    }

    public Item (string name, Marble.FileItemState state = Marble.FileItemState.NONE) {
        this.name = name;
        this.state = state;
    }

    public string get_display_name () {
        return name;
    }

    public GLib.Icon get_icon () {
        return new ThemedIcon ("text-x-generic");
    }

    public Gdk.Paintable? get_thumbnail (int size, int scale) {
        return thumbnail;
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

/** An item that keeps every default */
private class Plain : GLib.Object, Marble.FileItem {
    public string get_display_name () {
        return "plain";
    }

    public GLib.Icon get_icon () {
        return new ThemedIcon ("folder");
    }
}

/** 30 items in an 808×600 view: four folders first, five columns at the default zoom */
private class Fixture {
    public GLib.ListStore store = new GLib.ListStore (typeof (Marble.FileItem));
    public Gtk.MultiSelection model;
    public Marble.FileGrid grid;
    public Gtk.Window window;
    public string log = "";

    public Fixture () {
        for (int i = 0; i < 30; i++) {
            store.append (new Item ("item %02d".printf (i), i < 4 ? Marble.FileItemState.FOLDER : 0));
        }
        model = new Gtk.MultiSelection (store);
        grid = new Marble.FileGrid (model);
        grid.activated.connect (on_activated);
        grid.context_menu_requested.connect (on_menu);
        grid.middle_clicked.connect (on_middle);
        grid.characters_typed.connect (on_typed);
        window = new Gtk.Window () { child = grid, decorated = false };
        window.set_default_size (808, 600);
        window.present ();
        grid.grab_focus ();
        spin ();
    }

    public int position_of (Marble.FileItem? item) {
        uint position = 0;
        return item != null && store.find (item, out position) ? (int) position : -1;
    }

    private void on_activated (Marble.FileItem item, bool new_tab) {
        log += "open %d %s;".printf (position_of (item), new_tab.to_string ());
    }

    private void on_menu (Marble.FileItem? item) {
        log += "menu %d;".printf (position_of (item));
    }

    private void on_middle (Marble.FileItem item) {
        log += "middle %d;".printf (position_of (item));
    }

    private void on_typed (string text) {
        log += "typed %s;".printf (text);
    }

    /** Lets a few frames happen */
    public void spin (int milliseconds = 150) {
        var loop = new MainLoop ();
        Timeout.add (milliseconds, () => {
            loop.quit ();
            return Source.REMOVE;
        });
        loop.run ();
    }

    public Graphene.Rect bounds (uint position) {
        Graphene.Rect rect = {};
        assert_nonnull (grid.get_cell (position));
        assert_true (grid.get_cell (position).compute_bounds (grid, out rect));
        return rect;
    }

    /** A point of a cell, from its top left */
    public void click (uint position, int x, int y, Gdk.ModifierType modifiers = 0, uint button = 1, int count = 1) {
        var r = bounds (position);
        grid.press (button, count, r.origin.x + x, r.origin.y + y, modifiers);
        grid.release (button, r.origin.x + x, r.origin.y + y);
        grid.stop_band ();
    }

    public string selected () {
        var text = "";
        foreach (var position in grid.get_selected ()) {
            text += "%u ".printf (position);
        }
        return text.strip ();
    }

    public void close () {
        window.destroy ();
        spin (30);
    }
}

private Fixture? f = null;

private void set_up (void* data) {
    f = new Fixture ();
}

private void tear_down (void* data) {
    f.close ();
    f = null;
}

/** The height of a line of a name: the sizes below are for 15 */
private int line_height () {
    int height;
    new Gtk.Label (null).create_pango_layout ("item").get_pixel_size (null, out height);
    return height;
}

private void test_geometry () {
    // Cell widths, gaps and one-line heights of the six levels
    int[] widths = { 103, 120, 156, 178, 223, 278 };
    int[] gaps = { 14, 17, 24, 28, 36, 40 };
    int[] heights = { 103, 119, 155, 191, 259, 331 };
    for (int i = 0; i < heights.length; i++) {
        heights[i] += line_height () - 15;
    }
    for (int level = 0; level < 6; level++) {
        f.grid.zoom_level = level;
        f.spin ();
        var first = f.bounds (0);
        var second = f.bounds (1);
        assert_cmpint ((int) first.origin.x, CompareOperator.EQ, 6);
        assert_cmpint ((int) first.origin.y, CompareOperator.EQ, 6);
        assert_cmpint ((int) first.size.width, CompareOperator.EQ, widths[level]);
        assert_cmpint ((int) first.size.height, CompareOperator.EQ, heights[level]);
        assert_cmpint ((int) (second.origin.x - first.origin.x), CompareOperator.EQ, widths[level] + gaps[level]);
        var columns = (808 - 12 + gaps[level]) / (widths[level] + gaps[level]);
        var below = f.bounds (columns);
        assert_cmpint ((int) (below.origin.y - first.origin.y), CompareOperator.EQ, heights[level] + gaps[level]);
        var cell = f.grid.get_cell (0);
        assert_cmpint ((int) cell.get_icon_rect ().origin.y, CompareOperator.EQ, 8);
        assert_cmpint ((int) cell.get_editor_rect ().size.width, CompareOperator.EQ, widths[level] - 12);
        assert_cmpint ((int) cell.get_helper_rect ().size.width, CompareOperator.EQ, level == 0 ? 16 : 24);
    }
}

private void test_metrics () {
    int[] emblem_x = { 63, 80, 114, 141, 193, 248 };
    int[] emblem_y = { 42, 58, 90, 122, 186, 250 };
    int[] helper_x = { 23, 16, 18, 13, 6, 6 };
    for (int level = 0; level < 6; level++) {
        var m = Marble.FileMetrics.for_level (level);
        var emblem = m.emblem_rect (0, false);
        assert_cmpint ((int) emblem.origin.x, CompareOperator.EQ, emblem_x[level]);
        assert_cmpint ((int) emblem.origin.y, CompareOperator.EQ, emblem_y[level]);
        assert_cmpint ((int) m.emblem_rect (1, false).origin.y, CompareOperator.EQ, emblem_y[level] - 16);
        assert_cmpint (m.helper_x (), CompareOperator.EQ, helper_x[level]);
    }
    assert_cmpint ((int) Marble.FileMetrics.for_level (1).emblem_rect (0, true).origin.x, CompareOperator.EQ, 16);
}

private void test_names () {
    var lines = new string[] { "a", "a name that certainly needs to be wrapped",
                               "a very long name that goes on and on and on and on and on and on and on and on and on and" };
    var line = line_height ();
    int[] heights = { 104 + line, 0, 104 + 5 * line };
    for (int i = 0; i < lines.length; i++) {
        var cell = new Marble.FileCell ();
        cell.bind (new Item (lines[i]));
        int minimum, natural;
        cell.measure (Gtk.Orientation.VERTICAL, -1, out minimum, out natural, null, null);
        if (i == 1) {
            assert_cmpint (natural, CompareOperator.GT, 104 + line);
            assert_cmpint (natural, CompareOperator.LE, 104 + 5 * line);
        } else {
            // Fractions of a pixel add up over five lines
            assert_cmpint (natural, CompareOperator.LE, heights[i]);
            assert_cmpint (natural, CompareOperator.GE, heights[i] - 5);
        }
    }
}

private void test_states () {
    var item = (Item) f.store.get_item (5);
    var cell = f.grid.get_cell (5);
    item.state = Marble.FileItemState.HIDDEN | Marble.FileItemState.CUT | Marble.FileItemState.DROP_TARGET
                 | Marble.FileItemState.IMAGE;
    item.emblems = { "emblem-symbolic-link", "emblem-readonly" };
    item.tagged = true;
    item.changed ();
    f.spin ();
    assert_true (cell.has_css_class ("file-hidden"));
    assert_true (cell.has_css_class ("file-cut"));
    assert_true (cell.has_css_class ("drop-target"));

    // A large and a small thumbnail, and the dark card
    var bytes = new Bytes (new uint8[300 * 100 * 4]);
    item.thumbnail = new Gdk.MemoryTexture (300, 100, Gdk.MemoryFormat.R8G8B8A8, bytes, 1200);
    item.changed ();
    f.spin ();
    item.thumbnail = new Gdk.MemoryTexture (20, 20, Gdk.MemoryFormat.R8G8B8A8, bytes, 80);
    var dark = new Gtk.CssProvider ();
    dark.load_from_string ("fileicon { color: white; }");
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), dark, 900);
    item.changed ();
    f.spin ();
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), dark);
    var night = new Gtk.CssProvider ();
    night.load_from_string ("filecell { color: white; }");
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), night, 900);
    f.spin ();
    assert_true (cell.has_css_class ("night"));
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), night);
    f.spin ();
    assert_false (cell.has_css_class ("night"));

    item.state = Marble.FileItemState.UNAVAILABLE;
    item.emblems = {};
    item.thumbnail = null;
    item.changed ();
    f.spin ();
    assert_false (cell.has_css_class ("file-hidden"));
    assert_false (cell.has_css_class ("file-cut"));
    assert_true (cell.has_css_class ("file-unavailable"));

    var plain = new Plain ();
    assert_null (plain.get_thumbnail (64, 1));
    assert_cmpint (plain.get_emblems ().length, CompareOperator.EQ, 0);
    assert_true (plain.get_state () == Marble.FileItemState.NONE);
    Gdk.RGBA color;
    assert_false (plain.get_color_tag (out color));
}

private void test_clicks () {
    // Items 0 to 3 are folders; 60,100 is on the name, 60,40 on the icon, 25,15 on the check mark
    f.click (5, 60, 40);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5");
    f.click (7, 25, 15);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5 7");
    f.click (7, 25, 15);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5");
    f.click (9, 60, 40, Gdk.ModifierType.CONTROL_MASK);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5 9");
    // Still selected, so the selection stays
    f.click (5, 60, 40);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5 9");
    f.click (9, 60, 40, Gdk.ModifierType.CONTROL_MASK);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5");
    f.click (8, 60, 40, Gdk.ModifierType.SHIFT_MASK);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "5 6 7 8");
    f.click (8, 60, 40, 0, 1, 2);
    f.click (1, 60, 90);
    f.click (1, 60, 90, 0, 1, 2);
    f.click (12, 60, 40);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "12");
    assert_cmpstr (f.log, CompareOperator.EQ, "open 8 false;open 1 false;");

    f.log = "";
    f.click (1, 60, 90, 0, 2);
    f.click (6, 60, 40, 0, 2);
    f.click (6, 60, 40, 0, 8);
    f.click (6, 60, 40, 0, 3);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "6");
    f.click (7, 60, 40, Gdk.ModifierType.CONTROL_MASK);
    f.click (7, 60, 40, 0, 3);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "6 7");
    f.grid.press (3, 1, 800, 580, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "");
    assert_cmpstr (f.log, CompareOperator.EQ, "middle 1;menu 6;menu 7;menu -1;");
}

private void test_hits () {
    int position;
    var folder = f.bounds (0);
    float x = folder.origin.x, y = folder.origin.y;
    assert_true (f.grid.hit_test (x + 60, y + 40, out position) == Marble.FileHit.ICON);
    assert_true (f.grid.hit_test (x + 60, y + 90, out position) == Marble.FileHit.NAME);
    assert_true (f.grid.hit_test (x + 20, y + 15, out position) == Marble.FileHit.HELPER);
    assert_true (f.grid.hit_test (x + 3, y + 50, out position) == Marble.FileHit.CELL);
    assert_true (f.grid.hit_test (x + 125, y + 50, out position) == Marble.FileHit.BLANK);
    assert_cmpint (position, CompareOperator.EQ, -1);

    f.grid.on_motion (x + 60, y + 40);
    assert_cmpstr (f.grid.cursor.name, CompareOperator.EQ, "pointer");
    f.grid.on_motion (x + 60, y + 115);
    assert_null (f.grid.cursor);
    f.grid.on_motion (f.bounds (5).origin.x + 60, f.bounds (5).origin.y + 40);
    assert_null (f.grid.cursor);
}

private void test_keys () {
    var shift = Gdk.ModifierType.SHIFT_MASK;
    var control = Gdk.ModifierType.CONTROL_MASK;
    // Nothing is selected, and the keyboard is on the first item
    f.grid.key (Gdk.Key.Right, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "1");
    f.grid.key (Gdk.Key.Down, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "6");
    f.grid.key (Gdk.Key.Left, 0);
    f.grid.key (Gdk.Key.Left, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "4");
    f.grid.key (Gdk.Key.Up, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "4");
    f.grid.key (Gdk.Key.Right, shift);
    f.grid.key (Gdk.Key.Right, shift);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "4 5 6");
    // The anchor stays when the range turns back
    for (int i = 0; i < 3; i++) {
        f.grid.key (Gdk.Key.Left, shift);
    }
    assert_cmpstr (f.selected (), CompareOperator.EQ, "3 4");
    f.grid.key (Gdk.Key.End, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "29");
    f.grid.key (Gdk.Key.Down, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "29");
    f.grid.key (Gdk.Key.Up, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "24");
    f.grid.key (Gdk.Key.Home, 0);
    f.spin ();
    f.grid.key (Gdk.Key.Page_Down, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "20");
    f.spin ();
    f.grid.key (Gdk.Key.Page_Up, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "0");

    f.grid.key (Gdk.Key.Return, 0);
    f.grid.key (Gdk.Key.space, 0);
    f.grid.key (Gdk.Key.space, control);
    f.grid.key (Gdk.Key.Menu, 0);
    f.grid.key (Gdk.Key.a, 0);
    assert_cmpstr (f.log, CompareOperator.EQ, "open 0 false;open 0 true;open 0 true;menu 0;typed a;");
    f.grid.key (Gdk.Key.a, control);
    assert_cmpuint (f.grid.get_selected ().length, CompareOperator.EQ, 30);
    f.grid.key (Gdk.Key.Escape, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "");

    assert_true (f.grid.key (Gdk.Key.plus, control));
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, 2);
    f.grid.key (Gdk.Key.minus, control);
    f.grid.key (Gdk.Key.minus, control);
    f.grid.key (Gdk.Key.minus, control);
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, 0);
    f.grid.key (Gdk.Key.@0, control);
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, 1);
    assert_true (f.grid.key (Gdk.Key.Left, control));
    assert_false (f.grid.key (Gdk.Key.h, control));
    assert_false (f.grid.key (Gdk.Key.Left, Gdk.ModifierType.ALT_MASK));
    assert_false (f.grid.key (Gdk.Key.F5, 0));
    assert_true (f.grid.on_key (Gdk.Key.KP_Right, 0, 0));
}

private void test_wheel_and_scroll () {
    assert_true (f.grid.wheel (-1, Gdk.ModifierType.CONTROL_MASK, Gdk.ScrollUnit.WHEEL));
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, 2);
    f.grid.wheel (1, Gdk.ModifierType.CONTROL_MASK, Gdk.ScrollUnit.WHEEL);
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, 1);
    f.spin ();
    f.grid.wheel (1, 0, Gdk.ScrollUnit.WHEEL);
    assert_cmpint ((int) f.grid.scrolled.vadjustment.value, CompareOperator.EQ, 71);
    // The overlay scrollbar shows while the view moves, and goes again
    var bar = f.grid.get_last_child ().get_prev_sibling ();
    assert_true (bar.has_css_class ("active"));
    f.spin (1300);
    assert_false (bar.has_css_class ("active"));
    f.grid.wheel (-71, 0, Gdk.ScrollUnit.SURFACE);
    assert_cmpint ((int) f.grid.scrolled.vadjustment.value, CompareOperator.LE, 1);

    // The cell brought into view ends flush with the edge
    f.grid.select (29);
    f.grid.reveal (29);
    f.spin (300);
    var last = f.bounds (29);
    assert_cmpfloat_with_epsilon (last.origin.y + last.size.height, 600, 7);
    f.grid.reveal (0);
    f.spin (300);
    assert_cmpfloat_with_epsilon (f.bounds (0).origin.y, 0, 7);
    f.grid.zoom_in ();
    f.grid.zoom_out ();
    f.grid.zoom_reset ();
    f.grid.reveal (1000);
    f.grid.select (1000);
}

private void test_rubberband () {
    f.click (20, 60, 40);
    // From the margin, over the first two cells by more than the inset
    f.grid.press (1, 1, 2, 2, 0);
    f.grid.update_band (3, 3);
    f.grid.update_band (150, 60);
    f.spin ();
    assert_cmpstr (f.selected (), CompareOperator.EQ, "0 1");
    f.grid.update_band (148, 60);
    f.grid.update_band (11, 60);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "");
    f.grid.stop_band ();

    // Beside the icon, since a click on a folder's icon opens it
    f.click (1, 3, 50);
    f.grid.press (1, 1, 2, 2, Gdk.ModifierType.CONTROL_MASK);
    f.grid.update_band (150, 60);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "0");
    // Past the bottom edge the view scrolls and the band goes on
    f.grid.update_band (150, 640);
    f.spin (300);
    assert_cmpfloat (f.grid.scrolled.vadjustment.value, CompareOperator.GT, 100);
    f.grid.update_band (150, 300);
    f.spin (100);
    f.grid.on_drag_end (0, 0);
    var drag = new Gtk.GestureDrag ();
    f.grid.on_drag_update (drag, 1, 1);
}

private Gdk.ContentProvider? carry () {
    return new Gdk.ContentProvider.for_value ("files");
}

private Gdk.DragAction allow_folders (Marble.FileItem? item) {
    var position = f.position_of (item);
    return position >= 0 && position < 4 ? Gdk.DragAction.MOVE : 0;
}

private bool take (Marble.FileItem? item, Value value) {
    f.log += "drop %d %s;".printf (f.position_of (item), value.get_string ());
    return true;
}

private void test_drag_and_drop () {
    var source = new Gtk.DragSource ();
    var r = f.bounds (5);
    assert_null (f.grid.on_drag_prepare (source, 800, 590));
    assert_null (f.grid.on_drag_prepare (source, r.origin.x + 60, r.origin.y + 40));
    f.grid.drag_requested.connect (carry);
    assert_nonnull (f.grid.on_drag_prepare (source, r.origin.x + 60, r.origin.y + 40));

    f.grid.set_drop_types ({ typeof (string) });
    f.grid.drop_hover.connect (allow_folders);
    f.grid.dropped.connect (take);
    var folder = f.bounds (1);
    assert_true (f.grid.on_drop_motion (folder.origin.x + 60, folder.origin.y + 40) == Gdk.DragAction.MOVE);
    assert_true (f.grid.get_cell (1).has_css_class ("drop-target"));
    assert_true (f.grid.on_drop_motion (r.origin.x + 60, r.origin.y + 40) == 0);
    assert_false (f.grid.get_cell (1).has_css_class ("drop-target"));
    f.grid.on_drop_motion (folder.origin.x + 60, folder.origin.y + 40);
    f.grid.on_drop_leave ();
    assert_false (f.grid.get_cell (1).has_css_class ("drop-target"));
    assert_true (f.grid.on_drop ("x", folder.origin.x + 60, folder.origin.y + 40));
    assert_cmpstr (f.log, CompareOperator.EQ, "drop 1 x;");

    // What the source offers, the pointer and the keys come with a drop; one that only asks is answered with asking
    var seen = new GridDropSeen ();
    f.grid.drop_hover.connect (seen.on_hover);
    f.grid.dropped.connect (seen.on_dropped);
    var x = folder.origin.x + 60;
    var y = folder.origin.y + 40;
    assert_true (f.grid.on_drop_motion (x, y, Gdk.DragAction.ASK, Gdk.ModifierType.ALT_MASK) == Gdk.DragAction.ASK);
    f.grid.on_drop ("x", x, y, Gdk.DragAction.ASK, Gdk.ModifierType.ALT_MASK);
    var expected = "%u %d,%d %u".printf ((uint) Gdk.DragAction.ASK, (int) x, (int) y, (uint) Gdk.ModifierType.ALT_MASK);
    assert_cmpstr (seen.hover, CompareOperator.EQ, expected);
    assert_cmpstr (seen.drop, CompareOperator.EQ, expected);

    // With something to drag, the right button's menu waits for it to come up without a drag
    f.log = "";
    var menus = new GridDropSeen ();
    f.grid.context_menu_requested.connect (menus.on_menu);
    f.grid.press (3, 1, x, y, 0);
    assert_cmpint (menus.menus, CompareOperator.EQ, 0);
    f.grid.release (3, x, y);
    assert_cmpint (menus.menus, CompareOperator.EQ, 1);
    f.grid.press (3, 1, x, y, 0);
    assert_nonnull (f.grid.on_drag_prepare (source, x, y));
    f.grid.release (3, x, y);
    assert_cmpint (menus.menus, CompareOperator.EQ, 1);
}

private class GridDropSeen : Object {
    public string hover = "";
    public string drop = "";
    public int menus = 0;

    public void on_menu () {
        menus++;
    }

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

private void test_double_click_to_open () {
    f.grid.single_click_open = false;
    var r = f.bounds (1);
    var name = f.grid.get_cell (1).get_name_rect ();
    var x = r.origin.x + name.origin.x + name.size.width / 2;
    var y = r.origin.y + name.origin.y + 3;
    f.log = "";
    f.grid.press (1, 1, x, y, 0);
    f.grid.release (1, x, y);
    assert_false ("open" in f.log);
    assert_true (f.model.is_selected (1));
    f.grid.on_motion (x, y);
    assert_null (f.grid.cursor);
    f.grid.press (1, 2, x, y, 0);
    f.grid.release (1, x, y);
    assert_true ("open 1 false;" in f.log);
}

/** A folder's icon and its name open with one click, or with a double one when single clicks are off */
private void test_folder_icon_and_name () {
    // 60,40 is on the icon, 60,90 on the name, 3,50 on the rest of the cell
    int[] heights = { 40, 90 };
    for (int i = 0; i < heights.length; i++) {
        var y = heights[i];
        f.grid.single_click_open = true;
        f.grid.unselect_all ();
        f.log = "";
        f.click (1, 60, y);
        assert_cmpstr (f.log, CompareOperator.EQ, "open 1 false;");
        assert_cmpstr (f.selected (), CompareOperator.EQ, "");

        // Both clicks of a double click
        f.log = "";
        f.click (2, 60, y);
        f.click (2, 60, y, 0, 1, 2);
        assert_cmpstr (f.log, CompareOperator.EQ, "open 2 false;");

        // With a key held it only selects
        f.log = "";
        f.click (1, 60, y, Gdk.ModifierType.CONTROL_MASK);
        f.click (3, 60, y, Gdk.ModifierType.SHIFT_MASK);
        assert_cmpstr (f.log, CompareOperator.EQ, "");

        // A file's still takes a double click
        f.click (5, 60, y);
        assert_cmpstr (f.log, CompareOperator.EQ, "");
        assert_cmpstr (f.selected (), CompareOperator.EQ, "5");
        f.click (5, 60, y, 0, 1, 2);
        assert_cmpstr (f.log, CompareOperator.EQ, "open 5 false;");

        f.grid.single_click_open = false;
        f.grid.unselect_all ();
        f.log = "";
        f.click (1, 60, y);
        assert_cmpstr (f.log, CompareOperator.EQ, "");
        assert_cmpstr (f.selected (), CompareOperator.EQ, "1");
        f.click (1, 60, y, 0, 1, 2);
        assert_cmpstr (f.log, CompareOperator.EQ, "open 1 false;");
    }

    // The rest of a folder's cell selects
    f.grid.single_click_open = true;
    f.grid.unselect_all ();
    f.log = "";
    f.click (1, 3, 50);
    assert_cmpstr (f.log, CompareOperator.EQ, "");
    assert_cmpstr (f.selected (), CompareOperator.EQ, "1");
}

private void on_renamed (Marble.FileItem item, string name) {
    f.log += "rename %d %s;".printf (f.position_of (item), name);
}

private void test_rename () {
    f.grid.renamed.connect (on_renamed);
    f.grid.key (Gdk.Key.F2, 0);
    assert_null (f.grid.editor);
    f.grid.select (6);
    f.grid.key (Gdk.Key.F2, 0);
    f.spin ();
    var cell = f.grid.get_cell (6);
    assert_true (cell.has_css_class ("renaming"));
    assert_cmpint ((int) cell.get_editor_rect ().origin.y, CompareOperator.EQ, 74);
    assert_cmpstr (f.grid.editor.text, CompareOperator.EQ, "item 06");
    // Keys and clicks in the field are its own
    assert_false (f.grid.on_key (Gdk.Key.Right, 0, 0));
    f.click (6, 60, 90);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "6");
    assert_nonnull (f.grid.editor);
    f.grid.editor.cancel ();
    assert_false (cell.has_css_class ("renaming"));

    f.grid.rename_selected ();
    f.grid.editor.commit ();
    f.grid.rename_selected ();
    var view = (Gtk.TextView) ((Gtk.ScrolledWindow) f.grid.editor.get_first_child ()).child;
    view.buffer.text = "new name";
    // A press elsewhere gives the name
    f.click (8, 60, 40);
    assert_cmpstr (f.log, CompareOperator.EQ, "rename 6 new name;");
    assert_null (f.grid.editor);

    // Items that go away take their field with them
    f.grid.rename_selected ();
    f.store.splice (8, 1, {});
    f.spin ();
    assert_null (f.grid.editor);
}

private void test_model_and_direction () {
    f.grid.select (29);
    f.store.splice (10, 20, {});
    f.spin ();
    f.grid.key (Gdk.Key.Left, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "8");

    Gtk.Widget.set_default_direction (Gtk.TextDirection.RTL);
    f.grid.queue_resize ();
    f.spin ();
    var first = f.bounds (0);
    assert_cmpint ((int) (first.origin.x + first.size.width), CompareOperator.EQ, 808 - 6);
    assert_cmpint ((int) f.grid.get_cell (0).get_helper_rect ().origin.x, CompareOperator.EQ, 120 - 16 - 24);
    // Left goes to the next item
    f.grid.select (0);
    f.grid.key (Gdk.Key.Left, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "1");
    Gtk.Widget.set_default_direction (Gtk.TextDirection.LTR);
}

private void test_disposal () {
    var grid_ref = WeakRef (f.grid);
    var cell_ref = WeakRef (f.grid.get_cell (0));
    var item_ref = WeakRef (f.store.get_item (0));
    f.grid.reveal (20);
    f.close ();
    f = new Fixture ();
    assert_null (grid_ref.get ());
    assert_null (cell_ref.get ());
    assert_null (item_ref.get ());
}

private void test_fill_columns () {
    ((Item) f.store.get_item (0)).tip = "folder/item 00";
    f.grid.compact = true;
    f.grid.fill_columns = true;
    f.grid.name_tooltips = true;
    f.spin ();
    // Six columns in 808, 12 from the edges and between tiles that share the rest
    var pitch = (808 - 24 + 12) / 6;
    var first = f.bounds (0);
    assert_cmpint ((int) first.origin.x, CompareOperator.EQ, 12);
    assert_cmpint ((int) first.size.width, CompareOperator.EQ, pitch - 12);
    assert_cmpint ((int) first.size.height, CompareOperator.EQ, 6 + 64 + 6 + line_height () + 6);
    assert_cmpint ((int) (f.bounds (5).origin.x - first.origin.x), CompareOperator.EQ, 5 * pitch);
    var cell = f.grid.get_cell (0);
    assert_cmpint ((int) cell.get_icon_rect ().origin.x, CompareOperator.EQ, (pitch - 12 - 64) / 2);
    assert_cmpstr (cell.tooltip_text, CompareOperator.EQ, "folder/item 00");

    assert_false (cell.tooltip_on_name);
    f.grid.tooltips_on_name = true;
    assert_true (cell.tooltip_on_name);
    assert_true (cell.over_name (cell.get_width () / 2, 76 + line_height () / 2));
    assert_false (cell.over_name (cell.get_width () / 2, 30));
    assert_false (cell.over_name (2, 76 + line_height () / 2));

    // Narrowing takes a column away rather than being refused
    f.window.set_default_size (500, 600);
    f.spin ();
    assert_cmpint ((int) f.bounds (3).origin.x, CompareOperator.EQ, 12);

    f.grid.fill_columns = false;
    f.spin ();
    assert_cmpint ((int) f.bounds (0).size.width, CompareOperator.EQ, 118);
}

/** A theme that spaces grid views out, as Granite's and libadwaita's do, only more so */
private void test_theme_spacing () {
    var theme = new Gtk.CssProvider ();
    theme.load_from_string ("""
        gridview { padding: 1rem; border-spacing: 1rem; margin: 5px; }
        gridview > child { padding: 3px; margin: 3px; border: 2px solid red; min-height: 400px; }
        scrolledwindow, label, image { padding: 4px; margin: 4px; }
    """);
    Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), theme,
                                               Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    f.spin ();
    assert_allocations ();
    Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), theme);
}

private void test_allocations () {
    assert_allocations ();
}

/** The default zoom: cells 120 wide at a pitch of 137, rows 17 apart, 6 from the edges */
private void assert_allocations () {
    var tall = 119 + line_height () - 15;
    for (uint i = 0; i < 12; i++) {
        var r = f.bounds (i);
        assert_cmpint ((int) r.origin.x, CompareOperator.EQ, 6 + 137 * (int) (i % 5));
        assert_cmpint ((int) r.origin.y, CompareOperator.EQ, 6 + (tall + 17) * (int) (i / 5));
        assert_cmpint ((int) r.size.width, CompareOperator.EQ, 120);
        assert_cmpint ((int) r.size.height, CompareOperator.EQ, tall);
    }
    var cell = f.grid.get_cell (0);
    Graphene.Rect icon = {};
    assert_true (cell.get_first_child ().compute_bounds (cell, out icon));
    assert_cmpint ((int) icon.origin.x, CompareOperator.EQ, 28);
    assert_cmpint ((int) icon.origin.y, CompareOperator.EQ, 8);
}

// The look of an application that keeps the desktop theme's own grid: nothing of it unless asked for
private void test_theme_options () {
    assert_false (f.grid.compact);
    assert_false (f.grid.theme_style);
    assert_true (f.grid.hover_marks);
    var plain = f.bounds (0);
    assert_cmpint ((int) plain.origin.x, CompareOperator.EQ, 6);
    assert_cmpint ((int) plain.size.width, CompareOperator.EQ, 120);

    f.grid.compact = true;
    f.grid.name_lines = 2;
    f.grid.name_ellipsize = Pango.EllipsizeMode.MIDDLE;
    f.grid.hover_marks = false;
    f.grid.theme_style = true;
    f.spin ();
    assert_true (f.grid.has_css_class ("theme-style"));
    var first = f.bounds (0);
    assert_cmpint ((int) first.origin.x, CompareOperator.EQ, 12);
    assert_cmpint ((int) first.origin.y, CompareOperator.EQ, 12);
    assert_cmpint ((int) first.size.width, CompareOperator.EQ, 118);
    assert_cmpint ((int) (f.bounds (1).origin.x - first.origin.x), CompareOperator.EQ, 130);
    assert_cmpint ((int) f.grid.get_cell (0).get_icon_rect ().origin.y, CompareOperator.EQ, 6);

    // A long name stops at two lines, and a note goes under it
    var item = (Item) f.store.get_item (0);
    item.name = "a name long enough to take a great many lines of a cell this narrow, far more than two";
    item.changed ();
    f.spin ();
    var height = f.bounds (0).size.height;
    item.note = "Changed";
    item.changed ();
    f.spin ();
    var noted = f.bounds (0).size.height;
    assert_cmpfloat (noted - height, CompareOperator.GE, 15);
    assert_cmpfloat (noted, CompareOperator.LE, 73 + 2 * 17 + 3 + 17 + 6);
    // The row is as tall as its tallest cell
    assert_cmpfloat (f.bounds (1).size.height, CompareOperator.EQ, noted);

    // No check mark: nothing is there to hit
    f.grid.select (1);
    assert_cmpfloat (f.grid.get_cell (1).get_helper_rect ().size.width, CompareOperator.EQ, 0);
    int position;
    var second = f.bounds (1);
    assert_true (f.grid.hit_test (second.origin.x + 16, second.origin.y + 16, out position) != Marble.FileHit.HELPER);
    f.grid.hover_marks = true;
    assert_cmpfloat (f.grid.get_cell (1).get_helper_rect ().size.width, CompareOperator.GT, 0);
}

private void test_choices () {
    assert_false (f.grid.name_tooltips);
    assert_true (f.grid.renamable && f.grid.user_zoom && f.grid.blank_unselects);
    assert_null (f.grid.get_cell (0).tooltip_text);
    f.grid.name_tooltips = true;
    f.spin ();
    assert_cmpstr (f.grid.get_cell (0).tooltip_text, CompareOperator.EQ, "item 00");

    f.grid.renamable = false;
    f.grid.select (1);
    f.grid.start_rename (1);
    assert_null (f.grid.editor);
    assert_false (f.grid.key (Gdk.Key.F2, 0));

    var level = f.grid.zoom_level;
    f.grid.user_zoom = false;
    f.grid.wheel (-1, Gdk.ModifierType.CONTROL_MASK, Gdk.ScrollUnit.WHEEL);
    assert_false (f.grid.key (Gdk.Key.plus, Gdk.ModifierType.CONTROL_MASK));
    assert_cmpint (f.grid.zoom_level, CompareOperator.EQ, level);

    f.grid.blank_unselects = false;
    f.grid.press (1, 1, 800, 580, 0);
    f.grid.release (1, 800, 580);
    f.grid.stop_band ();
    f.grid.press (3, 1, 800, 580, 0);
    assert_cmpstr (f.selected (), CompareOperator.EQ, "1");

    // An item's menu leaves its mark until the view is used again
    f.grid.theme_style = true;
    f.spin ();
    f.click (2, 60, 40, 0, 3);
    assert_true (f.grid.has_css_class ("menu"));
    f.grid.press (1, 1, 800, 580, 0);
    assert_false (f.grid.has_css_class ("menu"));
}

private void add (string name, TestFixtureFunc test) {
    TestSuite.get_root ().add (new TestCase (name, set_up, test, tear_down));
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

    add ("allocations", (TestFixtureFunc) test_allocations);
    add ("theme-spacing", (TestFixtureFunc) test_theme_spacing);
    add ("geometry", (TestFixtureFunc) test_geometry);
    add ("metrics", (TestFixtureFunc) test_metrics);
    add ("names", (TestFixtureFunc) test_names);
    add ("states", (TestFixtureFunc) test_states);
    add ("fill-columns", (TestFixtureFunc) test_fill_columns);
    add ("clicks", (TestFixtureFunc) test_clicks);
    add ("hits", (TestFixtureFunc) test_hits);
    add ("keys", (TestFixtureFunc) test_keys);
    add ("wheel-and-scroll", (TestFixtureFunc) test_wheel_and_scroll);
    add ("rubberband", (TestFixtureFunc) test_rubberband);
    add ("drag-and-drop", (TestFixtureFunc) test_drag_and_drop);
    add ("double-click-to-open", (TestFixtureFunc) test_double_click_to_open);
    add ("folder-icon-and-name", (TestFixtureFunc) test_folder_icon_and_name);
    add ("rename", (TestFixtureFunc) test_rename);
    add ("model-and-direction", (TestFixtureFunc) test_model_and_direction);
    add ("choices", (TestFixtureFunc) test_choices);
    add ("theme-options", (TestFixtureFunc) test_theme_options);
    add ("disposal", (TestFixtureFunc) test_disposal);
    return Test.run ();
}
