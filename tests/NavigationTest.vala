/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

private Marble.Crumb[] path (string[] names) {
    Marble.Crumb[] crumbs = {};
    for (int i = 0; i < names.length; i++) {
        crumbs += new Marble.Crumb (names[i], i == 0 ? new ThemedIcon ("go-home-symbolic") : null);
    }
    return crumbs;
}

private void spin (uint ms = 100) {
    var loop = new MainLoop ();
    Timeout.add (ms, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

private Gtk.Widget child (Gtk.Widget parent, int index) {
    var widget = parent.get_first_child ();
    for (int i = 0; i < index; i++) {
        widget = widget.get_next_sibling ();
    }
    return widget;
}

private Graphene.Rect bounds (Gtk.Widget widget, Gtk.Widget of) {
    Graphene.Rect rect;
    assert_true (widget.compute_bounds (of, out rect));
    return rect;
}

/** A window with a bar holding crumbs, and something else that takes the keyboard */
private class Fixture {
    public Marble.NavigationBar bar = new Marble.NavigationBar ();
    public Marble.Breadcrumbs crumbs = new Marble.Breadcrumbs ();
    public Gtk.Button other = new Gtk.Button.with_label ("elsewhere");
    public Gtk.Label blank = new Gtk.Label ("page");
    public Gtk.Window window;
    public string log = "";

    public Fixture () {
        crumbs.set_crumbs (path ({ "home", "Documents", "Travel", "Tickets" }));
        crumbs.activated.connect (on_activated);
        crumbs.middle_clicked.connect (on_middle);
        crumbs.context_menu_requested.connect (on_menu);
        crumbs.drop_hover.connect (on_hover);
        crumbs.dropped.connect (on_dropped);
        bar.content = crumbs;
        bar.address = "/home/user";
        bar.placeholder = "Path";
        bar.search_placeholder = "Search";
        bar.left_activated.connect (on_left);
        bar.refresh.connect (on_refresh);
        bar.stop.connect (on_stop);
        bar.edit_started.connect (on_started);
        bar.edit_ended.connect (on_ended);
        bar.accepted.connect (on_accepted);
        bar.text_edited.connect (on_edited);
        bar.suggestion_move.connect (on_move);
        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        box.append (bar);
        box.append (other);
        box.append (blank);
        window = new Gtk.Window () { child = box };
        window.set_default_size (500, 300);
        window.present ();
        other.grab_focus ();
        spin ();
    }

    private void on_activated (int index) {
        log += "activated %d;".printf (index);
    }

    private void on_middle (int index) {
        log += "middle %d;".printf (index);
    }

    private void on_menu (int index) {
        log += "menu %d;".printf (index);
    }

    private Gdk.DragAction on_hover (int index) {
        return index == 1 ? Gdk.DragAction.COPY : 0;
    }

    private bool on_dropped (int index) {
        log += "dropped %d;".printf (index);
        return true;
    }

    private void on_left () {
        log += "left;";
    }

    private void on_refresh () {
        log += "refresh;";
    }

    private void on_stop () {
        log += "stop;";
    }

    private void on_started () {
        log += "started;";
    }

    private void on_ended () {
        log += "ended;";
    }

    private void on_accepted (string text) {
        log += "accepted %s;".printf (text);
    }

    private void on_edited (string text) {
        log += "edited %s;".printf (text);
    }

    private void on_move (int delta) {
        log += "move %d;".printf (delta);
    }

    public string take () {
        var taken = log;
        log = "";
        return taken;
    }

    public Gtk.Button left () {
        return (Gtk.Button) child (child (bar, 0), 0);
    }

    public Gtk.Widget field () {
        return child (child (bar, 0), 1);
    }

    public Gtk.Button right () {
        return (Gtk.Button) child (child (bar, 0), 2);
    }

    public Gtk.Entry entry () {
        return (Gtk.Entry) child (field (), 1);
    }
}

private void set_up (Fixture* fixture) {
}

private void test_crumb_keys (Fixture* unused) {
    var f = new Fixture ();
    assert_false (f.crumbs.focus_crumbs);
    assert_false (child (f.crumbs, 0).focusable);
    f.crumbs.focus_crumbs = true;
    spin ();

    // Tab goes from the left button to the crumbs and through them
    f.window.set_focus (null);
    f.window.child_focus (Gtk.DirectionType.TAB_FORWARD);
    f.window.child_focus (Gtk.DirectionType.TAB_FORWARD);
    assert_true (f.window.get_focus () == child (f.crumbs, 0));
    f.window.child_focus (Gtk.DirectionType.TAB_FORWARD);
    assert_true (f.window.get_focus () == child (f.crumbs, 1));

    assert_true (f.crumbs.key (Gdk.Key.Right, 0));
    assert_true (f.window.get_focus () == child (f.crumbs, 2));
    assert_true (f.crumbs.key (Gdk.Key.Left, 0));
    assert_true (f.crumbs.key (Gdk.Key.Left, 0));
    assert_true (f.crumbs.key (Gdk.Key.Left, 0));
    assert_true (f.window.get_focus () == child (f.crumbs, 0));
    assert_false (f.crumbs.key (Gdk.Key.a, 0));

    f.log = "";
    assert_true (f.crumbs.key (Gdk.Key.Return, 0));
    assert_true (f.crumbs.key (Gdk.Key.space, 0));
    assert_true (f.crumbs.key (Gdk.Key.Menu, 0));
    assert_false (f.bar.editing);
    assert_true (f.log.contains ("0"));
    f.window.destroy ();
}

// A toggle button in the left button's place is seen to be on
private void test_bar_toggle (Fixture* unused) {
    var f = new Fixture ();
    var toggle = new Gtk.ToggleButton () { icon_name = "system-search-symbolic" };
    f.bar.left_widget = toggle;
    f.bar.flat = true;
    spin ();
    var off = picture (toggle);
    toggle.active = true;
    spin ();
    assert_false (picture (toggle).compare (off) == 0);
    toggle.active = false;
    spin ();
    assert_true (picture (toggle).compare (off) == 0);
    f.window.destroy ();
}

private Bytes picture (Gtk.Widget widget) {
    var paintable = new Gtk.WidgetPaintable (widget);
    var snapshot = new Gtk.Snapshot ();
    int width = widget.get_width (), height = widget.get_height ();
    paintable.snapshot (snapshot, width, height);
    var texture = widget.get_native ().get_renderer ().render_texture (snapshot.free_to_node (),
                                                                       Graphene.Rect ().init (0, 0, width, height));
    var pixels = new uint8[width * height * 4];
    texture.download (pixels, width * 4);
    return new Bytes (pixels);
}

private void test_bar_header_height (Fixture* unused) {
    int[] heights = { 38, 48, 0, 40 };
    var bar = new Marble.NavigationBar () { flat = true };
    assert_cmpint (bar.header_height, CompareOperator.EQ, 40);
    bar.header_height = 38;
    var header = new Gtk.HeaderBar () { title_widget = bar };
    var window = new Gtk.Window () { titlebar = header };
    window.set_default_size (700, 200);
    window.present ();
    foreach (var height in heights) {
        bar.header_height = height;
        spin ();
        assert_cmpint (bar.get_height (), CompareOperator.EQ, 32);
        if (height > 0) {
            int natural;
            header.measure (Gtk.Orientation.VERTICAL, -1, null, out natural, null, null);
            assert_cmpint (natural - height, CompareOperator.GE, 0);
            assert_cmpint (natural - height, CompareOperator.LE, 1);
            Graphene.Rect at;
            assert_true (bar.compute_bounds (header, out at));
            assert_cmpfloat (Math.fabs (at.origin.y + 16 - header.get_height () / 2.0), CompareOperator.LE, 1);
        } else {
            assert_false (header.has_css_class ("navigation-header"));
        }
    }
    window.destroy ();
}

private void test_crumb_geometry (Fixture* unused) {
    var f = new Fixture ();
    assert_cmpint (f.crumbs.n_crumbs, CompareOperator.EQ, 4);
    assert_null (f.crumbs.get_crumb (4));
    assert_cmpstr (f.crumbs.get_crumb (1).name, CompareOperator.EQ, "Documents");
    var first = bounds (child (f.crumbs, 0), f.crumbs);
    var second = bounds (child (f.crumbs, 1), f.crumbs);
    assert_cmpint ((int) first.origin.x, CompareOperator.EQ, 7);
    // The next crumb is its width and 23 further on
    assert_cmpint ((int) (second.origin.x - first.origin.x - first.size.width), CompareOperator.EQ, 23);

    int chevron = (int) (first.origin.x + first.size.width) + 4;
    assert_cmpint (f.crumbs.crumb_at (2), CompareOperator.EQ, 0);
    assert_cmpint (f.crumbs.crumb_at (chevron + 4), CompareOperator.EQ, 0);
    assert_cmpint (f.crumbs.crumb_at (chevron + 6), CompareOperator.EQ, 1);
    assert_cmpint (f.crumbs.crumb_at (f.crumbs.get_width () - 1), CompareOperator.EQ, -1);

    f.crumbs.set_direction (Gtk.TextDirection.RTL);
    spin ();
    var mirrored = bounds (child (f.crumbs, 0), f.crumbs);
    assert_cmpint ((int) (mirrored.origin.x + mirrored.size.width), CompareOperator.EQ, f.crumbs.get_width () - 7);
    assert_cmpint (f.crumbs.crumb_at (f.crumbs.get_width () - 2), CompareOperator.EQ, 0);
    assert_cmpint (f.crumbs.crumb_at (1), CompareOperator.EQ, -1);
    f.window.destroy ();
}

private void test_crumb_shrinking (Fixture* unused) {
    var crumbs = new Marble.Breadcrumbs ();
    crumbs.set_crumbs (path ({ "home", "Alpha project folder", "Bravo collection of things",
                               "Delta archive with a long name" }));
    var window = new Gtk.Window () { child = crumbs, decorated = false };
    window.present ();
    spin ();
    int[] natural = {};
    for (int i = 0; i < 4; i++) {
        int n;
        child (crumbs, i).measure (Gtk.Orientation.HORIZONTAL, -1, null, out n, null, null);
        natural += n;
    }
    int total;
    crumbs.measure (Gtk.Orientation.HORIZONTAL, -1, null, out total, null, null);

    crumbs.allocate (total - 100, 32, -1, null);
    assert_cmpint (child (crumbs, 0).get_width (), CompareOperator.EQ, natural[0]);
    assert_cmpint (child (crumbs, 3).get_width (), CompareOperator.EQ, natural[3]);
    assert_cmpint (child (crumbs, 1).get_width (), CompareOperator.LT, natural[1]);
    assert_cmpint (child (crumbs, 2).get_width (), CompareOperator.LT, natural[2]);

    // Then the last one too, the first staying whole
    crumbs.allocate (natural[0] + 200, 32, -1, null);
    assert_cmpint (child (crumbs, 0).get_width (), CompareOperator.EQ, natural[0]);
    assert_cmpint (child (crumbs, 3).get_width (), CompareOperator.LT, natural[3]);
    window.destroy ();
}

private void test_crumb_input (Fixture* unused) {
    var f = new Fixture ();
    double second = bounds (child (f.crumbs, 1), f.crumbs).origin.x + 2;
    f.crumbs.press (Gdk.BUTTON_PRIMARY, second, 5);
    f.crumbs.release (Gdk.BUTTON_PRIMARY, second, Gdk.ModifierType.CONTROL_MASK);
    assert_cmpstr (f.take (), CompareOperator.EQ, "activated 1;");
    f.crumbs.press (Gdk.BUTTON_MIDDLE, second, 5);
    f.crumbs.release (Gdk.BUTTON_MIDDLE, second, 0);
    assert_cmpstr (f.take (), CompareOperator.EQ, "middle 1;");
    f.crumbs.press (Gdk.BUTTON_SECONDARY, second, 5);
    f.crumbs.release (Gdk.BUTTON_SECONDARY, second, 0);
    assert_cmpstr (f.take (), CompareOperator.EQ, "menu 1;");
    // Released over another crumb, or pressed after the last one
    f.crumbs.press (Gdk.BUTTON_PRIMARY, second, 5);
    f.crumbs.release (Gdk.BUTTON_PRIMARY, 2, 0);
    f.crumbs.press (Gdk.BUTTON_PRIMARY, f.crumbs.get_width () - 1, 5);
    f.crumbs.release (Gdk.BUTTON_PRIMARY, f.crumbs.get_width () - 1, 0);
    assert_cmpstr (f.take (), CompareOperator.EQ, "");

    var tooltip = (Gtk.Tooltip) Object.new (typeof (Gtk.Tooltip));
    bool shown;
    Signal.emit_by_name (f.crumbs, "query-tooltip", (int) second, 5, false, tooltip, out shown);
    assert_true (shown);
    Signal.emit_by_name (f.crumbs, "query-tooltip", f.crumbs.get_width () - 1, 5, false, tooltip, out shown);
    assert_false (shown);

    f.crumbs.set_drop_types ({ typeof (string) });
    assert_true (f.crumbs.on_drop_motion (second, 5) == Gdk.DragAction.COPY);
    assert_true (child (f.crumbs, 1).has_css_class ("drop-target"));
    assert_true (f.crumbs.on_drop_motion (2, 5) == 0);
    assert_false (child (f.crumbs, 1).has_css_class ("drop-target"));
    f.crumbs.on_drop_motion (second, 5);
    f.crumbs.on_drop_leave ();
    assert_false (child (f.crumbs, 1).has_css_class ("drop-target"));
    var value = Value (typeof (string));
    value.set_string ("file");
    assert_true (f.crumbs.on_drop (value, second, 5));
    assert_false (f.crumbs.on_drop (value, f.crumbs.get_width () - 1, 5));
    assert_cmpstr (f.take (), CompareOperator.EQ, "dropped 1;");

    var details = new CrumbDropDetails ();
    f.crumbs.drop_hover.connect (details.on_hover);
    assert_true (f.crumbs.on_drop_motion (second, 5, Gdk.DragAction.ASK, Gdk.ModifierType.ALT_MASK)
                 == Gdk.DragAction.ASK);
    assert_cmpstr (details.seen, CompareOperator.EQ, "1 %u %d,5 %u".printf (
        (uint) Gdk.DragAction.ASK, (int) second, (uint) Gdk.ModifierType.ALT_MASK));
    f.window.destroy ();
}

private class CrumbDropDetails : Object {
    public string seen = "";

    public Gdk.DragAction on_hover (int index, Gdk.DragAction offered, double x, double y, Gdk.ModifierType state) {
        seen = "%d %u %d,%d %u".printf (index, (uint) offered, (int) x, (int) y, (uint) state);
        return Gdk.DragAction.COPY;
    }
}

private void test_crumb_animation (Fixture* unused) {
    var f = new Fixture ();
    Gtk.Settings.get_default ().gtk_enable_animations = true;
    f.crumbs.set_crumbs (path ({ "home", "Documents" }));
    assert_true (f.crumbs.animating);
    assert_cmpint (f.crumbs.n_crumbs, CompareOperator.EQ, 2);
    spin (50);
    spin (400);
    assert_false (f.crumbs.animating);
    assert_null (child (f.crumbs, 2));

    f.crumbs.set_crumbs (path ({ "home", "Documents", "Travel" }));
    assert_true (f.crumbs.animating);
    // Changed again before it is over
    f.crumbs.set_crumbs (path ({ "home" }));
    f.crumbs.set_crumbs (path ({ "home", "Music" }));
    spin (400);
    assert_false (f.crumbs.animating);
    assert_cmpint (f.crumbs.n_crumbs, CompareOperator.EQ, 2);

    // Sideways: nothing to animate
    f.crumbs.set_crumbs (path ({ "home", "Videos" }));
    assert_false (f.crumbs.animating);
    Gtk.Settings.get_default ().gtk_enable_animations = false;
    f.window.destroy ();
}

private void test_widths (Fixture* unused) {
    // Measured from the reference: window width less the 560 its header takes
    int[] rooms = { 254, 464, 640, 864, 1124, 1424, 1460, 2000 };
    int[] widths = { 254, 464, 633, 772, 844, 859, 860, 860 };
    for (int i = 0; i < rooms.length; i++) {
        assert_cmpint (Marble.NavigationBar.width_for (rooms[i]), CompareOperator.EQ, widths[i]);
    }
}

/** The reference header: its buttons take 132 at the start and 228 at the end */
private void test_header_widths (Fixture* unused) {
    int x, width;
    // An empty field, centred in the window
    int[] windows = { 888, 1024, 1280, 1600, 1920, 2560 };
    int[] widths = { 432, 557, 748, 845, 859, 860 };
    for (int i = 0; i < windows.length; i++) {
        Marble.NavigationBar.place (windows[i], 132, windows[i] - 360, 432, out x, out width);
        assert_cmpint (width, CompareOperator.EQ, widths[i]);
        assert_cmpint ((2 * (132 + x) + width - windows[i]).abs (), CompareOperator.LE, 1);
    }
    // A long address grows toward the start; at 688 either fills the room
    int[] long_windows = { 688, 1024, 1280 };
    int[] long_widths = { 328, 642, 790 };
    for (int i = 0; i < long_windows.length; i++) {
        Marble.NavigationBar.place (long_windows[i], 132, long_windows[i] - 360, 2000, out x, out width);
        assert_cmpint (width, CompareOperator.EQ, long_widths[i]);
    }
    Marble.NavigationBar.place (1024, 132, 664, 2000, out x, out width);
    assert_cmpint (132 + x, CompareOperator.EQ, 143);
    Marble.NavigationBar.place (688, 132, 328, 432, out x, out width);
    assert_cmpint (width, CompareOperator.EQ, 328);
}

/** In a header bar of 1024 */
private void test_header_bar (Fixture* unused) {
    var bar = new Marble.NavigationBar ();
    var start = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { width_request = 90 };
    var end = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { width_request = 190 };
    var header = new Gtk.HeaderBar () { title_widget = bar, show_title_buttons = false };
    header.pack_start (start);
    header.pack_end (end);
    var window = new Gtk.Window () { titlebar = header };
    window.set_default_size (1024, 200);
    window.present ();
    spin ();
    var parts = child (bar, 0);
    var rect = bounds (parts, header);
    assert_cmpint (((int) (2 * rect.origin.x + rect.size.width) - header.get_width ()).abs (), CompareOperator.LE, 1);
    int short_width = (int) rect.size.width;

    bar.content = new Gtk.Label (string.nfill (400, 'x')) { ellipsize = Pango.EllipsizeMode.END };
    spin ();
    rect = bounds (parts, header);
    assert_cmpint ((int) rect.size.width, CompareOperator.GT, short_width);
    // Off the centre, toward the start
    assert_cmpint ((int) (2 * rect.origin.x + rect.size.width), CompareOperator.LT, header.get_width () - 20);
    window.destroy ();
}

/** As a file manager has it: all the room between the buttons, however wide */
private void test_fill_header (Fixture* unused) {
    var bar = new Marble.NavigationBar ();
    var start = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { width_request = 100 };
    var end = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { width_request = 60 };
    var header = new Gtk.HeaderBar () { title_widget = bar, show_title_buttons = false };
    header.pack_start (start);
    header.pack_end (end);
    var window = new Gtk.Window () { titlebar = header };
    window.set_default_size (1100, 200);
    window.present ();
    spin ();
    var parts = child (bar, 0);
    assert_cmpint ((int) bounds (parts, header).size.width, CompareOperator.LT, 860);

    bar.fill_header = true;
    spin ();
    var rect = bounds (parts, header);
    var before = bounds (start, header);
    var after = bounds (end, header);
    // Nothing but the header's own spacing on either side
    assert_cmpint ((int) (rect.origin.x - before.origin.x - before.size.width), CompareOperator.LE, 12);
    assert_cmpint ((int) (after.origin.x - rect.origin.x - rect.size.width), CompareOperator.LE, 12);

    window.set_default_size (700, 200);
    spin (300);
    assert_cmpint ((int) bounds (parts, header).size.width, CompareOperator.EQ, bar.get_width ());
    assert_cmpint (bar.get_width (), CompareOperator.GT, 450);
    bar.fill_header = false;
    spin ();
    assert_false (bar.fill_header);
    window.destroy ();

    // Past the clamp's maximum, outside a header
    var wide = new Marble.NavigationBar () { fill_header = true };
    int natural;
    wide.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
    assert_cmpint (natural, CompareOperator.GT, 4000);
    wide.allocate (1500, 27, -1, null);
    assert_cmpint ((int) bounds (child (wide, 0), wide).size.width, CompareOperator.EQ, 1500);
}

private void test_bar_night (Fixture* unused) {
    var f = new Fixture ();
    Adw.StyleManager.get_default ().color_scheme = Adw.ColorScheme.FORCE_DARK;
    spin ();
    assert_true (f.bar.has_css_class ("night"));
    Adw.StyleManager.get_default ().color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    spin ();
    assert_false (f.bar.has_css_class ("night"));
    f.window.destroy ();
}

private void test_bar_rest (Fixture* unused) {
    var f = new Fixture ();
    assert_cmpint (f.bar.get_height (), CompareOperator.EQ, 27);
    assert_cmpint ((int) bounds (f.left (), f.bar).size.width, CompareOperator.EQ, 26);
    assert_cmpint ((int) bounds (f.right (), f.bar).size.width, CompareOperator.EQ, 26);
    assert_cmpint (f.field ().get_width (), CompareOperator.EQ, f.bar.get_width () - 52);
    f.left ().clicked ();
    f.right ().clicked ();
    assert_cmpstr (f.take (), CompareOperator.EQ, "left;refresh;");

    f.bar.loading = true;
    assert_cmpstr (f.right ().icon_name, CompareOperator.EQ, "process-stop-symbolic");
    f.right ().clicked ();
    assert_cmpstr (f.take (), CompareOperator.EQ, "stop;");
    f.bar.loading = false;
    f.bar.can_refresh = false;
    assert_false (f.right ().sensitive);

    var menu = new Gtk.Popover ();
    f.bar.left_popover = menu;
    f.left ().clicked ();
    assert_true (menu.visible);
    assert_cmpstr (f.take (), CompareOperator.EQ, "");
    f.bar.left_popover = new Gtk.Popover ();
    assert_null (menu.get_parent ());
    f.bar.left_icon_name = "system-search-symbolic";
    f.bar.left_tooltip = "Search";
    assert_cmpstr (f.bar.left_icon_name, CompareOperator.EQ, f.left ().icon_name);
    assert_cmpstr (f.bar.left_tooltip, CompareOperator.EQ, "Search");

    f.bar.content = null;
    assert_true (child (child (f.field (), 0), 0).visible);
    f.window.destroy ();
}

private void test_bar_crumbs_only (Fixture* unused) {
    var f = new Fixture ();
    f.bar.show_left_button = false;
    f.bar.show_right_button = false;
    f.bar.editable = false;
    spin ();
    assert_false (f.left ().visible || f.right ().visible);
    assert_cmpint ((int) bounds (f.field (), f.bar).size.width, CompareOperator.EQ, f.bar.get_width ());
    f.bar.click_field (300);
    assert_false (f.bar.editing);
    // The application may still ask for it
    f.bar.start_editing ();
    assert_true (f.bar.editing);
    f.bar.stop_editing ();
    f.bar.show_left_button = true;
    spin ();
    assert_true (f.left ().visible);
    f.window.destroy ();
}

private void test_bar_progress (Fixture* unused) {
    var f = new Fixture ();
    var osd = child (f.bar, 2);
    var trough = child (f.bar, 3);
    var fill = child (f.bar, 4);
    f.bar.progress = 0.5;
    spin ();
    var rect = bounds (osd, f.bar);
    assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 6);
    assert_cmpint ((int) rect.size.width, CompareOperator.EQ, f.bar.get_width () - 12);
    assert_cmpint ((int) rect.size.height, CompareOperator.EQ, 21);
    rect = bounds (trough, f.bar);
    assert_cmpint ((int) rect.origin.x, CompareOperator.EQ, 12);
    assert_cmpint ((int) rect.origin.y, CompareOperator.EQ, 6);
    assert_cmpint ((int) bounds (fill, f.bar).size.width, CompareOperator.EQ, (f.bar.get_width () - 24) / 2);
    f.bar.set_direction (Gtk.TextDirection.RTL);
    spin ();
    rect = bounds (fill, f.bar);
    assert_cmpint ((int) (rect.origin.x + rect.size.width), CompareOperator.EQ, f.bar.get_width () - 12);
    f.bar.progress = 7;
    assert_cmpfloat (f.bar.progress, CompareOperator.EQ, 1);
    f.bar.progress = 0;
    assert_false (osd.visible);
    f.window.destroy ();
}

/** The colour drawn at a point of the bar */
private Gdk.RGBA pixel (Fixture f, int x, int y) {
    spin ();
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (f.bar).snapshot (snapshot, f.bar.get_width (), f.bar.get_height ());
    var texture = f.window.get_renderer ().render_texture (snapshot.to_node (),
                                                           { { x, y }, { 1, 1 } });
    var downloader = new Gdk.TextureDownloader (texture);
    downloader.set_format (Gdk.MemoryFormat.R8G8B8A8);
    size_t stride;
    var data = downloader.download_bytes (out stride).get_data ();
    return { data[0] / 255f, data[1] / 255f, data[2] / 255f, data[3] / 255f };
}

private void assert_colour (Gdk.RGBA colour, int red, int green, int blue) {
    assert_cmpint (((int) (colour.red * 255) - red).abs (), CompareOperator.LE, 3);
    assert_cmpint (((int) (colour.green * 255) - green).abs (), CompareOperator.LE, 3);
    assert_cmpint (((int) (colour.blue * 255) - blue).abs (), CompareOperator.LE, 3);
}

private void test_bar_look (Fixture* unused) {
    var f = new Fixture ();
    // Borders, separators and the highlight under the top border
    assert_colour (pixel (f, 0, 12), 200, 200, 200);
    assert_colour (pixel (f, 25, 12), 200, 200, 200);
    assert_colour (pixel (f, 100, 0), 200, 200, 200);
    assert_colour (pixel (f, 100, 1), 252, 252, 252);

    // The focus border follows the system's accent, as Granite sets it
    var accent = new Gtk.CssProvider ();
    Gtk.StyleContext.add_provider_for_display (f.window.get_display (), accent, Gtk.STYLE_PROVIDER_PRIORITY_USER);
    f.bar.start_editing ("");
    accent.load_from_string (":root { --accent-color: #3689e6; }");
    assert_colour (pixel (f, 1, 12), 88, 174, 249);
    accent.load_from_string (":root { --accent-color: #28bca3; }");
    assert_colour (pixel (f, 1, 12), 46, 195, 168);
    Gtk.StyleContext.remove_provider_for_display (f.window.get_display (), accent);
    f.window.destroy ();
}

private void test_bar_editing (Fixture* unused) {
    var f = new Fixture ();
    f.bar.start_editing ();
    spin ();
    assert_true (f.bar.editing);
    assert_false (f.left ().visible);
    assert_false (f.right ().visible);
    // A pixel inside the three parts' outline, its border included
    assert_cmpint ((int) bounds (f.field (), f.bar).size.width, CompareOperator.EQ, f.bar.get_width () - 2);
    int start, end;
    assert_true (f.entry ().get_selection_bounds (out start, out end));
    assert_cmpint (end - start, CompareOperator.EQ, 10);
    assert_null (f.entry ().secondary_icon_name);
    assert_cmpstr (f.take (), CompareOperator.EQ, "started;");

    f.entry ().text = "/tmp";
    // GtkEntry also reports the deletion before the insertion
    assert_true (f.take ().has_suffix ("edited /tmp;"));
    assert_cmpstr (f.entry ().secondary_icon_name, CompareOperator.EQ, "edit-clear-symbolic");
    f.bar.on_icon_press (Gtk.EntryIconPosition.SECONDARY);
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "");
    f.take ();

    // Escape restores, and gives the keyboard back
    assert_true (f.bar.on_key (Gdk.Key.Escape, 0, 0));
    assert_false (f.bar.editing);
    assert_true (f.window.get_focus () == f.other);
    assert_cmpstr (f.take (), CompareOperator.EQ, "ended;");

    f.bar.start_editing ("/x", false);
    assert_cmpint (f.entry ().cursor_position, CompareOperator.EQ, 2);
    f.entry ().activate ();
    assert_false (f.bar.editing);
    assert_cmpstr (f.take (), CompareOperator.EQ, "started;ended;accepted /x;");
    f.bar.stop_editing ();
    assert_cmpstr (f.take (), CompareOperator.EQ, "");

    // The keyboard going elsewhere, and clicks on things that take none
    f.bar.start_editing ();
    f.other.grab_focus ();
    assert_false (f.bar.editing);
    f.bar.start_editing ();
    f.bar.click_elsewhere (f.entry ());
    assert_true (f.bar.editing);
    f.bar.click_elsewhere (f.blank);
    assert_false (f.bar.editing);
    assert_false (f.bar.on_key (Gdk.Key.a, 0, 0));

    // The window keeps the click watch: losing it while the press is handed round would lose the click
    var controllers = f.window.observe_controllers ();
    f.bar.start_editing ();
    uint watched = controllers.get_n_items ();
    f.bar.click_elsewhere (f.blank);
    assert_false (f.bar.editing);
    assert_cmpuint (controllers.get_n_items (), CompareOperator.EQ, watched);
    f.bar.start_editing ();
    assert_cmpuint (controllers.get_n_items (), CompareOperator.EQ, watched);
    f.bar.stop_editing ();
    f.window.destroy ();
}

