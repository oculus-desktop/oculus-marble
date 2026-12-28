/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/**
 * The text field for renaming in place: one line (the list and column views) or wrapped and centred (the icon view).
 * It starts with the stem of the name selected. Return and leaving the field commit, Escape cancels.
 */
public class EditableLabel : Gtk.Widget {
    public signal void committed (string text);
    public signal void cancelled ();

    public bool wrapped { get; construct; }

    private Gtk.Entry? entry;
    private Gtk.TextView? view;
    private Gtk.Widget child;
    private bool done = false;
    private uint leaving = 0;

    public string text {
        owned get {
            return entry != null ? entry.text : view.buffer.text;
        }
    }

    class construct {
        set_css_name ("editablelabel");
    }

    private const string CSS = """
        editablelabel entry {
            min-height: 0; min-width: 0; margin: 0; padding: 0 5px;
        }
        /* Where the name was, not at the top of the field */
        editablelabel entry > text { padding-top: 6px; }
        editablelabel.wrapped {
            border: 1px solid var(--border-color, @borders);
            background-color: var(--bg-level-1, @base_color);
        }
        editablelabel.wrapped textview, editablelabel.wrapped textview > text {
            background: none; color: var(--fg-color, @text_color);
        }
    """;

    static construct {
        var display = Gdk.Display.get_default ();
        if (display != null) {
            var css = new Gtk.CssProvider ();
            css.load_from_string (CSS);
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
    }

    public EditableLabel (string name, bool wrapped = false) {
        Object (wrapped: wrapped);
        if (entry != null) {
            entry.text = name;
        } else {
            view.buffer.text = name;
        }
    }

    construct {
        layout_manager = new Gtk.BinLayout ();
        if (wrapped) {
            add_css_class ("wrapped");
            view = new Gtk.TextView () {
                wrap_mode = Gtk.WrapMode.WORD_CHAR,
                justification = Gtk.Justification.CENTER,
                accepts_tab = false,
                left_margin = 0,
                right_margin = 0
            };
            child = new Gtk.ScrolledWindow () {
                hscrollbar_policy = Gtk.PolicyType.NEVER,
                child = view
            };
        } else {
            entry = new Gtk.Entry ();
            child = entry;
        }
        child.set_parent (this);

        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);
        add_controller (keys);
        var focus = new Gtk.EventControllerFocus ();
        focus.leave.connect (on_focus_left);
        add_controller (focus);
    }

    public override void dispose () {
        done = true;
        if (leaving != 0) {
            Source.remove (leaving);
            leaving = 0;
        }
        if (child != null) {
            child.unparent ();
            child = null;
        }
        base.dispose ();
    }

    /** How many characters of a name are selected to begin with: all of it but the extension, for a file */
    public static int stem_length (string name, bool folder) {
        var dot = folder ? -1 : name.last_index_of_char ('.');
        if (dot <= 0) {
            return name.char_count ();
        }
        var stem = name.substring (0, dot);
        // "a.tar.gz" is "a"
        if (stem.has_suffix (".tar") && stem.length > 4) {
            stem = stem.substring (0, stem.length - 4);
        }
        return stem.char_count ();
    }

    /** Takes the keyboard and selects the stem */
    public void start (bool folder) {
        var length = stem_length (text, folder);
        if (entry != null) {
            entry.grab_focus ();
            entry.select_region (0, length);
        } else {
            view.grab_focus ();
            Gtk.TextIter start, end;
            view.buffer.get_start_iter (out start);
            view.buffer.get_iter_at_offset (out end, length);
            view.buffer.select_range (end, start);
        }
    }

    public void commit () {
        if (!done) {
            done = true;
            // The handler may well take this widget away
            ref ();
            committed (text);
            unref ();
        }
    }

    // GTK is still walking up from the field here: a handler that took it away now would cut that walk short
    private void on_focus_left () {
        if (!done && leaving == 0) {
            leaving = Idle.add_full (Priority.HIGH, () => {
                leaving = 0;
                commit ();
                return Source.REMOVE;
            });
        }
    }

    public void cancel () {
        if (!done) {
            done = true;
            ref ();
            cancelled ();
            unref ();
        }
    }

    private bool on_key (uint keyval, uint keycode, Gdk.ModifierType modifiers) {
        switch (keyval) {
            case Gdk.Key.Return:
            case Gdk.Key.KP_Enter:
                commit ();
                return true;
            case Gdk.Key.Escape:
                cancel ();
                return true;
            default:
                return false;
        }
    }
}

}
