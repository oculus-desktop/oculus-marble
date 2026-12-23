/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// The "Ask" panel every Oculus app uses for AI help: a question box, the answer as it arrives, and a suggestion the
// person accepts or rejects. The model never changes anything itself: the app listens for accepted () and decides
// what accepting means (replace the selection, insert a formula, add notes), through its own undo.
//
// What the model sees is only the question and the text the app puts in context_text, which the app sets from the
// selection or the part the person chose to share. It is sent when the person clicks Ask, never earlier.
public class AskPanel : Gtk.Box {
    // Gives the app a moment to read the context (the selection) when the person clicks Ask, so nothing is read early.
    public delegate void ContextDone (string text);
    public delegate void ContextFunc (ContextDone done);

    // How the model should behave in this app ("You rewrite text. Reply with the new text only.")
    public string system_prompt { get; set; default = ""; }
    // The text the question is about (for example the selection). Empty when there is none.
    public string context_text { get; set; default = ""; }
    // Shown in the question box when it is empty
    public string hint { get; set; default = ""; }
    // The label of the button that takes the suggestion ("Replace", "Insert", ...)
    public string accept_label { get; set; default = ""; }

    // When set, it supplies context_text at the moment of each question
    public ContextFunc? context_func { get; set; default = null; }
    // The panel is about a selection: with none, it says so instead of asking
    public bool needs_context { get; set; default = false; }
    // Said when needs_context is set and there is nothing selected
    public string no_context_message { get; set; default = ""; }

    // The person took the suggestion
    public signal void accepted (string text);
    // The person turned it down
    public signal void rejected ();

    private ModelsClient client = new ModelsClient ();
    private ChatModel? model = null;
    private Cancellable? cancel = null;

    private Gtk.Stack stack;
    private Gtk.Entry entry;
    private Gtk.Label model_label;
    private Gtk.FlowBox quick;
    private Gtk.TextView answer;
    private Gtk.Box answer_box;
    private Gtk.Button accept_button;
    private Gtk.Button reject_button;
    private Gtk.Label status;
    private Gtk.Label placeholder_title;
    private Gtk.Label placeholder_text;
    private Gtk.Button placeholder_button;
    private Gtk.ProgressBar install_progress;
    private bool service_missing = false;
    private bool applies = true;
    private string? system_override = null;

    public AskPanel () {
        Object (orientation: Gtk.Orientation.VERTICAL, spacing: 8);
        build ();
        notify["hint"].connect (() => entry.placeholder_text = hint != "" ? hint : _("Ask…"));
        notify["accept-label"].connect (() => accept_button.label = accept_label != "" ? accept_label : _("Use This"));
        entry.placeholder_text = _("Ask…");
        accept_button.label = _("Use This");
        refresh_model.begin ();
    }

    // One-click questions under the box, such as "Shorten" or "Fix grammar". Each label is also the question asked.
    public void set_quick_asks (string[] labels) {
        clear_quick_asks ();
        foreach (var label in labels) add_quick_ask (label, label);
    }

    public void clear_quick_asks () {
        Gtk.Widget? c;
        while ((c = quick.get_first_child ()) != null) quick.remove (c);
        quick.visible = false;
    }

    // One quick question. With applies false the answer is only for reading (an explanation): the panel shows no
    // accept button for it. A different system prompt can go with it.
    public void add_quick_ask (string label, string question, bool applies = true, string? system = null) {
        var b = new Gtk.Button.with_label (label);
        b.add_css_class ("marble-chip");
        b.clicked.connect (() => ask (question, applies, system));
        quick.append (b);
        quick.visible = true;
    }

    // Asks about the current context_text. Apps can call this from a menu item with a ready question.
    public void ask (string question, bool applies = true, string? system = null) {
        entry.text = question;
        this.applies = applies;
        this.system_override = system;
        run.begin (question);
    }

    public void clear () {
        answer.buffer.text = "";
        answer_box.visible = false;
        status.visible = false;
    }

    private static bool styled = false;