private void test_bar_click (Fixture* unused) {
    var f = new Fixture ();
    f.bar.click_field (100);
    assert_true (f.bar.editing);
    int start, end;
    assert_true (f.entry ().get_selection_bounds (out start, out end));
    f.bar.click_field (5);
    f.bar.stop_editing ();

    f.bar.select_all_on_click = false;
    f.bar.click_field (0);
    assert_cmpint (f.entry ().cursor_position, CompareOperator.EQ, 0);
    f.bar.stop_editing ();
    f.bar.click_field (400);
    assert_cmpint (f.entry ().cursor_position, CompareOperator.EQ, 10);
    f.window.destroy ();
}

private void test_bar_suggestions (Fixture* unused) {
    var f = new Fixture ();
    f.bar.show_suggestions ();
    assert_false (f.bar.suggestions.visible);
    f.bar.suggestions.child = new Gtk.Label ("row");
    f.bar.start_editing ();
    assert_false (f.bar.on_key (Gdk.Key.Down, 0, 0));
    f.entry ().text = "do";
    f.bar.show_suggestions ();
    spin ();
    assert_true (f.bar.suggestions.visible);
    assert_cmpint (f.bar.suggestions.child.width_request, CompareOperator.EQ, f.bar.get_width () - 2);
    f.window.set_default_size (600, 300);
    spin (300);
    assert_cmpint (f.bar.suggestions.child.width_request, CompareOperator.EQ,
                   Marble.NavigationBar.width_for (f.bar.get_width ()) - 2);
    f.take ();
    assert_true (f.bar.on_key (Gdk.Key.Down, 0, 0));
    assert_true (f.bar.on_key (Gdk.Key.Up, 0, 0));
    assert_cmpstr (f.take (), CompareOperator.EQ, "move 1;move -1;");

    // The first Escape closes and restores, the second leaves
    f.bar.on_key (Gdk.Key.Escape, 0, 0);
    assert_true (f.bar.editing);
    assert_false (f.bar.suggestions.visible);
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "/home/user");
    f.bar.on_key (Gdk.Key.Escape, 0, 0);
    assert_false (f.bar.editing);

    f.bar.start_search ();
    assert_true (f.bar.searching);
    assert_cmpstr (f.bar.entry_icon_name, CompareOperator.EQ, "system-search-symbolic");
    assert_cmpstr (f.entry ().placeholder_text, CompareOperator.EQ, "Search");
    f.bar.show_suggestions ();
    f.bar.hide_suggestions ();
    f.bar.show_suggestions ();
    // A search closes with its results
    f.bar.on_key (Gdk.Key.Escape, 0, 0);
    assert_false (f.bar.editing);
    assert_false (f.bar.searching);
    f.bar.entry_icon_name = null;
    f.window.destroy ();
}

