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
    // How the model should behave in this app ("You rewrite text. Reply with the new text only.")
    public string system_prompt { get; set; default = ""; }
    // The text the question is about (for example the selection). Empty when there is none.
    public string context_text { get; set; default = ""; }
    // Shown in the question box when it is empty
    public string hint { get; set; default = ""; }
    // The label of the button that takes the suggestion ("Replace", "Insert", ...)
    public string accept_label { get; set; default = ""; }

    // The person took the suggestion
    public signal void accepted (string text);
    // The person turned it down
    public signal void rejected ();

    private ModelsClient client = new ModelsClient ();
    private ChatModel? model = null;
    private Cancellable? cancel = null;

    private Gtk.Stack stack;
    private Gtk.Entry entry;
    private Gtk.Button ask_button;
    private Gtk.Button stop_button;
    private Gtk.Label model_label;
    private Gtk.TextView answer;
    private Gtk.Box answer_box;
    private Gtk.Button accept_button;
    private Gtk.Button reject_button;
    private Gtk.Label status;
    private Granite.Placeholder placeholder;
    private Gtk.Button placeholder_button;
    private Gtk.ProgressBar install_progress;
    private bool service_missing = false;

    public AskPanel () {
        Object (orientation: Gtk.Orientation.VERTICAL, spacing: 8);
        build ();
        notify["hint"].connect (() => entry.placeholder_text = hint != "" ? hint : _("Ask…"));
        notify["accept-label"].connect (() => accept_button.label = accept_label != "" ? accept_label : _("Use This"));
        entry.placeholder_text = _("Ask…");
        accept_button.label = _("Use This");
        refresh_model.begin ();
    }

    // Asks about the current context_text. Apps can call this from a menu item with a ready question.
    public void ask (string question) {
        entry.text = question;
        run.begin (question);
    }

    public void clear () {
        answer.buffer.text = "";
        answer_box.visible = false;
        status.visible = false;
    }

    private void build () {
        margin_start = margin_end = margin_top = margin_bottom = 12;

        model_label = new Gtk.Label ("") { xalign = 0, ellipsize = END };
        model_label.add_css_class (Granite.CssClass.DIM);
        model_label.add_css_class (Granite.CssClass.SMALL);

        entry = new Gtk.Entry () { hexpand = true };
        entry.activate.connect (() => run.begin (entry.text));
        ask_button = new Gtk.Button.with_label (_("Ask"));
        ask_button.add_css_class (Granite.CssClass.SUGGESTED);
        ask_button.clicked.connect (() => run.begin (entry.text));
        stop_button = new Gtk.Button.with_label (_("Stop")) { visible = false };
        stop_button.clicked.connect (() => {
            if (cancel != null) cancel.cancel ();
        });
        entry.changed.connect (update_buttons);
        var row = new Gtk.Box (HORIZONTAL, 6);
        row.append (entry);
        row.append (ask_button);
        row.append (stop_button);

        answer = new Gtk.TextView () {
            editable = false,
            cursor_visible = false,
            wrap_mode = WORD_CHAR,
            top_margin = 8,
            bottom_margin = 8,
            left_margin = 8,
            right_margin = 8
        };
        var scroll = new Gtk.ScrolledWindow () { child = answer, min_content_height = 120, vexpand = true, has_frame = true };
        accept_button = new Gtk.Button.with_label ("");
        accept_button.add_css_class (Granite.CssClass.SUGGESTED);
        accept_button.clicked.connect (() => {
            accepted (get_answer ());
            clear ();
        });
        reject_button = new Gtk.Button.with_label (_("Dismiss"));
        reject_button.clicked.connect (() => {
            rejected ();
            clear ();
        });
        var decide = new Gtk.Box (HORIZONTAL, 6) { halign = END };
        decide.append (reject_button);
        decide.append (accept_button);
        answer_box = new Gtk.Box (VERTICAL, 6) { visible = false, vexpand = true };
        answer_box.append (scroll);
        answer_box.append (decide);

        status = new Gtk.Label ("") { xalign = 0, wrap = true, visible = false };

        var ask_page = new Gtk.Box (VERTICAL, 8);
        ask_page.append (row);
        ask_page.append (status);
        ask_page.append (answer_box);
        ask_page.append (model_label);

        placeholder = new Granite.Placeholder ("") { vexpand = true };
        placeholder_button = placeholder.append_button (new ThemedIcon ("preferences-system"), _("Open AI Settings"), "");
        placeholder_button.clicked.connect (on_placeholder_button);
        install_progress = new Gtk.ProgressBar () { visible = false, margin_top = 12 };
        var placeholder_box = new Gtk.Box (VERTICAL, 0);
        placeholder_box.append (placeholder);
        placeholder_box.append (install_progress);

        stack = new Gtk.Stack ();
        stack.add_named (ask_page, "ask");
        stack.add_named (placeholder_box, "placeholder");
        append (stack);
        update_buttons ();
    }

    private string get_answer () {
        Gtk.TextIter start, end;
        answer.buffer.get_bounds (out start, out end);
        return answer.buffer.get_text (start, end, false);
    }

    private void update_buttons () {
        ask_button.sensitive = cancel == null && entry.text.strip () != "";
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
            placeholder.title = _("Get a Model");
            placeholder.description = _("Ask runs on a model that lives on this computer. Install one in Settings, AI.");
            stack.visible_child_name = "placeholder";
        } catch (Error e) {
            model = null;
            service_missing = true;
            placeholder.title = _("Turn on AI");
            placeholder.description = _("The model service is not running. Open Settings, AI to check it.");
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
        stop_button.visible = true;
        answer.buffer.text = "";
        answer_box.visible = true;
        accept_button.sensitive = false;
        status.label = _("Thinking…");
        status.visible = true;

        var prompt = context_text != "" ? "%s\n\n---\n%s".printf (q, context_text) : q;
        try {
            var text = yield client.ask (model, system_prompt, prompt, (piece) => {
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
        stop_button.visible = false;
        cancel = null;
        update_buttons ();
    }
}

}
