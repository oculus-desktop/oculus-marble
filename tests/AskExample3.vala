// The GTK 3 build of the Ask panel in a window, for checking it off-screen: ASK_SHOT=<file>[,<seconds>[,<question>]] saves
// the window and quits.
Gtk.Button? find_button (Gtk.Widget w, string label) {
    var b = w as Gtk.Button;
    if (b != null && b.label == label) return b;
    var c = w as Gtk.Container;
    if (c != null) {
        foreach (var child in c.get_children ()) {
            var found = find_button (child, label);
            if (found != null) return found;
        }
    }
    return null;
}

int main (string[] args) {
    Gtk.init (ref args);
    var window = new Gtk.Window () { title = "Ask", default_width = 340, default_height = 560 };
    var panel = new Marble.AskPanel () {
        system_prompt = "You rewrite text. Reply with the new text only.",
        context_text = "The meeting is on the third of May at noon.",
        hint = "Ask about the selection…"
    };
    panel.set_quick_asks ({ "Shorten", "Fix grammar", "More formal" });

    var registry = new Marble.ToolRegistry ();
    try {
        var replace = new Marble.FuncTool ("document.replace_selection", "Replace the selection", "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"}},\"required\":[\"text\"]}",
            Marble.ToolTier.DRAFT, { "document.write" }, (ctx, args) => {
                var r = new Marble.ToolResult ("Ready.");
                r.preview = args.get_string_member ("text");
                return r;
            }, (ctx, args, prepared) => print ("applied: %s\n", args.get_string_member ("text")), null,
            (args) => "Replace the selection");
        replace.accept_label = "Replace Selection";
        registry.add (replace);
        var style = new Marble.FuncTool ("document.apply_style", "Apply a style", "{\"type\":\"object\",\"properties\":{\"style\":{\"type\":\"string\"}}}",
            Marble.ToolTier.ACT, { "document.write" }, (ctx, args) => new Marble.ToolResult ("Applied."),
            null, (ctx, args, done) => print ("undone\n"), (args) => "Apply the style %s".printf (args.get_string_member ("style")));
        registry.add (style);
        var read = new Marble.FuncTool ("selection.read", "Read the selection", "{\"type\":\"object\",\"properties\":{}}",
            Marble.ToolTier.READ, { "selection.read" }, (ctx, args) => new Marble.ToolResult ("The meeting is on the third of May at noon."),
            null, null, (args) => "Read the selection");
        registry.add (read);
        registry.add_pack (new Marble.SettingsPack ());
        var example_settings = new ExampleSettings ();
        registry.provide ("settings.read", example_settings);
        registry.provide ("settings.write", example_settings);
    } catch (Error e) {
        warning ("%s", e.message);
    }
    panel.use_tools (registry, "com.oculusdesktop.MarbleExample", "document.replace_selection");
    window.add (panel);
    window.show_all ();
    window.destroy.connect (Gtk.main_quit);

    // ASK_WHERE=<label>: says where the button with that label is in the window, and where the pointer is when it moves, so
    // a real pointer click (send-keys.py move/click) can be aimed at it
    var where = Environment.get_variable ("ASK_WHERE");
    if (where != null) {
        int lx = -1, ly = -1;
        Timeout.add (250, () => {
            int x, y;
            var seat = window.get_display ().get_default_seat ();
            window.get_window ().get_device_position (seat.get_pointer (), out x, out y, null);
            if (x != lx || y != ly) print ("pointer: %d %d\n", x, y);
            lx = x;
            ly = y;
            return true;
        });
        Timeout.add (500, () => {
            var b = find_button (window, where);
            if (b != null) {
                int x, y;
                b.translate_coordinates (window, b.get_allocated_width () / 2, b.get_allocated_height () / 2, out x, out y);
                print ("button: %d %d\n", x, y);
            }
            return b == null;
        });
    }

    var shot = Environment.get_variable ("ASK_SHOT");
    if (shot != null) {
        var parts = shot.split (",", 3);
        if (parts.length > 2) Timeout.add (800, () => { panel.ask (parts[2], Environment.get_variable ("ASK_NOAPPLY") == null); return Source.REMOVE; });
        var part = Environment.get_variable ("ASK_PART");
        Marble.ConsentSheet? sheet = null;
        if (part == "list") {
            Timeout.add (1200, () => { panel.show_model_list (); return Source.REMOVE; });
        } else if (part == "consent") {
            Timeout.add (1200, () => {
                var cloud = new Marble.ChatModel ("claude:model", "Claude", "chat") { origin = "cloud:anthropic", provider = "anthropic" };
                sheet = new Marble.ConsentSheet (window, cloud, "Ask Example", { "Your question", "The text you chose: 43 characters" });
                sheet.present ();
                return Source.REMOVE;
            });
        }
        Timeout.add_seconds (parts.length > 1 ? (uint) int.parse (parts[1]) : 4, () => {
            Gtk.Widget target = window;
            if (part == "list") target = panel.model_popover;
            if (part == "consent" && sheet != null) target = sheet.window;
            var w = target.get_allocated_width ();
            var h = target.get_allocated_height ();
            var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, w, h);
            var cr = new Cairo.Context (surface);
            target.draw (cr);
            surface.write_to_png (parts[0]);
            print ("saved %s\n", parts[0]);
            Gtk.main_quit ();
            return Source.REMOVE;
        });
    }
    Gtk.main ();
    return 0;
}