private void test_bar_completion (Fixture* unused) {
    var f = new Fixture ();
    var ghost = child (f.bar, 1);
    f.bar.start_editing ("/ho", false);
    assert_false (f.bar.on_key (Gdk.Key.Tab, 0, 0));
    f.bar.completion = "me/";
    spin ();
    assert_true (ghost.visible);
    assert_cmpstr (f.bar.completion, CompareOperator.EQ, "me/");
    // After the text, not at the start
    assert_cmpint ((int) bounds (ghost, f.bar).origin.x, CompareOperator.GT, 15);
    assert_true (f.bar.on_key (Gdk.Key.Tab, 0, 0));
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "/home/");
    assert_null (f.bar.completion);
    f.bar.completion = "user";
    f.entry ().set_position (1);
    assert_false (ghost.visible);
    f.window.destroy ();
}

private void test_bar_go_and_header (Fixture* unused) {
    var f = new Fixture ();
    f.bar.keep_buttons_while_editing = true;
    f.bar.start_editing ();
    spin ();
    assert_true (f.left ().visible);
    assert_cmpstr (f.right ().icon_name, CompareOperator.EQ, "go-jump-symbolic");
    f.take ();
    f.right ().clicked ();
    assert_cmpstr (f.take (), CompareOperator.EQ, "ended;accepted /home/user;");
    f.window.destroy ();

    var bar = new Marble.NavigationBar ();
    var header = new Gtk.HeaderBar () { title_widget = bar };
    var window = new Gtk.Window () { titlebar = header };
    window.set_default_size (900, 200);
    window.present ();
    spin ();
    assert_true (header.has_css_class ("navigation-header"));
    assert_cmpint (header.get_height (), CompareOperator.GE, 40);
    assert_cmpint (header.get_height (), CompareOperator.LE, 41);
    assert_cmpint ((int) bounds (bar, header).origin.y, CompareOperator.EQ, 6);
    assert_cmpint (bar.get_height (), CompareOperator.EQ, 27);
    // Ctrl+L
    bar.address = "abc";
    var shortcuts = bar.observe_controllers ();
    for (uint i = 0; i < shortcuts.get_n_items (); i++) {
        var controller = shortcuts.get_item (i) as Gtk.ShortcutController;
        if (controller != null) {
            var shortcut = (Gtk.Shortcut) controller.get_item (0);
            shortcut.action.activate (0, bar, null);
        }
    }
    assert_true (bar.editing);
    window.destroy ();
}

