// A window with the Ask panel, for checking it off-screen: ASK_SHOT=<file>[,<seconds>[,<question>]] saves the window and quits.
public class ExampleApp : Gtk.Application {
    public ExampleApp () {
        Object (application_id: "com.oculusdesktop.MarbleExample", flags: ApplicationFlags.DEFAULT_FLAGS);
    }

    protected override void activate () {
        Granite.init ();
        if (Environment.get_variable ("ASK_DARK") != null) {
            Gtk.Settings.get_default ().gtk_application_prefer_dark_theme = true;
        }
        var window = new Gtk.ApplicationWindow (this) { title = "Ask", default_width = 340, default_height = 560 };
        var panel = new Marble.AskPanel () {
            system_prompt = "You rewrite text. Reply with the new text only.",
            context_text = "The meeting is on the third of May at noon.",
            hint = "Ask about the selection…"
        };
        panel.hint = "Ask about the selection…";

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
        } catch (Error e) {
            warning ("%s", e.message);
        }
        panel.use_tools (registry, "com.oculusdesktop.MarbleExample", "document.replace_selection");
        window.child = panel;
        window.present ();

        // ASK_FORGE=1: after a few seconds a script presses every Accept and Allow button of the cards by calling clicked (). Nothing
        // may happen: only a real click or key press counts (the test looks for "applied" in the output)
        if (Environment.get_variable ("ASK_FORGE") != null) {
            Timeout.add_seconds (6, () => {
                press_all (window);
                return Source.REMOVE;
            });
        }

        var shot = Environment.get_variable ("ASK_SHOT");
        if (shot != null) {
            var parts = shot.split (",", 3);
            if (parts.length > 2) Timeout.add (800, () => { panel.ask (parts[2]); return Source.REMOVE; });
            Timeout.add_seconds (parts.length > 1 ? (uint) int.parse (parts[1]) : 4, () => {
                var paintable = new Gtk.WidgetPaintable (window);
                var snapshot = new Gtk.Snapshot ();
                paintable.snapshot (snapshot, window.get_width (), window.get_height ());
                window.get_native ().get_renderer ().render_texture (snapshot.free_to_node (), null).save_to_png (parts[0]);
                print ("saved %s\n", parts[0]);
                quit ();
                return Source.REMOVE;
            });
        }
    }
}

void press_all (Gtk.Widget widget) {
    var button = widget as Gtk.Button;
    if (button != null && (button.label == "Replace Selection" || button.label == "Allow")) {
        print ("forging a click on %s\n", button.label);
        button.clicked ();
    }
    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        press_all (child);
    }
}

int main (string[] args) {
    return new ExampleApp ().run (args);
}
