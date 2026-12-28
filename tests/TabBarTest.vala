/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// The styled Adw.TabBar: its looks, the side of the close buttons and the room around them. With MARBLE_TEST_GRANITE
// set it runs as a Granite application.

private const string LONG_TITLE = "A page with a title that is far too long to fit in any tab whatever its width";
private const string CLOSE_RIGHT = ":minimize,maximize,close";
private const string CLOSE_LEFT = "close:maximize";

private void wait (uint milliseconds = 300) {
    var loop = new MainLoop ();
    Timeout.add (milliseconds, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

private void find_all (Gtk.Widget widget, string css_name, GenericArray<Gtk.Widget> found) {
    if (widget.get_css_name () == css_name) {
        found.add (widget);
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        find_all (child, css_name, found);
    }
}

/** A tab's own child, by style class or, with none, by CSS name */
private Gtk.Widget part_of (Gtk.Widget tab, string css_name, string? css_class = null) {
    for (var child = tab.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (css_class != null ? child.has_css_class (css_class) : child.get_css_name () == css_name) {
            return child;
        }
    }
    assert_not_reached ();
}

private Graphene.Rect bounds_of (Gtk.Widget widget, Gtk.Widget target) {
    Graphene.Rect bounds;
    assert_true (widget.compute_bounds (target, out bounds));
    return bounds;
}

private class Fixture {
    public Gtk.Window window;
    public Adw.TabView view = new Adw.TabView ();
    public Adw.TabBar bar = new Adw.TabBar ();
    public Gtk.Settings settings = Gtk.Settings.get_default ();
    private string layout;

    public Fixture (Marble.TabStyle style, string decoration_layout = CLOSE_RIGHT) {
        layout = settings.gtk_decoration_layout;
        settings.gtk_decoration_layout = decoration_layout;
        Marble.style_tab_bar (bar, style);
        bar.view = view;
        window = new Gtk.Window () { child = bar, default_width = 700, decorated = false };
        window.present ();
    }

    ~Fixture () {
        window.destroy ();
        settings.gtk_decoration_layout = layout;
    }

    public Adw.TabPage add (string title) {
        var page = view.append (new Gtk.Label (title));
        page.title = title;
        return page;
    }

    /** The tab showing a title */
    public Gtk.Widget tab (string title) {
        var tabs = new GenericArray<Gtk.Widget> ();
        find_all (bar, "tab", tabs);
        foreach (unowned var one in tabs.data) {
            var label = (Gtk.Widget) part_of (one, "widget", "tab-title");
            var labels = new GenericArray<Gtk.Widget> ();
            find_all (label, "label", labels);
            foreach (unowned var text in labels.data) {
                if (((Gtk.Label) text).label == title) {
                    return one;
                }
            }
        }
        assert_not_reached ();
    }

    public void assert_side (bool close_at_end) {
        assert_true (bar.inverted == !close_at_end);
        assert_true (bar.has_css_class ("marble-close-end") == close_at_end);
        assert_true (bar.has_css_class ("marble-close-start") == !close_at_end);
    }

    /** The room left of and right of a tab's close button and title */
    public void assert_room (string title, bool close_at_end) {
        var tab = tab (title);
        var parent = tab.get_parent ();
        var outer = bounds_of (tab, parent);
        var close = bounds_of (part_of (tab, "button", "tab-close-button"), parent);
        var label = bounds_of (part_of (tab, "widget", "tab-title"), parent);
        // A file manager's tabs have a border, a browser's none
        float border = bar.has_css_class ("marble-lined") ? 0 : 1;
        var left = outer.get_x () + border;
        var right = outer.get_x () + outer.get_width () - border;
        var close_left = close.get_x ();
        var close_right = close.get_x () + close.get_width ();

        assert_cmpfloat (close_at_end ? right - close_right : close_left - left, CompareOperator.EQ, 6);
        var far = close_at_end ? label.get_x () - left : right - (label.get_x () + label.get_width ());
        if (title == LONG_TITLE) {
            assert_cmpfloat (far, CompareOperator.EQ, 10);
        } else {
            assert_cmpfloat (far, CompareOperator.GE, 10);
        }
        // With the button at the end, a long title fades out beneath it
        if (!close_at_end) {
            assert_cmpfloat (label.get_x () - close_right, CompareOperator.GE, 10);
        }
    }
}

private void test_style () {
    var manager = Adw.StyleManager.get_default ();
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    var f = new Fixture (Marble.TabStyle.PLAIN);
    assert_true (f.bar.has_css_class ("marble-tabs"));
    assert_false (f.bar.autohide);
    assert_false (f.bar.expand_tabs);
    f.add ("one");
    f.add ("two");
    wait (400);
    var tab = f.tab ("one");
    assert_cmpint (tab.get_height (), CompareOperator.EQ, 30); // and its border
    assert_true (tab.get_parent ().overflow == Gtk.Overflow.VISIBLE);

    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
    assert_true (f.bar.has_css_class ("dark-scheme"));
    manager.color_scheme = Adw.ColorScheme.FORCE_LIGHT;
    assert_false (f.bar.has_css_class ("dark-scheme"));

    var other = new Adw.TabView ();
    f.bar.view = other;
    other.append (new Gtk.Label ("three"));
    wait ();

    Marble.style_tab_bar (f.bar, Marble.TabStyle.LINED);
    assert_true (f.bar.has_css_class ("marble-lined"));
    Marble.style_tab_bar (f.bar);
    assert_false (f.bar.has_css_class ("marble-lined"));
    manager.color_scheme = Adw.ColorScheme.FORCE_DARK;
}

private void test_freed () {
    var bar = new Adw.TabBar ();
    bar.view = new Adw.TabView ();
    Marble.style_tab_bar (bar);
    var window = new Gtk.Window () { child = bar };
    window.present ();
    wait ();
    var freed = false;
    bar.weak_ref (() => freed = true);
    window.destroy ();
    window = null;
    bar = null;
    wait ();
    assert_true (freed);
}

// The line under the header bar, and the one below it
private void test_lines () {
    Adw.StyleManager.get_default ().color_scheme = Adw.ColorScheme.FORCE_DARK;
    var f = new Fixture (Marble.TabStyle.LINED);
    var pinned = f.view.append_pinned (new Gtk.Label ("pinned"));
    pinned.icon = new ThemedIcon ("text-html-symbolic");
    f.add ("one");
    wait ();
    assert_cmpint (f.bar.get_height (), CompareOperator.EQ, 36);
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (f.window).snapshot (snapshot, f.window.get_width (), f.window.get_height ());
    var texture = f.window.get_renderer ().render_texture (snapshot.to_node (), null);
    var downloader = new Gdk.TextureDownloader (texture);
    downloader.set_format (Gdk.MemoryFormat.R8G8B8A8);
    size_t stride;
    var data = downloader.download_bytes (out stride).get_data ();
    assert_cmpint (data[stride * 0 + 4 * 600], CompareOperator.EQ, 0x13);
    assert_cmpint (data[stride * 1 + 4 * 600], CompareOperator.EQ, 0x24);
}

private void test_side (Marble.TabStyle style) {
    var f = new Fixture (style);
    string[] at_end = { ":close", CLOSE_RIGHT, "menu:close" };
    string[] at_start = { "close:", "close,minimize:", CLOSE_LEFT, "close", "" };
    foreach (unowned var layout in at_end) {
        f.settings.gtk_decoration_layout = layout;
        f.assert_side (true);
        // And on a bar styled with the layout already in place
        new Fixture (style, layout).assert_side (true);
    }
    foreach (unowned var layout in at_start) {
        f.settings.gtk_decoration_layout = layout;
        f.assert_side (false);
        new Fixture (style, layout).assert_side (false);
    }
}

private void test_room (Marble.TabStyle style, string layout) {
    var f = new Fixture (style, layout);
    f.view.selected_page = f.add (LONG_TITLE);
    f.add ("Short");
    wait ();
    var at_end = layout == CLOSE_RIGHT;
    f.assert_room (LONG_TITLE, at_end);
    f.assert_room ("Short", at_end);
    // A tab opened later
    f.add ("Later");
    wait ();
    f.assert_room ("Later", at_end);
}

private void test_live_change (Marble.TabStyle style) {
    var f = new Fixture (style);
    f.add (LONG_TITLE);
    wait ();
    foreach (unowned var layout in new string[] { CLOSE_LEFT, CLOSE_RIGHT, CLOSE_LEFT }) {
        f.settings.gtk_decoration_layout = layout;
        wait ();
        var at_end = layout == CLOSE_RIGHT;
        f.assert_side (at_end);
        f.assert_room (LONG_TITLE, at_end);
    }
}

private void test_pinned (Marble.TabStyle style, string layout) {
    var f = new Fixture (style, layout);
    var page = f.view.append_pinned (new Gtk.Label ("pinned"));
    page.title = "pinned";
    page.icon = new ThemedIcon ("text-html-symbolic");
    f.add ("one");
    wait ();
    var tab = f.tab ("pinned");
    var outer = bounds_of (tab, tab.get_parent ());
    var icon = bounds_of (part_of (tab, "image"), tab.get_parent ());
    var off = (icon.get_x () + icon.get_width () / 2) - (outer.get_x () + outer.get_width () / 2);
    // libadwaita gives the icon 4 pixels before and 2 after
    assert_cmpfloat (off.abs (), CompareOperator.LE, 1);
}

public int main (string[] args) {
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.init (ref args);
    Adw.init ();
#if HAVE_GRANITE
    if (Environment.get_variable ("MARBLE_TEST_GRANITE") != null) {
        // Granite warns where there is no settings portal, as on the private test bus
        Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
        Granite.init ();
    }
#endif
    Test.add_func ("/tab-bar/style", test_style);
    Test.add_func ("/tab-bar/freed", test_freed);
    Test.add_func ("/tab-bar/lines", test_lines);
    Test.add_func ("/tab-bar/side/plain", () => test_side (Marble.TabStyle.PLAIN));
    Test.add_func ("/tab-bar/side/lined", () => test_side (Marble.TabStyle.LINED));
    Test.add_func ("/tab-bar/room/plain/close-right", () => test_room (Marble.TabStyle.PLAIN, CLOSE_RIGHT));
    Test.add_func ("/tab-bar/room/plain/close-left", () => test_room (Marble.TabStyle.PLAIN, CLOSE_LEFT));
    Test.add_func ("/tab-bar/room/lined/close-right", () => test_room (Marble.TabStyle.LINED, CLOSE_RIGHT));
    Test.add_func ("/tab-bar/room/lined/close-left", () => test_room (Marble.TabStyle.LINED, CLOSE_LEFT));
    Test.add_func ("/tab-bar/live-change/plain", () => test_live_change (Marble.TabStyle.PLAIN));
    Test.add_func ("/tab-bar/live-change/lined", () => test_live_change (Marble.TabStyle.LINED));
    Test.add_func ("/tab-bar/pinned/plain", () => test_pinned (Marble.TabStyle.PLAIN, CLOSE_RIGHT));
    Test.add_func ("/tab-bar/pinned/lined", () => test_pinned (Marble.TabStyle.LINED, CLOSE_RIGHT));
    Test.add_func ("/tab-bar/pinned/lined-close-left", () => test_pinned (Marble.TabStyle.LINED, CLOSE_LEFT));
    return Test.run ();
}