private void test_bar_flat (Fixture* unused) {
    var manager = Adw.StyleManager.get_default ();
    var f = new Fixture ();
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    f.bar.flat = true;
    spin ();
    assert_cmpint (f.bar.get_height (), CompareOperator.EQ, 32);
    // One colour from top to bottom, but for the lines inside the borders
    assert_colour (pixel (f, 100, 0), 200, 200, 200);
    assert_colour (pixel (f, 100, 1), 251, 251, 251);
    for (int y = 2; y < 30; y += 13) {
        assert_colour (pixel (f, 100, y), 250, 250, 250);
    }
    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
    spin ();
    assert_colour (pixel (f, 100, 0), 36, 36, 36);
    assert_colour (pixel (f, 100, 1), 63, 63, 63);
    for (int y = 2; y < 30; y += 13) {
        assert_colour (pixel (f, 100, y), 51, 51, 51);
    }
    assert_colour (pixel (f, 100, 30), 59, 59, 59);
    f.bar.flat = false;
    spin ();
    assert_false (f.bar.has_css_class ("nav-flat"));
    assert_cmpint (f.bar.get_height (), CompareOperator.EQ, 27);
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    f.window.destroy ();

    // All the room, without easing, and suggestions that outlive the text
    var wide = new Marble.NavigationBar () { flat = true };
    wide.suggestions.child = new Gtk.Label ("row");
    var window = new Gtk.Window () { child = wide, default_width = 700 };
    window.present ();
    spin ();
    assert_cmpint ((int) bounds (wide.get_first_child (), wide).size.width, CompareOperator.EQ, wide.get_width ());
    wide.start_editing ("abc");
    ((Gtk.Editable) wide.text_field).text = "abcd";
    wide.stop_editing ();
    wide.start_editing ("abcd");
    assert_cmpstr (((Gtk.Entry) wide.text_field.get_parent ()).secondary_icon_name, CompareOperator.EQ,
                   "edit-clear-symbolic");
    wide.show_suggestions ();
    spin ();
    int edits = 0;
    wide.text_edited.connect (() => edits++);
    wide.on_icon_press (Gtk.EntryIconPosition.SECONDARY);
    assert_cmpint (edits, CompareOperator.EQ, 0);
    assert_cmpstr (wide.text, CompareOperator.EQ, "");
    assert_true (wide.suggestions.visible);
    window.destroy ();
}

