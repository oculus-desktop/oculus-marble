/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Shows `child` in a window and reports whether the window became see-through
bool glass_with (Gtk.Widget child) {
    var window = new Gtk.Window () { child = child, default_width = 400, default_height = 300 };
    window.present ();
    var context = MainContext.default ();
    while (context.iteration (false)) {}
    var glass = window.has_css_class ("glass");
    window.destroy ();
    return glass;
}

void test_page_and_sidebar_classes () {
    var page = new Marble.FlatPage ();
    assert_true (page.has_css_class ("background"));
    assert_true (page.has_css_class ("glass-pane"));
    assert_true (page.orientation == Gtk.Orientation.VERTICAL);

    var sidebar = new Marble.FlatSidebar ();
    assert_true (sidebar.has_css_class ("sidebar"));
    assert_true (sidebar.has_css_class ("glass-pane"));
    assert_false (sidebar.has_css_class ("background"));
}

void test_a_page_or_a_layout_fills_its_window () {
    assert_true (glass_with (new Marble.FlatPage ()));
    assert_true (glass_with (new Marble.FlatLayout ()));

    var overlay = new Gtk.Overlay () { child = new Marble.FlatPage () };
    assert_true (glass_with (overlay));
}

void test_three_panes () {
    var folders = new Gtk.Box (VERTICAL, 0);
    var list = new Gtk.Box (VERTICAL, 0);
    var message = new Gtk.Box (VERTICAL, 0);
    Marble.Flat.sidebar (folders);
    Marble.Flat.page (list);
    Marble.Flat.page (message);
    var inner = new Gtk.Paned (HORIZONTAL) { start_child = list, end_child = message };
    assert_true (glass_with (new Gtk.Paned (HORIZONTAL) { start_child = folders, end_child = inner }));
}

void test_an_unpainted_part_keeps_the_window_solid () {
    var box = new Gtk.Box (VERTICAL, 0);
    var bar = new Gtk.Label ("A bar of its own");
    box.append (bar);
    box.append (new Marble.FlatPage ());
    assert_false (glass_with (box));

    assert_false (glass_with (new Gtk.Paned (HORIZONTAL) {
        start_child = new Gtk.Label ("Unmarked"), end_child = new Marble.FlatPage ()
    }));
}

void test_a_hidden_or_solid_sibling_is_no_gap () {
    var box = new Gtk.Box (VERTICAL, 0);
    box.append (new Gtk.Label ("Hidden") { visible = false });
    var solid = new Gtk.Label ("Solid");
    solid.add_css_class ("background");
    box.append (solid);
    box.append (new Gtk.Separator (HORIZONTAL));
    box.append (new Marble.FlatPage ());
    assert_true (glass_with (box));
}

int main (string[] args) {
    Gtk.test_init (ref args);
    Test.add_func ("/flat/classes", test_page_and_sidebar_classes);
    Test.add_func ("/flat/fills", test_a_page_or_a_layout_fills_its_window);
    Test.add_func ("/flat/three-panes", test_three_panes);
    Test.add_func ("/flat/unpainted", test_an_unpainted_part_keeps_the_window_solid);
    Test.add_func ("/flat/no-gap", test_a_hidden_or_solid_sibling_is_no_gap);
    return Test.run ();
}
