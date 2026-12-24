/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// The model download an app is waiting for: its name, how much of it has arrived, a bar and Cancel; when the install fails,
// the reason and Retry. The same in every app that needs a model. It shows what an InstallWatch reports and starts nothing
// by itself except a retry, which asks the watch to start again.
public class InstallView : Gtk.Box {
    public InstallWatch watch { get; construct; }

    private Gtk.Label title;
    private Gtk.Label detail;
    private Gtk.ProgressBar bar;
    private Gtk.Button cancel_button;
    private Gtk.Button retry_button;
    private uint pulse_source = 0;

    public InstallView (InstallWatch watch) {
        Object (watch: watch, orientation: Gtk.Orientation.VERTICAL, spacing: 8);

        title = new Gtk.Label ("") { wrap = true, justify = Gtk.Justification.CENTER };
        detail = new Gtk.Label ("") { wrap = true, justify = Gtk.Justification.CENTER, max_width_chars = 48 };
        bar = new Gtk.ProgressBar () { margin_top = 4 };
        cancel_button = new Gtk.Button.with_label (_("Cancel")) { halign = Gtk.Align.CENTER, margin_top = 6 };
        retry_button = new Gtk.Button.with_label (_("Try Again")) { halign = Gtk.Align.CENTER, margin_top = 6 };
        halign = Gtk.Align.CENTER;
        valign = Gtk.Align.CENTER;
        width_request = 360;

#if GTK4
        title.add_css_class ("h3");
        title.add_css_class ("title-3");
        detail.add_css_class ("dim-label");
        retry_button.add_css_class ("suggested-action");
        append (title);
        append (bar);
        append (detail);
        append (cancel_button);
        append (retry_button);
#else
        title.get_style_context ().add_class ("h3");
        detail.get_style_context ().add_class ("dim-label");
        retry_button.get_style_context ().add_class ("suggested-action");
        pack_start (title, false, false, 0);
        pack_start (bar, false, false, 0);
        pack_start (detail, false, false, 0);
        pack_start (cancel_button, false, false, 0);
        pack_start (retry_button, false, false, 0);
#endif

        cancel_button.clicked.connect (() => {
            cancel_button.sensitive = false;
            watch.cancel.begin ();
        });
        retry_button.clicked.connect (() => {
            retry_button.sensitive = false;
            watch.start.begin ();
        });
        watch.changed.connect (refresh);
        refresh ();
    }

    ~InstallView () {
        if (pulse_source != 0) Source.remove (pulse_source);
    }

    private void refresh () {
        var s = watch.status;
        var name = s != null && s.name != "" ? s.name : (watch.model_name != "" ? watch.model_name : watch.model_id);
        var failed = s != null && s.state == "failed";

        if (failed) {
            title.label = _("%s could not be installed").printf (name);
            detail.label = s.describe ();
        } else {
            title.label = _("Installing %s").printf (name);
            detail.label = watch.service_lost
                ? _("Waiting for the model service…")
                : (s != null ? s.describe () : _("Starting…"));
        }
        set_shown (bar, !failed);
        set_shown (cancel_button, !failed);
        set_shown (retry_button, failed);
        cancel_button.sensitive = !failed && s != null && s.state != "verifying";
        retry_button.sensitive = true;

        if (s != null && s.total > 0 && s.state != "queued") {
            stop_pulse ();
            bar.fraction = s.fraction;
        } else if (!failed) {
            start_pulse ();
        }
    }

    private static void set_shown (Gtk.Widget w, bool shown) {
#if GTK4
        w.visible = shown;
#else
        w.no_show_all = true;
        w.visible = shown;
#endif
    }

    private void start_pulse () {
        if (pulse_source != 0) return;
        pulse_source = Timeout.add (150, () => {
            bar.pulse ();
            return Source.CONTINUE;
        });
    }

    private void stop_pulse () {
        if (pulse_source == 0) return;
        Source.remove (pulse_source);
        pulse_source = 0;
    }
}

}