private void test_bar_left_widget (Fixture* unused) {
    var f = new Fixture ();
    var mine = new Gtk.Button.from_icon_name ("open-menu-symbolic");
    var own = f.left ();
    f.bar.left_widget = mine;
    spin ();
    assert_true (mine.has_css_class ("nav-part"));
    assert_cmpint ((int) bounds (mine, f.bar).origin.x, CompareOperator.EQ, 0);
    assert_false (own.visible);
    f.bar.start_editing ();
    assert_false (mine.visible);
    f.bar.stop_editing ();
    assert_true (mine.visible);
    var menu = new Gtk.MenuButton () { popover = new Gtk.Popover () };
    f.bar.left_widget = menu;
    spin ();
    assert_null (mine.get_parent ());
    assert_false (mine.has_css_class ("nav-part"));
    assert_cmpint ((int) bounds (menu, f.bar).size.width, CompareOperator.EQ, 26);
    f.bar.left_widget = null;
    assert_true (own.visible);
    f.window.destroy ();
}

private void on_test_action () {
}

private void test_bar_action_button (Fixture* unused) {
    var f = new Fixture ();
    var group = new SimpleActionGroup ();
    var action = new SimpleAction ("reload", null);
    action.activate.connect (on_test_action);
    group.add_action (action);
    f.window.insert_action_group ("test", group);
    action.set_enabled (false);
    f.bar.action_button.action_name = "test.reload";
    f.bar.can_refresh = true;
    f.bar.loading = true;
    spin ();
    assert_false (f.bar.action_button.sensitive);
    action.set_enabled (true);
    f.bar.loading = false;
    f.bar.can_refresh = false;
    assert_true (f.bar.action_button.sensitive);
    f.take ();
    f.bar.action_button.clicked ();
    assert_cmpstr (f.take (), CompareOperator.EQ, "");
    f.window.destroy ();
}

