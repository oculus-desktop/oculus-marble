// Every Granite widget our software uses, one per window, saved as a PNG. Built once against granite-7 and once
// against granite-9 (compare.sh); the two sets must match pixel for pixel, apart from differences that were approved.

delegate Gtk.Widget Make ();

struct Case {
    string name;
    unowned Make make;
}

Gtk.Box column () {
    return new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
        margin_top = 12, margin_bottom = 12, margin_start = 12, margin_end = 12
    };
}

Gtk.Widget header_label () {
    var box = column ();
    box.append (new Granite.HeaderLabel ("Header label"));
    box.append (new Granite.HeaderLabel ("With secondary text") { secondary_text = "A line that explains the header" });
    return box;
}

Gtk.Widget list_item () {
    var list = new Gtk.ListBox ();
    list.append (new Granite.ListItem () { text = "A list item" });
    list.append (new Granite.ListItem () { text = "With a description", description = "The second line" });
    list.append (new Granite.ListItem () { text = "With a child", child = new Gtk.Switch () });
    var box = column ();
    box.append (list);
    return box;
}

Gtk.Widget tool_box () {
    var bar = new Granite.ToolBox ();
    var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
    row.append (new Gtk.Button.from_icon_name ("list-add-symbolic"));
    row.append (new Gtk.Button.from_icon_name ("list-remove-symbolic"));
    bar.content = row;
    var box = column ();
    box.append (bar);
    return box;
}

Gtk.Widget toast () {
    var toast = new Granite.Toast ("Something happened");
    toast.set_default_action ("Undo");
    var overlay = new Gtk.Overlay () { child = new Gtk.Label (""), height_request = 120 };
    overlay.add_overlay (toast);
    toast.send_notification ();
    return overlay;
}

Gtk.Widget overlay_bar () {
    var overlay = new Gtk.Overlay () { child = new Gtk.Label (""), height_request = 120 };
    new Granite.OverlayBar (overlay) { label = "Loading…", active = false };
    return overlay;
}

Gtk.Widget placeholder () {
    var widget = new Granite.Placeholder ("Nothing here yet") {
        description = "Add something and it shows up in this list",
        icon = new ThemedIcon ("folder")
    };
    widget.append_button (new ThemedIcon ("list-add"), "Add", "Add one now");
    return widget;
}

Gtk.Widget entries () {
    var box = column ();
    box.append (new Granite.ValidatedEntry () { text = "not valid yet" });
    box.append (new Granite.DatePicker () { date = new DateTime.local (2026, 3, 14, 9, 30, 0) });
    box.append (new Granite.TimePicker () { time = new DateTime.local (2026, 3, 14, 9, 30, 0) });
    return box;
}

Gtk.Widget switches () {
    var box = column ();
    box.append (new Granite.SwitchModelButton ("Do not disturb") { description = "Hide notifications", active = true });
    box.append (new Granite.SwitchModelButton ("Plain"));
    box.append (new Granite.ModeSwitch.from_icon_name ("display-brightness-symbolic", "weather-clear-night-symbolic"));
    return box;
}

Gtk.Widget labels () {
    var box = column ();
    box.append (new Granite.BackButton ("Back"));
    box.append (new Granite.AccelLabel ("Copy", "<Control>c"));
    var spaced = new Granite.Box (HORIZONTAL);
    spaced.append (new Gtk.Button.with_label ("One"));
    spaced.append (new Gtk.Button.with_label ("Two"));
    box.append (spaced);
    var text = new Granite.HyperTextView ();
    text.buffer.text = "Read more at https://example.com today";
    box.append (text);
    return box;
}

Gtk.Window message_dialog () {
    var dialog = new Granite.MessageDialog.with_image_from_icon_name (
        "Delete this file?", "It cannot be brought back afterwards.", "dialog-warning", Gtk.ButtonsType.CANCEL
    );
    var delete_button = dialog.add_button ("Delete", Gtk.ResponseType.ACCEPT);
    delete_button.add_css_class ("destructive-action");
    return dialog;
}

void shoot (Gtk.Window window, string path) {
    window.present ();
    var loop = new MainLoop ();
    Timeout.add (700, () => { loop.quit (); return Source.REMOVE; });
    loop.run ();

    int width = window.get_width (), height = window.get_height ();
    var snapshot = new Gtk.Snapshot ();
    new Gtk.WidgetPaintable (window).snapshot (snapshot, width, height);
    var area = Graphene.Rect ().init (0, 0, width, height);
    window.get_native ().get_renderer ().render_texture (snapshot.free_to_node (), area).save_to_png (path);
    window.destroy ();
}

int main (string[] args) {
    Gtk.init ();
    Granite.init ();
    var settings = Gtk.Settings.get_default ();
    settings.gtk_enable_animations = false;
    settings.gtk_cursor_blink = false;
    settings.gtk_icon_theme_name = "elementary";
    settings.gtk_font_name = "Inter 9";

    Case[] cases = {
        { "header-label", header_label }, { "list-item", list_item }, { "tool-box", tool_box }, { "toast", toast },
        { "overlay-bar", overlay_bar }, { "placeholder", placeholder }, { "entries", entries },
        { "switches", switches }, { "labels", labels }
    };
    foreach (var c in cases) {
        var window = new Gtk.Window () { child = c.make (), default_width = 420 };
        // no window buttons: they are the stylesheet's, not Granite's
        window.titlebar = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { visible = false };
        shoot (window, Path.build_filename (args[1], c.name + ".png"));
    }
    shoot (message_dialog (), Path.build_filename (args[1], "message-dialog.png"));
    return 0;
}
