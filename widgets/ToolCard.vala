/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What the person sees for one call a model made: what it reads, suggests or wants to do, and the buttons that decide. Allow
// and Accept only count when they come from a real click or key press (the card tells HumanGate; a script calling clicked ()
// gets nothing). Everything a model causes shows up as one of these.
public class ToolCard : Gtk.Box {
    public PendingCall call { get; construct; }
    public HumanGate gate { get; construct; }
    public ToolSettings settings { get; construct; }
    public string app_id { get; construct; }

    // The newest real press inside the card, from the input controllers below
    private int64 last_input = 0;
    private Gtk.Label headline;
    private Gtk.Label note;
    private Gtk.Label flag_label;
    // A tool with its own card (a setting: what it is now and what it will be)
    private Gtk.Label change_label;
    private Gtk.TextView preview;
    private Gtk.Box preview_box;
    private Gtk.Box buttons;
    private Gtk.Spinner spinner;

    public ToolCard (PendingCall call, HumanGate gate, ToolSettings settings, string app_id) {
        Object (orientation: Gtk.Orientation.VERTICAL, spacing: 6, call: call, gate: gate, settings: settings, app_id: app_id);
        AskPanel.css (this, "marble-card");
        AskPanel.css (this, "marble-card-" + call.tool.tier.to_string ());

        headline = new Gtk.Label ("") { xalign = 0, wrap = true };
        AskPanel.css (headline, "marble-card-title");
        spinner = new Gtk.Spinner ();
        var head = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        AskPanel.put (head, spinner);
        AskPanel.put (head, headline);

        note = new Gtk.Label ("") { xalign = 0, wrap = true };
        AskPanel.css (note, "marble-card-note");

        flag_label = new Gtk.Label ("") { xalign = 0, wrap = true };
        AskPanel.css (flag_label, "marble-card-warning");

        change_label = new Gtk.Label ("") { xalign = 0, wrap = true, selectable = false };
        AskPanel.css (change_label, "marble-card-change");

        preview = new Gtk.TextView () {
            editable = false, cursor_visible = false, wrap_mode = Gtk.WrapMode.WORD_CHAR,
            top_margin = 8, bottom_margin = 8, left_margin = 10, right_margin = 10
        };
        preview_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        AskPanel.css (preview_box, "marble-answer");
        AskPanel.put (preview_box, AskPanel.make_scroller (preview));

        buttons = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) { halign = Gtk.Align.END };