private bool on_return (Marble.NavigationBar bar, Gdk.ModifierType modifiers) {
    return Gdk.ModifierType.CONTROL_MASK in modifiers;
}

private void test_bar_field (Fixture* unused) {
    var f = new Fixture ();
    f.bar.return_pressed.connect (on_return);
    f.bar.start_editing ("abcdef", false);
    spin ();
    var text = f.bar.text_field;
    assert_true (f.window.get_focus () == text);
    text.input_hints = Gtk.InputHints.NO_SPELLCHECK;
    text.extra_menu = new Menu ();
    text.insert_text ("g", 1, ref (new int[] { 6 })[0]);
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "abcdefg");
    text.delete_text (6, 7);
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "abcdef");

    // While an input method composes the keys are left to it
    text.preedit_changed ("x");
    assert_true (f.bar.composing);
    assert_false (f.bar.on_key (Gdk.Key.Escape, 0, 0));
    assert_true (f.bar.editing);
    text.preedit_changed ("");
    assert_false (f.bar.composing);

    assert_true (f.bar.on_key (Gdk.Key.Return, 0, Gdk.ModifierType.CONTROL_MASK));
    assert_true (f.bar.editing);
    assert_false (f.bar.on_key (Gdk.Key.Return, 0, 0));

    text.select_region (1, 3);
    int caret = text.cursor_position;
    f.bar.stop_editing ();
    f.bar.resume_editing ();
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "abcdef");
    int start, end;
    assert_true (text.get_selection_bounds (out start, out end));
    assert_cmpint (start, CompareOperator.EQ, 1);
    assert_cmpint (end, CompareOperator.EQ, 3);
    assert_cmpint (text.cursor_position, CompareOperator.EQ, caret);
    // Already editing: nothing changes
    f.bar.text = "xy";
    f.bar.resume_editing ();
    assert_cmpstr (f.bar.text, CompareOperator.EQ, "xy");
    f.window.destroy ();

    var fresh = new Fixture ();
    fresh.bar.resume_editing ();
    assert_cmpstr (fresh.bar.text, CompareOperator.EQ, "/home/user");
    fresh.window.destroy ();
}

