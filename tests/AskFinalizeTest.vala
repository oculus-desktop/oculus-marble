// An Ask panel the app takes off screen is freed, with and without tools, and so are the model switcher and the cards inside
// it (Oculus Web puts in a new panel for every page). It needs a display: ask-legacy-test.sh runs this under a headless
// compositor, or skips. meson.build gives the fake service the tool script and only models that can call tools.
int failures = 0;

void check (bool ok, string what) {
    if (!ok) {
        failures++;
        print ("FAIL: %s\n", what);
    }
}

// Says whether an object has been finalized
class Watch {
    public bool gone = false;

    public Watch (Object o) {
        o.weak_ref (finalized);
    }

    private void finalized (Object o) {
        gone = true;
    }
}

Gtk.Widget[] children (Gtk.Widget w) {
    Gtk.Widget[] all = {};
#if GTK4
    for (var c = w.get_first_child (); c != null; c = c.get_next_sibling ()) all += c;
#else
    var container = w as Gtk.Container;
    if (container != null) {
        foreach (var c in container.get_children ()) all += c;
    }
#endif
    return all;
}

// The first widget of a type, or the first button with a label, under (and including) w
Gtk.Widget? find (Gtk.Widget w, Type type, string? label = null) {
    if (w.get_type ().is_a (type) && (label == null || ((Gtk.Button) w).label == label)) return w;
    foreach (var c in children (w)) {
        var f = find (c, type, label);
        if (f != null) return f;
    }
    return null;
}

delegate bool Condition ();

async bool wait_for (Condition condition, uint seconds = 10) {
    uint waited = 0;
    while (!condition () && waited < seconds * 20) {
        Timeout.add (50, () => { wait_for.callback (); return Source.REMOVE; });
        yield;
        waited++;
    }
    return condition ();
}

Gtk.Box holder;

Marble.AskPanel show_panel (string context = "Some text.") {
    var panel = new Marble.AskPanel () { context_text = context };
    panel.set_quick_asks ({ "Shorten", "Fix grammar" });
    panel.add_quick_ask ("Explain", "Explain this.", false, "Explain.", false);
#if GTK4
    holder.append (panel);
#else
    holder.add (panel);
    panel.show ();
#endif
    return panel;
}

// The model list is filled once the service has answered
async void wait_for_models (Marble.AskPanel panel) {
    check (yield wait_for (() => find (panel.model_popover, typeof (Gtk.Button), "AI Settings…") != null), "no model list");
}

Marble.ToolRegistry make_registry () {
    var registry = new Marble.ToolRegistry ();
    registry.provide ("mail.write", new Object ());
    try {
        registry.add (new Marble.FuncTool ("mail.label", "Label a message",
            "{\"type\":\"object\",\"properties\":{\"label\":{\"type\":\"string\"}}}", Marble.ToolTier.ACT, { "mail.write" },
            (ctx, args) => new Marble.ToolResult ("Labelled."), null, (ctx, args, done) => {}));
    } catch (Error e) {
        check (false, "registering the test tool: " + e.message);
    }
    return registry;
}

async void finalized (Watch watch, string what) {
    check (yield wait_for (() => watch.gone, 3), what + " was not finalized");
}

async void discard (owned Marble.AskPanel panel, string what) {
    yield wait_for_models (panel);
    var watch = new Watch (panel);
    var picker = new Watch (find (panel, typeof (Marble.ModelPicker)));
    holder.remove (panel);
    panel = null;
    yield finalized (watch, what);
    yield finalized (picker, what + ": the model switcher");
}

async void test_plain () {
    yield discard (show_panel (), "a panel without tools");
}

async void test_with_tools () {
    // The app keeps its registry
    var kept = make_registry ();
    var panel = show_panel ();
    panel.use_tools (kept, "com.example.Mail");
    yield discard ((owned) panel, "a panel with tools");
}

async void test_own_registry () {
    // A registry for each panel, as Oculus Web does it: nothing of it is left
    Watch registry_watch;
    Watch runner_watch;
    Marble.AskPanel panel = show_panel ();
    {
        var registry = make_registry ();
        panel.use_tools (registry, "com.example.Mail");
        registry_watch = new Watch (registry);
        runner_watch = new Watch (panel.tools);
    }
    yield discard ((owned) panel, "a panel with its own registry");
    yield finalized (runner_watch, "its tool runner");
    yield finalized (registry_watch, "its registry");
}

// The next panel on the same registry answers for the one that went
async void test_takes_over () {
    var registry = make_registry ();
    var old = show_panel ("old text");
    old.use_tools (registry, "com.example.Mail");
    var fresh = show_panel ("new text");
    fresh.use_tools (registry, "com.example.Mail");
    yield discard ((owned) old, "a replaced panel");
    try {
        foreach (var permission in new string[] { "context.read", "selection.read" }) {
            var provider = (Marble.ContextProvider) registry.provider_for (permission);
            var text = permission == "context.read" ? yield provider.read_context () : yield provider.read_selection ();
            check (text == "new text", "%s was answered with '%s'".printf (permission, text));
        }
    } catch (Error e) {
        check (false, "reading after the replacement: " + e.message);
    }
    yield discard ((owned) fresh, "the panel that replaced it");
}

// A panel whose question ran: a card was shown and answered
async void test_after_a_question () {
    var panel = show_panel ();
    panel.use_tools (make_registry (), "com.example.Mail");
    yield wait_for_models (panel);
    panel.ask ("Label this one", false);
    check (yield wait_for (() => find (panel, typeof (Gtk.Button), "Always Allow") != null), "no card asked");
    var card = new Watch (find (panel, typeof (Marble.ToolCard)));
    var no = (Gtk.Button) find (panel, typeof (Gtk.Button), "Don't Allow");
    no.clicked ();
    no = null;
    check (yield wait_for (() => find (panel, typeof (Gtk.Button), "Done") != null
                                 && ((Gtk.Entry) find (panel, typeof (Gtk.Entry))).secondary_icon_name == "go-next-symbolic"),
           "the question did not end");
    yield discard ((owned) panel, "a panel after a question");
    yield finalized (card, "its card");
}

// A card cleared away while it still asks
async void test_cleared_card () {
    var panel = show_panel ();
    panel.use_tools (make_registry (), "com.example.Mail");
    yield wait_for_models (panel);
    panel.ask ("Label this one", false);
    check (yield wait_for (() => find (panel, typeof (Gtk.Button), "Always Allow") != null), "no card asked");
    var card = new Watch (find (panel, typeof (Marble.ToolCard)));
    panel.clear ();
    yield finalized (card, "a card cleared while asking");
    holder.remove (panel);
}

async void run_tests (MainLoop loop) {
    yield test_plain ();
    yield test_with_tools ();
    yield test_own_registry ();
    yield test_takes_over ();
    yield test_after_a_question ();
    yield test_cleared_card ();
    print (failures == 0 ? "ok\n" : "failed\n");
    loop.quit ();
}

int main (string[] args) {
#if GTK4
    Gtk.init ();
#else
    Gtk.init (ref args);
#endif
    holder = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
    var window = new Gtk.Window () { default_width = 400, default_height = 500 };
#if GTK4
    window.child = holder;
    window.present ();
#else
    window.add (holder);
    window.show_all ();
#endif
    var loop = new MainLoop ();
    run_tests.begin (loop);
    Timeout.add_seconds (60, () => { print ("FAIL: timed out\n"); failures++; loop.quit (); return Source.REMOVE; });
    loop.run ();
    return failures == 0 ? 0 : 1;
}
