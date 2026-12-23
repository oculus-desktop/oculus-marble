// The GTK 3 build of the Ask panel in a window, for checking it off-screen: ASK_SHOT=<file>[,<seconds>[,<question>]] saves
// the window and quits.
int main (string[] args) {
    Gtk.init (ref args);
    var window = new Gtk.Window () { title = "Ask", default_width = 340, default_height = 560 };
    var panel = new Marble.AskPanel () {
        system_prompt = "You rewrite text. Reply with the new text only.",
        context_text = "The meeting is on the third of May at noon.",
        hint = "Ask about the selection…",
        accept_label = "Replace Selection"
    };
    panel.set_quick_asks ({ "Shorten", "Fix grammar", "More formal" });
    panel.accepted.connect ((text) => print ("accepted: %s\n", text));
    window.add (panel);
    window.show_all ();
    window.destroy.connect (Gtk.main_quit);

    var shot = Environment.get_variable ("ASK_SHOT");
    if (shot != null) {
        var parts = shot.split (",", 3);
        if (parts.length > 2) Timeout.add (800, () => { panel.ask (parts[2]); return Source.REMOVE; });
        Timeout.add_seconds (parts.length > 1 ? (uint) int.parse (parts[1]) : 4, () => {
            var w = window.get_allocated_width ();
            var h = window.get_allocated_height ();
            var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, w, h);
            var cr = new Cairo.Context (surface);
            window.draw (cr);
            surface.write_to_png (parts[0]);
            print ("saved %s\n", parts[0]);
            Gtk.main_quit ();
            return Source.REMOVE;
        });
    }
    Gtk.main ();
    return 0;
}