private void test_bar_line (Fixture* unused) {
    var f = new Fixture ();
    var trough = child (f.bar, 3);
    var fill = child (f.bar, 4);
    f.bar.progress_line = true;
    f.bar.progress = 0.5;
    spin ();
    assert_false (child (f.bar, 2).visible);
    var rect = bounds (fill, f.bar);
    assert_cmpint ((int) rect.origin.y, CompareOperator.EQ, f.bar.get_height () - 2);
    assert_cmpint ((int) rect.size.height, CompareOperator.EQ, 2);
    assert_cmpint ((int) rect.size.width, CompareOperator.EQ, f.bar.get_width () / 2);
    assert_cmpint ((int) bounds (trough, f.bar).size.width, CompareOperator.EQ, f.bar.get_width ());
    f.bar.set_direction (Gtk.TextDirection.RTL);
    spin ();
    rect = bounds (fill, f.bar);
    assert_cmpint ((int) (rect.origin.x + rect.size.width), CompareOperator.EQ, f.bar.get_width ());
    f.bar.progress_line = false;
    spin ();
    assert_true (child (f.bar, 2).visible);
    assert_true (fill.has_css_class ("nav-fill"));
    f.window.destroy ();
}

private void test_bar_content_button (Fixture* unused) {
    var f = new Fixture ();
    var manager = Adw.StyleManager.get_default ();
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    var button = new Gtk.Button.with_label ("address");
    f.bar.content = button;
    spin ();
    assert_true (button.grab_focus ());
    assert_colour (button.get_color (), 51, 51, 51);
    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
    spin ();
    assert_colour (button.get_color (), 255, 255, 255);
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    f.window.destroy ();
}