    // Colours come from the theme (currentColor with some transparency), so one sheet serves light and dark
    private static void load_style () {
        if (styled) return;
        styled = true;
        var css = new Gtk.CssProvider ();
        css.load_from_string ("""
            .marble-ask { padding: 14px 14px 12px 14px; }
            .marble-ask .marble-title { font-weight: 700; font-size: 1.15em; }
            .marble-ask .marble-model { font-size: 0.85em; opacity: 0.65; }
            .marble-ask entry { min-height: 34px; border-radius: 8px; }
            .marble-ask flowboxchild { padding: 0; }
            .marble-ask button.marble-chip {
                min-height: 0; padding: 4px 12px; border-radius: 999px; border: none; box-shadow: none;
                background: alpha(currentColor, 0.08); font-size: 0.92em;
            }
            .marble-ask button.marble-chip:hover { background: alpha(currentColor, 0.15); }
            .marble-ask button.marble-chip:active { background: alpha(currentColor, 0.22); }
            .marble-ask .marble-answer {
                background: alpha(currentColor, 0.05); border: 1px solid alpha(currentColor, 0.12); border-radius: 10px;
            }
            .marble-ask .marble-answer textview, .marble-ask .marble-answer textview text { background: transparent; }
            .marble-ask .marble-status { opacity: 0.75; }
            .marble-ask .marble-note {
                background: alpha(currentColor, 0.05); border: 1px solid alpha(currentColor, 0.12); border-radius: 10px;
                padding: 14px;
            }
            .marble-ask .marble-note-title { font-weight: 700; }
            .marble-ask .marble-note-text { opacity: 0.8; }
        """);
        Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }

    private void build () {
        load_style ();
        add_css_class ("marble-ask");
        spacing = 12;

        var title = new Gtk.Label (_("Ask")) { xalign = 0 };
        title.add_css_class ("marble-title");
        model_label = new Gtk.Label ("") { xalign = 0, ellipsize = END };
        model_label.add_css_class ("marble-model");
        var heading = new Gtk.Box (VERTICAL, 2);
        heading.append (title);
        heading.append (model_label);

        // The send button lives inside the box, and becomes Stop while an answer is coming
        entry = new Gtk.Entry () { hexpand = true, secondary_icon_name = "go-next-symbolic", secondary_icon_activatable = true };
        entry.activate.connect (submit);
        entry.icon_press.connect ((pos) => submit ());
        entry.changed.connect (update_buttons);

        quick = new Gtk.FlowBox () {
            selection_mode = NONE,
            visible = false,
            max_children_per_line = 4,
            homogeneous = false,
            column_spacing = 6,
            row_spacing = 6
        };

        status = new Gtk.Label ("") { xalign = 0, wrap = true, visible = false };
        status.add_css_class ("marble-status");

        answer = new Gtk.TextView () {
            editable = false,
            cursor_visible = false,
            wrap_mode = WORD_CHAR,
            top_margin = 10,
            bottom_margin = 10,
            left_margin = 12,
            right_margin = 12
        };
        // Grows with the answer up to a limit, then scrolls
        var scroll = new Gtk.ScrolledWindow () {
            child = answer,
            min_content_height = 72,
            max_content_height = 360,
            propagate_natural_height = true,
            hscrollbar_policy = NEVER
        };
        var card = new Gtk.Box (VERTICAL, 0);
        card.add_css_class ("marble-answer");
        card.append (scroll);

        accept_button = new Gtk.Button.with_label ("");
        accept_button.add_css_class (Granite.CssClass.SUGGESTED);
        accept_button.clicked.connect (() => {
            accepted (get_answer ());
            clear ();
        });
        reject_button = new Gtk.Button.with_label (_("Dismiss"));
        reject_button.add_css_class ("flat");
        reject_button.clicked.connect (() => {
            rejected ();
            clear ();
        });
        var decide = new Gtk.Box (HORIZONTAL, 6) { halign = END };
        decide.append (reject_button);
        decide.append (accept_button);
        answer_box = new Gtk.Box (VERTICAL, 10) { visible = false };
        answer_box.append (card);
        answer_box.append (decide);

        var ask_page = new Gtk.Box (VERTICAL, 12);
        ask_page.append (entry);
        ask_page.append (quick);
        ask_page.append (status);
        ask_page.append (answer_box);

        // Nothing to ask yet: a short note and one button, sized for a narrow pane
        placeholder_title = new Gtk.Label ("") { xalign = 0, wrap = true };
        placeholder_title.add_css_class ("marble-note-title");
        placeholder_text = new Gtk.Label ("") { xalign = 0, wrap = true };
        placeholder_text.add_css_class ("marble-note-text");
        placeholder_button = new Gtk.Button.with_label (_("Open AI Settings")) { halign = START, margin_top = 4 };
        placeholder_button.clicked.connect (on_placeholder_button);
        install_progress = new Gtk.ProgressBar () { visible = false, margin_top = 12 };
        var note = new Gtk.Box (VERTICAL, 6);
        note.add_css_class ("marble-note");
        note.append (new Gtk.Image.from_icon_name ("dialog-information-symbolic") { halign = START, pixel_size = 24 });
        note.append (placeholder_title);
        note.append (placeholder_text);
        note.append (placeholder_button);
        var placeholder_box = new Gtk.Box (VERTICAL, 0);
        placeholder_box.append (note);
        placeholder_box.append (install_progress);

        stack = new Gtk.Stack () { vexpand = true, vhomogeneous = false };
        stack.add_named (ask_page, "ask");
        stack.add_named (placeholder_box, "placeholder");
        append (heading);
        append (stack);
        update_buttons ();
    }

