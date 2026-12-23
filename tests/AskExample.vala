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
            hint = "Ask about the selection…",
            accept_label = "Replace Selection"
        };
        panel.accepted.connect ((text) => print ("accepted: %s\n", text));
        window.child = panel;
        window.present ();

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

int main (string[] args) {
    return new ExampleApp ().run (args);
}