private void test_bar_adwaita_header (Fixture* unused) {
    var bar = new Marble.NavigationBar ();
    var header = new Adw.HeaderBar () { title_widget = bar };
    var start = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { width_request = 250 };
    var blank = new Gtk.Label ("page");
    header.pack_start (start);
    var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
    box.append (header);
    box.append (blank);
    var window = new Gtk.Window () { child = box, decorated = false };
    window.set_default_size (900, 200);
    window.present ();
    spin ();
    assert_cmpint (header.centering_policy, CompareOperator.EQ, Adw.CenteringPolicy.STRICT);
    var rect = bounds (bar, header);
    var centre = rect.origin.x + rect.size.width / 2;
    assert_cmpint ((int) Math.fabs (centre - header.get_width () / 2.0), CompareOperator.LE, 1);
    assert_cmpfloat (rect.origin.x, CompareOperator.GE, 250);

    bar.start_editing ();
    spin ();
    bar.click_elsewhere (start);
    assert_false (bar.editing);
    bar.keep_editing_on_header_click = true;
    bar.start_editing ();
    bar.click_elsewhere (start);
    bar.click_elsewhere (header);
    assert_true (bar.editing);
    bar.click_elsewhere (blank);
    assert_false (bar.editing);

    bar.fill_header = true;
    assert_cmpint (header.centering_policy, CompareOperator.EQ, Adw.CenteringPolicy.LOOSE);
    window.destroy ();
}

private void drop_fixture (out WeakRef bar, out WeakRef crumbs) {
    var f = new Fixture ();
    f.bar.left_popover = new Gtk.Popover ();
    f.bar.suggestions.child = new Gtk.Label ("row");
    f.bar.start_editing ();
    f.bar.show_suggestions ();
    f.window.child = null;
    bar = WeakRef (f.bar);
    crumbs = WeakRef (f.crumbs);
    f.window.destroy ();
}

private void test_disposal (Fixture* unused) {
    WeakRef bar, crumbs;
    drop_fixture (out bar, out crumbs);
    spin ();
    assert_null (bar.get ());
    assert_null (crumbs.get ());
}

// A window closed while the address is being edited, with the bar still in it, as quitting does
private void drop_editing_fixture (out WeakRef bar, out WeakRef window) {
    var f = new Fixture ();
    f.bar.start_editing ();
    spin ();
    bar = WeakRef (f.bar);
    window = WeakRef (f.window);
    f.window.destroy ();
}

private void test_disposal_editing (Fixture* unused) {
    WeakRef bar, window;
    drop_editing_fixture (out bar, out window);
    spin ();
    assert_null (window.get ());
    assert_null (bar.get ());
}

private void tear_down (Fixture* fixture) {
}

private void add (string name, TestFixtureFunc test) {
    TestSuite.get_root ().add (new TestCase (name, set_up, test, tear_down));
}

public int main (string[] args) {
    Test.init (ref args);
    if (!Gtk.init_check ()) {
        return 77;
    }
    // Granite warns where there is no settings portal, as on the private test bus
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Adw.init ();
    Granite.init ();
    // The tests switch between light and dark through libadwaita, which only its own theme follows. Some versions of
    // Granite pick another one as they start
    Gtk.Settings.get_default ().gtk_theme_name = "Adwaita-empty";
    Gtk.Settings.get_default ().gtk_enable_animations = false;
    Gtk.Settings.get_default ().gtk_font_name = "Inter 9";

    add ("crumbs-geometry", (TestFixtureFunc) test_crumb_geometry);
    add ("crumbs-shrinking", (TestFixtureFunc) test_crumb_shrinking);
    add ("crumbs-input", (TestFixtureFunc) test_crumb_input);
    add ("crumbs-animation", (TestFixtureFunc) test_crumb_animation);
    add ("bar-widths", (TestFixtureFunc) test_widths);
    add ("bar-crumbs-only", (TestFixtureFunc) test_bar_crumbs_only);
    add ("bar-flat", (TestFixtureFunc) test_bar_flat);
    add ("bar-left-widget", (TestFixtureFunc) test_bar_left_widget);
    add ("bar-toggle", (TestFixtureFunc) test_bar_toggle);
    add ("bar-header-height", (TestFixtureFunc) test_bar_header_height);
    add ("crumbs-keys", (TestFixtureFunc) test_crumb_keys);
    add ("bar-action-button", (TestFixtureFunc) test_bar_action_button);
    add ("bar-field", (TestFixtureFunc) test_bar_field);
    add ("bar-line", (TestFixtureFunc) test_bar_line);
    add ("bar-content-button", (TestFixtureFunc) test_bar_content_button);
    add ("bar-adwaita-header", (TestFixtureFunc) test_bar_adwaita_header);
    add ("header-widths", (TestFixtureFunc) test_header_widths);
    add ("header-bar", (TestFixtureFunc) test_header_bar);
    add ("fill-header", (TestFixtureFunc) test_fill_header);
    add ("bar-night", (TestFixtureFunc) test_bar_night);
    add ("bar-rest", (TestFixtureFunc) test_bar_rest);
    add ("bar-look", (TestFixtureFunc) test_bar_look);
    add ("bar-progress", (TestFixtureFunc) test_bar_progress);
    add ("bar-editing", (TestFixtureFunc) test_bar_editing);
    add ("bar-click", (TestFixtureFunc) test_bar_click);
    add ("bar-suggestions", (TestFixtureFunc) test_bar_suggestions);
    add ("bar-completion", (TestFixtureFunc) test_bar_completion);
    add ("bar-go-and-header", (TestFixtureFunc) test_bar_go_and_header);
    add ("bar-disposal", (TestFixtureFunc) test_disposal);
    add ("bar-disposal-editing", (TestFixtureFunc) test_disposal_editing);
    return Test.run ();
}
