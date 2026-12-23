// The old suggest-and-accept flow of the Ask panel (accepted, rejected, accept_label) is deprecated but still works for apps
// that have not moved to tools. It needs a display: ask-legacy-test.sh runs this under a headless compositor, or skips.
int failures = 0;

void check (bool ok, string what) {
    if (!ok) {
        failures++;
        print ("FAIL: %s\n", what);
    }
}

Gtk.Button? find_button (Gtk.Widget w, string label) {
    var b = w as Gtk.Button;
    if (b != null && b.label == label) return b;
#if GTK4
    for (var c = w.get_first_child (); c != null; c = c.get_next_sibling ()) {
        var f = find_button (c, label);
        if (f != null) return f;
    }
#else
    var box = w as Gtk.Container;
    if (box != null) {
        foreach (var c in box.get_children ()) {
            var f = find_button (c, label);
            if (f != null) return f;
        }
    }
#endif
    return null;
}

delegate bool Condition ();

async void wait_for (Condition condition, uint seconds = 10) {
    uint waited = 0;
    while (!condition () && waited < seconds * 20) {
        Timeout.add (50, () => { wait_for.callback (); return Source.REMOVE; });
        yield;
        waited++;
    }
}

async void run_test (MainLoop loop) {
    var panel = new Marble.AskPanel () { context_text = "Some selected text.", accept_label = "Replace" };
    var window = new Gtk.Window () { default_width = 400, default_height = 500 };
#if GTK4
    window.child = panel;
    window.present ();
#else
    window.add (panel);
    window.show_all ();
#endif
    string? taken = null;
    int turned_down = 0;
    panel.accepted.connect ((t) => taken = t);
    panel.rejected.connect (() => turned_down++);

    // The word-only model's answer is taken with the app's own label
    panel.ask ("Shorten");
    yield wait_for (() => { var b = find_button (panel, "Replace"); return b != null && b.visible && b.sensitive && b.get_mapped (); });
    var take = find_button (panel, "Replace");
    check (take != null && take.visible && take.sensitive, "the accept button with the app's label is not there");
    if (take != null) take.clicked ();
    check (taken != null && taken.contains ("echo:"), "accepted () did not carry the answer: %s".printf (taken ?? "(nothing)"));
    var done = find_button (panel, "Done");
    check (done == null || !done.visible || taken != null, "the Done button replaced the accept flow");

    // Dismiss
    panel.ask ("Fix grammar");
    yield wait_for (() => { var b = find_button (panel, "Replace"); return b != null && b.visible && b.sensitive && b.get_mapped (); });
    var no = find_button (panel, "Dismiss");
    check (no != null && no.visible, "the Dismiss button is not there");
    if (no != null) no.clicked ();
    check (turned_down == 1, "rejected () was not emitted");

    // An explanation (applies false) has nothing to take: Done only
    panel.ask ("Explain", false);
    yield wait_for (() => { var b = find_button (panel, "Done"); return b != null && b.visible && b.get_mapped (); });
    var take2 = find_button (panel, "Replace");
    check (take2 == null || !take2.visible, "an explanation offered an accept button");

    print (failures == 0 ? "ok\n" : "failed\n");
    loop.quit ();
}

int main (string[] args) {
#if GTK4
    Gtk.init ();
#else
    Gtk.init (ref args);
#endif
    var loop = new MainLoop ();
    run_test.begin (loop);
    Timeout.add_seconds (30, () => { print ("FAIL: timed out\n"); failures++; loop.quit (); return Source.REMOVE; });
    loop.run ();
    return failures == 0 ? 0 : 1;
}
