/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Times Marble.FileList and Marble.FileColumns with 50,000 items; needs a display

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

private int painted = 0;

private void on_painted () {
    painted++;
}

private GLib.ListModel? no_children (Marble.FileItem item) {
    return null;
}

private string size_of (Marble.FileItem item) {
    return "%d bytes".printf (((Item) item).name.length);
}

/** Runs the main loop until that many more frames have been drawn */
private void frames (Gtk.Widget widget, int count) {
    var wanted = painted + count;
    while (painted < wanted) {
        widget.queue_draw ();
        MainContext.default ().iteration (true);
    }
}

private void run (string title, ListStore store) {
    var timer = new Timer ();
    Marble.FileView view;
    Marble.FileList? list = null;
    if (title == "list") {
        list = new Marble.FileList (store, no_children);
        list.add_column ("Size", size_of, null, true, 58);
        view = list;
    } else {
        view = new Marble.FileColumns (store, no_children);
    }
    var window = new Gtk.Window () { child = view, decorated = false };
    window.set_default_size (808, 600);
    window.present ();
    window.get_frame_clock ().after_paint.connect (on_painted);
    frames (view, 1);
    print ("%s: first frame, sorting included: %.0f ms\n", title, timer.elapsed () * 1000);
    frames (view, 10);

    var rows = list != null ? (Marble.FileRows) list : ((Marble.FileColumns) view).columns[0];
    double total = 0, worst = 0;
    for (int i = 0; i < 200; i++) {
        timer.start ();
        rows.scrolled.vadjustment.value += 71;
        frames (view, 1);
        var t = timer.elapsed () * 1000;
        total += t;
        worst = double.max (worst, t);
    }
    print ("%s: scroll, 200 notches: %.1f ms a frame, worst %.1f ms\n", title, total / 200, worst);

    timer.start ();
    rows.reveal (ITEMS - 1);
    frames (view, 4);
    print ("%s: jump to the last item (4 frames): %.0f ms\n", title, timer.elapsed () * 1000);

    timer.start ();
    view.select_all ();
    frames (view, 1);
    print ("%s: select all and draw: %.0f ms\n", title, timer.elapsed () * 1000);
    assert_cmpuint ((uint) rows.model.get_selection ().get_size (), CompareOperator.EQ, ITEMS);
    timer.start ();
    view.unselect_all ();
    frames (view, 1);
    print ("%s: unselect all and draw: %.0f ms\n", title, timer.elapsed () * 1000);

    if (list != null) {
        timer.start ();
        list.sort_by (null, Gtk.SortType.DESCENDING);
        frames (view, 1);
        print ("list: reverse the sort: %.0f ms\n", timer.elapsed () * 1000);
    }
    window.destroy ();
}

public int main () {
    if (!Gtk.init_check ()) {
        return 77;
    }
    var store = new ListStore (typeof (Marble.FileItem));
    var items = new Object[ITEMS];
    for (int i = 0; i < ITEMS; i++) {
        // Not already in order
        items[i] = new Item () { name = "A file with a number %06d.txt".printf ((i * 7919) % ITEMS) };
    }
    store.splice (0, 0, items);
    run ("list", store);
    run ("columns", store);
    return 0;
}
