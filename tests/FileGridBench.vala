/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Times Marble.FileGrid with 50,000 items; needs a display

private class Item : GLib.Object, Marble.FileItem {
    public string name;

    public string get_display_name () {
        return name;
    }

    public GLib.Icon get_icon () {
        return new ThemedIcon ("text-x-generic");
    }
}

private const int ITEMS = 50000;

private Gtk.Window window;
private Marble.FileGrid grid;
private int painted = 0;

private void on_painted () {
    painted++;
}

/** Runs the main loop until that many more frames have been drawn */
private void frames (int count) {
    var wanted = painted + count;
    while (painted < wanted) {
        grid.queue_draw ();
        MainContext.default ().iteration (true);
    }
}

public int main () {
    if (!Gtk.init_check ()) {
        return 77;
    }
    var timer = new Timer ();
    var store = new ListStore (typeof (Marble.FileItem));
    var items = new Object[ITEMS];
    for (int i = 0; i < ITEMS; i++) {
        items[i] = new Item () { name = "A file with a number %06d.txt".printf (i) };
    }
    store.splice (0, 0, items);
    print ("model: %.0f ms\n", timer.elapsed () * 1000);

    timer.start ();
    grid = new Marble.FileGrid (new Gtk.MultiSelection (store));
    window = new Gtk.Window () { child = grid, decorated = false };
    window.set_default_size (808, 600);
    window.present ();
    window.get_frame_clock ().after_paint.connect (on_painted);
    frames (1);
    print ("first frame: %.0f ms\n", timer.elapsed () * 1000);
    frames (10);

    // A wheel notch at a time, a frame for each
    double total = 0, worst = 0;
    for (int i = 0; i < 200; i++) {
        timer.start ();
        grid.zoom_level = 1;
        var adjustment = ((Gtk.ScrolledWindow) grid.get_first_child ()).vadjustment;
        adjustment.value += 71;
        frames (1);
        var t = timer.elapsed () * 1000;
        total += t;
        worst = double.max (worst, t);
    }
    print ("scroll, 200 notches: %.1f ms a frame, worst %.1f ms\n", total / 200, worst);

    timer.start ();
    grid.reveal (ITEMS - 1);
    frames (4);
    print ("jump to the last item (4 frames): %.0f ms\n", timer.elapsed () * 1000);

    timer.start ();
    grid.select_all ();
    print ("select all: %.0f ms\n", timer.elapsed () * 1000);
    timer.start ();
    frames (1);
    print ("frame after select all: %.0f ms\n", timer.elapsed () * 1000);
    assert_cmpuint ((uint) grid.model.get_selection ().get_size (), CompareOperator.EQ, ITEMS);

    timer.start ();
    grid.unselect_all ();
    frames (1);
    print ("unselect all and draw: %.0f ms\n", timer.elapsed () * 1000);
    window.destroy ();
    return 0;
}
