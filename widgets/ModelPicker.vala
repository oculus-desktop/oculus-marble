/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// A row of the list. It carries its model so that the click handler can be a method: a lambda that used the model would hold
// the switcher, which holds the row.
internal class ModelRow : Gtk.Button {
    public ChatModel model;
}

// The model switcher: a flat button that names the model in use and opens a list of the models the person can pick,
// grouped by where they run ("On this computer", then each paired computer, then each cloud provider). A footer link opens
// AI Settings. The list comes from ModelsClient.list_models (); the app policy (ModelPrefs) greys out models that leave
// the computer when the person told this app never to use them.
//
//     picker.set_models (models, current, prefs);
//     picker.picked.connect ((model) => ...);
public class ModelPicker : Gtk.Box {
    // The person picked a model from the list (not emitted for the model that is already in use)
    public signal void picked (ChatModel model);

    private Gtk.MenuButton button;
    private Gtk.Label name_label;
    private Gtk.Popover pop;
    private Gtk.Box list;
    private ChatModel? current = null;
    private ModelPrefs? prefs = null;

    public ModelPicker () {
        Object (orientation: Gtk.Orientation.HORIZONTAL, spacing: 0);
        build ();
    }

    private static void css (Gtk.Widget widget, string name) {
#if GTK4
        widget.add_css_class (name);
#else
        widget.get_style_context ().add_class (name);
#endif
    }

    private static void put (Gtk.Box box, Gtk.Widget widget, bool fill = false) {
#if GTK4
        widget.hexpand = fill;
        box.append (widget);
#else
        box.pack_start (widget, fill, fill, 0);
#endif
    }

    private static Gtk.Image icon (string name) {
#if GTK4
        return new Gtk.Image.from_icon_name (name);
#else
        return new Gtk.Image.from_icon_name (name, Gtk.IconSize.MENU);
#endif
    }

    private static void clear (Gtk.Box box) {
#if GTK4
        Gtk.Widget? c;
        while ((c = box.get_first_child ()) != null) box.remove (c);
#else
        foreach (var c in box.get_children ()) box.remove (c);
#endif
    }

    // Who a group of models belongs to, for its heading
    public static string group_title (string origin) {
        if (origin == "local") return _("On this computer");
        if (origin.has_prefix ("paired:")) return _("On %s").printf (origin.substring (7));
        if (origin.has_prefix ("cloud:")) return provider_name (origin.substring (6));
        return origin;
    }

    public static string provider_name (string provider) {
        switch (provider) {
            case "anthropic": return _("Claude");
            case "google": return _("Gemini");
            case "openai": return _("GPT");
            case "xai": return _("Grok");
            default: return provider;
        }
    }

    // Short tags next to a model: where it runs, and what to know before trusting it
    public static string[] tags (ChatModel model) {
        string[] result = {};
        switch (model.device) {
            case "npu": result += _("NPU"); break;
            case "gpu": result += _("GPU"); break;
            case "gpu-offload": result += _("GPU"); break;
            case "cpu": result += _("CPU"); break;
            default: break;
        }
        if (model.small) result += _("Small");
        if (model.is_cloud) result += _("Cloud");
        return result;
    }

    // The label on the button itself
    public static string describe (ChatModel model) {
        var text = model.name;
        if (model.is_local && model.device != "") {
            text = _("%s, %s").printf (model.name, ModelsClient.describe_device (model.device));
        } else if (model.is_cloud) {
            text = _("%s, in the cloud").printf (model.name);
        } else if (!model.is_local) {
            text = _("%s, %s").printf (model.name, group_title (model.origin).down ());
        }
        return model.small ? _("%s (small model)").printf (text) : text;
    }

    // The list itself, for tests that look at it
    public Gtk.Popover list_popover {
        get { return pop; }
    }

    public void open () {
#if !GTK4
        pop.show_all ();
#endif
        pop.popup ();
    }

    private void build () {
        button = new Gtk.MenuButton ();
        css (button, "flat");
        css (button, "marble-switcher");
#if GTK4
        button.has_frame = false;
#else
        button.relief = Gtk.ReliefStyle.NONE;
#endif
        button.tooltip_text = _("Choose the model");
        put (this, button);
        name_label = new Gtk.Label ("") { xalign = 0, ellipsize = Pango.EllipsizeMode.END };
        css (name_label, "marble-model");
        var caret = icon ("pan-down-symbolic");
        var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 4);
        put (row, name_label, true);
        put (row, caret);
#if GTK4
        button.child = row;
        pop = new Gtk.Popover ();
#else
        button.add (row);
        pop = new Gtk.Popover (button);
#endif
        list = new Gtk.Box (Gtk.Orientation.VERTICAL, 2) { margin_top = 8, margin_bottom = 8, margin_start = 8, margin_end = 8 };
#if GTK4
        pop.child = list;
#else
        pop.add (list);
#endif
        button.popover = pop;
    }

    // The list to show and the model in use; `prefs` (optional) says which models this app may not use
    public void set_models (GenericArray<ChatModel> models, ChatModel? current, ModelPrefs? prefs = null) {
        this.current = current;
        this.prefs = prefs;
        name_label.label = current != null ? describe (current) : _("No model");
        clear (list);

        // Groups in the order they were first seen, which the service gives as this computer, paired computers, then clouds
        var origins = new GenericArray<string> ();
        foreach (var m in models.data) {
            bool seen = false;
            foreach (var o in origins.data) {
                if (o == m.origin) seen = true;
            }
            if (!seen) origins.add (m.origin);
        }
        foreach (var origin in origins.data) {
            var heading = new Gtk.Label (group_title (origin).up ()) { xalign = 0, margin_top = 6, margin_start = 6 };
            css (heading, "dim-label");
            css (heading, "marble-group");
            put (list, heading);
            foreach (var m in models.data) {
                if (m.origin == origin) put (list, make_row (m));
            }
        }

        var settings = new Gtk.Button.with_label (_("AI Settings…")) { halign = Gtk.Align.START, margin_top = 6 };
        css (settings, "flat");
        settings.clicked.connect (() => {
            pop.popdown ();
            try {
                AppInfo.launch_default_for_uri ("settings://system/ai", null);
            } catch (Error e) {
                warning ("Could not open AI Settings: %s", e.message);
            }
        });
        put (list, settings);
#if !GTK4
        list.show_all ();
#endif
    }

    private Gtk.Widget make_row (ChatModel model) {
        var line = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        var check = icon (current != null && current.id == model.id && current.origin == model.origin
            ? "object-select-symbolic" : "");
        check.pixel_size = 16;
        put (line, check);
        var label = new Gtk.Label (model.name) { xalign = 0, ellipsize = Pango.EllipsizeMode.END };
        put (line, label, true);
        foreach (var tag in tags (model)) {
            var t = new Gtk.Label (tag);
            css (t, "marble-tag");
            css (t, "dim-label");
            put (line, t);
        }
        var button = new ModelRow () { model = model };
        css (button, "flat");
#if GTK4
        button.child = line;
#else
        button.add (line);
#endif
        if (prefs != null && !prefs.allows (model)) {
            button.sensitive = false;
            button.tooltip_text = _("This app is set not to use models that leave this computer.");
        } else if (model.small) {
            button.tooltip_text = _("A small model. It can be wrong, and text inside what it reads can mislead it.");
        }
        button.clicked.connect (row_clicked);
        return button;
    }

    private void row_clicked (Gtk.Button button) {
        var model = ((ModelRow) button).model;
        pop.popdown ();
        if (current == null || current.id != model.id || current.origin != model.origin) {
            picked (model);
        }
    }
}

}