        AskPanel.put (this, head);
        AskPanel.put (this, note);
        AskPanel.put (this, flag_label);
        AskPanel.put (this, change_label);
        AskPanel.put (this, preview_box);
        AskPanel.put (this, buttons);
        if (call.tool.card_style != "") AskPanel.css (this, "marble-card-" + call.tool.card_style);
#if !GTK4
        show_all ();
        change_label.no_show_all = true;
        note.no_show_all = true;
        flag_label.no_show_all = true;
        preview_box.no_show_all = true;
        spinner.no_show_all = true;
#endif
        watch_input (this);
        call.changed.connect (refresh);
        refresh ();
    }

    // Marks the moments a person really pressed something in the card. A button reacts only just after one.
    private void watch_input (Gtk.Widget widget) {
#if GTK4
        var click = new Gtk.GestureClick () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        click.pressed.connect (() => last_input = get_monotonic_time ());
        click.released.connect (() => last_input = get_monotonic_time ());
        widget.add_controller (click);
        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (() => {
            last_input = get_monotonic_time ();
            return false;
        });
        widget.add_controller (keys);
#else
        widget.add_events (Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.BUTTON_RELEASE_MASK | Gdk.EventMask.KEY_PRESS_MASK);
        widget.button_press_event.connect ((e) => {
            if (e.send_event == 0) last_input = get_monotonic_time ();
            return false;
        });
        widget.button_release_event.connect ((e) => {
            if (e.send_event == 0) last_input = get_monotonic_time ();
            return false;
        });
        widget.key_press_event.connect ((e) => {
            if (e.send_event == 0) last_input = get_monotonic_time ();
            return false;
        });
#endif
    }

    private bool pressed_by_person () {
        return get_monotonic_time () - last_input < 600 * 1000;
    }

    private Gtk.Button add_button (string label, string? style) {
        var b = new Gtk.Button.with_label (label);
        if (style != null) AskPanel.css (b, style);
        AskPanel.put_button (buttons, b);
#if !GTK4
        // A button takes its own press and stops it, so the card never sees it: watch the button too
        watch_input (b);
#endif
        return b;
    }

    // A click that counts: the button is pressed by a person just now, and the ticket belongs to this call
    private void on_person (owned Func<Ticket> action) {
        if (!pressed_by_person ()) return;
        action (gate.grant (call.id));
    }

    private void clear_buttons () {
        AskPanel.remove_all (buttons);
    }

    private void refresh () {
        clear_buttons ();
        var tool = call.tool;
        headline.label = call.title;
        spinner.visible = false;
        spinner.stop ();
        string text = "";
        switch (call.state) {
            case CallState.ASKING:
                text = _("Wants to do this. Nothing happens until you allow it.");
                break;
            case CallState.RUNNING:
                spinner.visible = true;
                spinner.start ();
                break;
            case CallState.PREPARED:
                text = _("A suggestion. Nothing has changed yet.");
                break;
            case CallState.DONE:
                text = call.detail != "" && tool.tier != ToolTier.DRAFT ? call.detail : (tool.tier == ToolTier.READ ? "" : _("Done."));
                break;
            case CallState.DENIED:
            case CallState.FAILED:
                text = call.reason;
                break;
            case CallState.DISMISSED:
                text = _("Dismissed.");
                break;
            case CallState.UNDONE:
                text = _("Undone.");
                break;
        }
        // Where outside text came from, and anything new in the call, so the person can judge it
        if (call.state == CallState.ASKING || call.state == CallState.PREPARED) {
            if (call.sources.length > 0) {
                text += (text != "" ? "\n" : "") + _("This follows text from: %s.").printf (string.joinv (", ", call.sources));
            }
        }
        note.label = text;
        note.visible = text != "";
        // A name or address the person did not type and that is not in what they are looking at: said apart and plainly
        var new_values = "";
        if (call.flagged.length > 0 && (call.state == CallState.ASKING || call.state == CallState.PREPARED)) {
            new_values = _("Check this: %s is new. It is not in what you asked or in what is on your screen.").printf (string.joinv (", ", call.flagged));
        }
        flag_label.label = new_values;
        flag_label.visible = new_values != "";

        // A card of its own shows what will change instead of a text box
        var own_card = tool.card_style != "" && call.state == CallState.ASKING && call.detail != "";
        change_label.label = own_card ? call.detail : "";
        change_label.visible = own_card;
        var showing_preview = call.state == CallState.PREPARED || (call.state == CallState.DONE && tool.tier == ToolTier.DRAFT)
            || (call.state == CallState.ASKING && !own_card);
        preview_box.visible = showing_preview && call.detail != "";
        if (preview_box.visible) preview.buffer.text = call.detail;

        if (call.state == CallState.ASKING) {
            var allow = add_button (_("Allow"), "suggested-action");
            allow.clicked.connect (() => on_person ((t) => allow_with (t)));
            if (call.offer_always_allow) {
                var always = add_button (_("Always Allow"), "flat");
                always.clicked.connect (() => on_person ((t) => {
                    foreach (var p in call.tool.permissions) settings.set_choice (app_id, p, Choice.ALLOW);
                    allow_with (t);
                }));
            }
            var no = add_button (_("Don't Allow"), "flat");
            no.clicked.connect (() => call.reject ());
        } else if (call.state == CallState.PREPARED) {
            var yes = add_button (tool.accept_label != "" ? tool.accept_label : _("Accept"), "suggested-action");
            yes.clicked.connect (() => on_person ((t) => allow_with (t)));
            var no = add_button (_("Dismiss"), "flat");
            no.clicked.connect (() => call.reject ());
        } else if (call.state == CallState.DONE && tool.undoable && tool.tier == ToolTier.ACT) {
            var undo = add_button (_("Undo"), "flat");
            undo.clicked.connect (() => on_person ((t) => {
                call.undo.begin ((o, r) => {
                    try {
                        call.undo.end (r);
                    } catch (Error e) {
                        warning ("Undo: %s", e.message);
                    }
                });
            }));
        }
        buttons.visible = buttons_have_children ();
    }

    private bool buttons_have_children () {
#if GTK4
        return buttons.get_first_child () != null;
#else
        return buttons.get_children ().length () > 0;
#endif
    }

    private void allow_with (Ticket ticket) {
        call.accept.begin (ticket, (o, r) => {
            try {
                call.accept.end (r);
            } catch (Error e) {
                warning ("Accept: %s", e.message);
            }
        });
    }
}

}
