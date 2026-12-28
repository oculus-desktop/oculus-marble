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

// Every symbolic icon either Granite ships a drawing of, so a redrawn one shows up by name
Gtk.Widget icons () {
    var grid = new Gtk.Grid () { row_spacing = 6, column_spacing = 12 };
    string[] names = {
        "list-add", "list-remove", "open-menu", "pan-down", "pan-up", "pan-start", "pan-end", "window-close",
        "window-maximize", "window-restore", "view-more", "view-more-horizontal", "view-conceal", "view-reveal",
        "view-grid", "view-list", "view-column", "value-increase", "value-decrease", "document-edit", "object-select",
        "selection-mode", "dialog-error", "dialog-information", "dialog-password", "dialog-question", "dialog-warning",
        "process-completed", "process-error", "adw-external-link", "adw-expander-arrow", "adw-entry-apply",
        "list-drag-handle", "view-sidebar-start", "view-sidebar-end", "check-active", "check-checked", "pager-checked",
        "eye-not-looking", "eye-open-negative-filled", "appointment", "office-calendar"
    };
    for (var i = 0; i < names.length; i++) {
        var image = new Gtk.Image.from_icon_name (names[i] + "-symbolic");
        grid.attach (image, (i % 4) * 2, i / 4);
        grid.attach (new Gtk.Label (names[i]) { xalign = 0 }, (i % 4) * 2 + 1, i / 4);
    }
    return grid;
}

Gtk.Widget menus () {
    var box = column ();
    box.append (new Gtk.MenuButton () { label = "Menu button", halign = Gtk.Align.START });
    box.append (new Gtk.MenuButton () { halign = Gtk.Align.START });
    box.append (new Gtk.DropDown.from_strings ({ "Drop down" }) { halign = Gtk.Align.START });
    box.append (new Gtk.Expander ("Expander"));
    box.append (new Gtk.SearchEntry () { text = "search" });
    box.append (new Gtk.PasswordEntry () { text = "secret", show_peek_icon = true });
    box.append (new Gtk.SpinButton.with_range (0, 10, 1));
    box.append (new Gtk.CheckButton.with_label ("Checked") { active = true });
    return box;
}

Gtk.Window header_bar () {
    var bar = new Gtk.HeaderBar ();
    bar.pack_end (new Gtk.Button.from_icon_name ("open-menu-symbolic"));
    bar.pack_start (new Gtk.Button.from_icon_name ("list-add-symbolic"));
    return new Gtk.Window () { titlebar = bar, title = "Header bar", child = new Gtk.Label ("") { height_request = 40 }, default_width = 420 };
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
    // the theme, fonts and icons are the desktop's: desktop.py

    Case[] cases = {
        { "header-label", header_label }, { "list-item", list_item }, { "tool-box", tool_box }, { "toast", toast },
        { "overlay-bar", overlay_bar }, { "placeholder", placeholder }, { "entries", entries },
        { "switches", switches }, { "labels", labels },
        { "icons", icons }, { "menus", menus }
    };
    foreach (var c in cases) {
        var window = new Gtk.Window () { child = c.make (), default_width = 420 };
        // no window buttons: they are the stylesheet's, not Granite's
        window.titlebar = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { visible = false };
        shoot (window, Path.build_filename (args[1], c.name + ".png"));
    }
    shoot (header_bar (), Path.build_filename (args[1], "header-bar.png"));
    shoot (message_dialog (), Path.build_filename (args[1], "message-dialog.png"));
    return 0;
}