    private void submit () {
        if (cancel != null) {
            cancel.cancel ();
        } else {
            ask_typed ();
        }
    }

    private void ask_typed () {
        applies = true;
        system_override = null;
        run.begin (entry.text);
    }

    private string get_answer () {
        Gtk.TextIter start, end;
        answer.buffer.get_bounds (out start, out end);
        return strip_fence (answer.buffer.get_text (start, end, false));
    }

    public static string strip_fence (string text) {
        var t = text.strip ();
        if (t.has_prefix ("```") && t.has_suffix ("```") && t.length > 6) {
            var inner = t.substring (3, t.length - 6);
            var nl = inner.index_of_char ('\n');
            // The first line is the language tag, if any
            if (nl >= 0 && !inner.substring (0, nl).contains (" ")) inner = inner.substring (nl + 1);
            return inner.strip ();
        }
        return t;
    }

    private void update_buttons () {
        var busy = cancel != null;
        entry.secondary_icon_name = busy ? "process-stop-symbolic" : "go-next-symbolic";
        entry.secondary_icon_tooltip_text = busy ? _("Stop") : _("Ask");
        entry.secondary_icon_sensitive = busy || entry.text.strip () != "";
    }

    // Finds the model to ask, and says so when there is none
    private async void refresh_model () {
        try {
            model = yield client.find_chat_model ();
            service_missing = false;
            var device = yield client.loaded_device ();
            model_label.label = device != null
                ? _("%s, %s").printf (model.name, ModelsClient.describe_device (device))
                : _("%s, on this computer").printf (model.name);
            stack.visible_child_name = "ask";
        } catch (ModelsError.NO_MODEL e) {
            model = null;
            service_missing = false;
            placeholder_title.label = _("Get a Model");
            placeholder_text.label = _("Ask runs on a model that lives on this computer. Install one in Settings, AI.");
            stack.visible_child_name = "placeholder";
        } catch (Error e) {
            model = null;
            service_missing = true;
            placeholder_title.label = _("Turn on AI");
            placeholder_text.label = _("The model service is not running. Open Settings, AI to check it.");
            stack.visible_child_name = "placeholder";
        }
    }

    private void on_placeholder_button () {
        try {
            AppInfo.launch_default_for_uri ("settings://system/ai", null);
        } catch (Error e) {
            warning ("Could not open the AI settings: %s", e.message);
        }
        // Come back to look again once they return
        Timeout.add_seconds (3, () => {
            refresh_model.begin ();
            return Source.REMOVE;
        });
    }

    private async void run (string question) {
        var q = question.strip ();
        if (q == "" || cancel != null) return;
        if (model == null) {
            yield refresh_model ();
            if (model == null) return;
        }
        cancel = new Cancellable ();
        update_buttons ();
        if (context_func != null) {
            // The app answers when it has read the context; the Idle keeps the answer from racing the yield
            string got = "";
            SourceFunc resume = run.callback;
            context_func ((t) => {
                got = t;
                Idle.add ((owned) resume);
            });
            yield;
            context_text = got;
        }
        if (needs_context && context_text.strip () == "") {
            status.label = no_context_message != "" ? no_context_message : _("Select something first.");
            status.visible = true;
            answer_box.visible = false;
            cancel = null;
            update_buttons ();
            return;
        }
        answer.buffer.text = "";
        answer_box.visible = true;
        accept_button.sensitive = false;
        accept_button.visible = applies;
        reject_button.label = applies ? _("Dismiss") : _("Done");
        status.label = _("Thinking…");
        status.visible = true;

        var prompt = context_text != "" ? "%s\n\n---\n%s".printf (q, context_text) : q;
        try {
            var text = yield client.ask (model, system_override ?? system_prompt, prompt, (piece) => {
                status.visible = false;
                Gtk.TextIter end;
                answer.buffer.get_end_iter (out end);
                answer.buffer.insert (ref end, piece, -1);
            }, cancel);
            status.visible = false;
            // Models sometimes wrap the whole answer in a code fence; the app wants the text
            accept_button.sensitive = text.strip () != "";
            if (text.strip () == "") {
                status.label = _("The model gave no answer.");
                status.visible = true;
            }
        } catch (IOError.CANCELLED e) {
            status.label = _("Stopped.");
            status.visible = true;
            accept_button.sensitive = get_answer ().strip () != "";
        } catch (ModelsError.UNAVAILABLE e) {
            answer_box.visible = false;
            yield refresh_model ();
        } catch (Error e) {
            answer_box.visible = false;
            status.label = e.message;
            status.visible = true;
        }
        cancel = null;
        update_buttons ();
    }
}

}
