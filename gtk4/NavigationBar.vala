/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/**
 * The address or path bar of a header bar: a button, a field and a refresh button as one pill. At rest the field shows
 * the application's own widget ({@link content}); while edited it is an entry that takes the whole bar. What the text
 * means, what is suggested for it and what the buttons do is the application's.
 */
public class NavigationBar : Gtk.Widget {
    public const int HEIGHT = 34;
    public const int MINIMUM_WIDTH = 254;
    /** Up to here the bar is as wide as the room it has */
    public const int TIGHTENING_WIDTH = 560;
    public const int MAXIMUM_WIDTH = 860;
    /** The room in which the bar reaches its maximum */
    private const int FULL_ROOM = TIGHTENING_WIDTH + 3 * (MAXIMUM_WIDTH - TIGHTENING_WIDTH);
    private const int LINE_INSET = 6;
    private const int POPOVER_GAP = 6;

    /** The left button was clicked, and it has no {@link left_popover} */
    public signal void left_activated ();
    public signal void refresh ();
    public signal void stop ();
    /** Editing began: the field holds the starting text */
    public signal void edit_started ();
    public signal void edit_ended ();
    /** Return, or the go button */
    public signal void accepted (string text);
    /** The person changed the text: the moment to suggest or to complete */
    public signal void text_edited (string text);
    /** Up (-1) or down (1) while suggestions are shown */
    public signal void suggestion_move (int delta);

    /** What editing starts from: the full address or path */
    public string address { get; set; default = ""; }
    /** Whether a click in the field selects the whole text, or puts the caret where it was clicked */
    public bool select_all_on_click { get; set; default = true; }
    /** Keeps the buttons while editing, the right one becoming a go button, instead of the field taking the whole bar */
    public bool keep_buttons_while_editing { get; set; default = false; }
    public string placeholder { get; set; default = ""; }
    public string search_placeholder { get; set; default = ""; }
    public bool editing { get; private set; default = false; }
    public bool searching { get; private set; default = false; }

    private string _left_icon_name = "view-more-symbolic";
    public string left_icon_name {
        get { return _left_icon_name; }
        set {
            _left_icon_name = value;
            left_button.icon_name = value;
        }
    }

    public string? left_tooltip {
        get { return left_button.tooltip_text; }
        set { left_button.tooltip_text = value; }
    }

    private Gtk.Popover? _left_popover = null;
    /** A menu the left button opens */
    public Gtk.Popover? left_popover {
        get { return _left_popover; }
        set {
            if (_left_popover != null) {
                _left_popover.unparent ();
            }
            _left_popover = value;
            if (value != null) {
                value.set_parent (left_button);
            }
        }
    }

    private Gtk.Widget? _content = null;
    /** What the field shows at rest: crumbs, or a centred address. Without one, the placeholder */
    public Gtk.Widget? content {
        get { return _content; }
        set {
            if (_content != null) {
                holder.remove (_content);
            }
            _content = value;
            if (value != null) {
                value.hexpand = true;
                holder.append (value);
            }
            update ();
        }
    }

    private bool _loading = false;
    /** While loading the right button stops it */
    public bool loading {
        get { return _loading; }
        set {
            _loading = value;
            update ();
        }
    }

    private bool _can_refresh = true;
    public bool can_refresh {
        get { return _can_refresh; }
        set {
            _can_refresh = value;
            update ();
        }
    }

    private double _progress = 0;
    /** The part of the progress line that is filled, 0 (no line) to 1 */
    public double progress {
        get { return _progress; }
        set {
            _progress = value.clamp (0, 1);
            line.visible = _progress > 0;
            queue_allocate ();
        }
    }

    /** The text being edited */
    public string text {
        get { return entry.text; }
        set {
            quiet = true;
            entry.text = value;
            entry.set_position (-1);
            quiet = false;
        }
    }

    /** An icon at the start of the entry, such as the magnifier of a search */
    public string? entry_icon_name {
        owned get { return entry.primary_icon_name; }
        set { entry.primary_icon_name = value; }
    }

    /** The popover under the bar, as wide as it, for suggestions or search results */
    public Gtk.Popover suggestions { get; private set; }

    private Gtk.Box bar;
    private Gtk.Box field;
    private Gtk.Box holder;
    private Gtk.Label empty;
    private Gtk.Button left_button;
    private Gtk.Button right_button;
    private Gtk.Entry entry;
    private Gtk.Box line;
    private Gtk.Label ghost;
    private Gtk.Text entry_text;
    private string start_text = "";
    private bool quiet = false;
    private bool modified = false;
    private int bar_x = 0;
    private int bar_width = 0;
    private uint fit_idle = 0;
    private WeakRef previous_focus;
    private Gtk.Root? watched_root = null;
    private Gtk.GestureClick? outside = null;

    class construct {
        set_css_name ("navigationbar");
    }

    static construct {
        var css = new Gtk.CssProvider ();
        css.load_from_string (CSS);
        var display = Gdk.Display.get_default ();
        if (display != null) {
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
    }

    // The colours are the reference's own, light and dark ("night"), not the theme's: the bar is to look the same under
    // any theme. Spacing is set to nothing first, so that no theme's padding moves anything
    private const string CSS = """
        navigationbar, navigationbar > box, navigationbar .nav-part, navigationbar .nav-field > box,
        navigationbar .nav-part > image, navigationbar entry.nav-entry, navigationbar .nav-line {
            margin: 0; padding: 0; border: none; border-spacing: 0; min-width: 0; min-height: 0; box-shadow: none;
        }
        navigationbar { font-weight: normal; }
        navigationbar .nav-part {
            background: #ebebeb; color: #2f2f33; border-radius: 0; outline-offset: -2px; transition: none;
            text-shadow: none; -gtk-icon-shadow: none; font-weight: normal; opacity: 1; filter: none;
        }
        navigationbar button.nav-part { min-width: 34px; min-height: 34px; -gtk-icon-size: 16px; }
        navigationbar .nav-part:hover { background: #e1e1e1; }
        navigationbar button.nav-part:active { background: #c2c2c3; }
        navigationbar button.nav-part:disabled { background: #fafafa; color: #c1c1c2; }
        navigationbar button.nav-part:disabled > image { opacity: 1; filter: none; }
        navigationbar .nav-start:dir(ltr), navigationbar .nav-end:dir(rtl) { border-radius: 9px 0 0 9px; }
        navigationbar .nav-end:dir(ltr), navigationbar .nav-start:dir(rtl) { border-radius: 0 9px 9px 0; }
        navigationbar .nav-field.editing { background: #ebebeb; box-shadow: inset 0 0 0 2px #77a5d4; }
        navigationbar .nav-field.whole { border-radius: 9px; }
        navigationbar .nav-dim, navigationbar entry.nav-entry > text > placeholder { color: #757578; opacity: 1; }
        navigationbar entry.nav-entry {
            background: none; outline: none; color: inherit; border-radius: 0; padding: 0 10px 0 9px;
        }
        navigationbar entry.nav-entry > image { margin: 0; -gtk-icon-size: 16px; }
        navigationbar entry.nav-entry > image.left { margin-right: 6px; }
        navigationbar .nav-completion { opacity: 0.5; }
        navigationbar .nav-line { background: #3584e4; min-height: 2px; }
        navigationbar:backdrop entry.nav-entry > text > placeholder { color: #949498; }
        navigationbar:backdrop .nav-part { background: #f0f0f1; color: #7d7d80; }
        navigationbar:backdrop button.nav-part { color: #949498; }
        navigationbar:backdrop button.nav-part:disabled { background: #fafafa; color: #d0d0d2; }
        navigationbar:backdrop .nav-dim { color: #949498; }
        navigationbar:backdrop .nav-field.editing { background: #f0f0f1; box-shadow: none; }

        navigationbar.night .nav-part { background: #424246; color: white; }
        navigationbar.night .nav-part:hover { background: #4d4d51; }
        navigationbar.night button.nav-part:active { background: #6b6b6e; }
        navigationbar.night button.nav-part:disabled { background: #37373b; color: #737377; }
        navigationbar.night .nav-field.editing { background: #424246; box-shadow: inset 0 0 0 2px #6189a3; }
        navigationbar.night .nav-dim, navigationbar.night entry.nav-entry > text > placeholder { color: #aaaaac; }
        navigationbar.night:backdrop .nav-part { background: #2d2d31; color: #858588; }
        navigationbar.night:backdrop button.nav-part:disabled { background: #27272b; color: #4c4c50; }
        navigationbar.night:backdrop .nav-dim,
        navigationbar.night:backdrop entry.nav-entry > text > placeholder { color: #646467; }
        navigationbar.night:backdrop .nav-field.editing { background: #2d2d31; box-shadow: none; }

        navigationbar popover.nav-popover > contents { padding: 7px 0; border: none; border-radius: 15px;
            box-shadow: 0 1px 5px rgba(0, 0, 0, 0.09), 0 0 0 1px rgba(0, 0, 0, 0.05); }
        headerbar.navigation-header, headerbar.navigation-header > windowhandle > box {
            min-height: 46px; padding-top: 0; padding-bottom: 0;
        }
    """;

    construct {
        valign = Gtk.Align.CENTER;
        hexpand = true;

        bar = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        left_button = new Gtk.Button.from_icon_name (_left_icon_name) { focus_on_click = false };
        left_button.add_css_class ("nav-part");
        left_button.add_css_class ("nav-start");
        left_button.clicked.connect (on_left);

        field = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { hexpand = true, overflow = Gtk.Overflow.HIDDEN };
        field.add_css_class ("nav-part");
        field.add_css_class ("nav-field");
        holder = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { hexpand = true, overflow = Gtk.Overflow.HIDDEN };
        empty = new Gtk.Label ("") { hexpand = true, ellipsize = Pango.EllipsizeMode.END };
        empty.add_css_class ("nav-dim");
        holder.append (empty);
        entry = new Gtk.Entry () { hexpand = true, visible = false, width_chars = 0 };
        entry.add_css_class ("nav-entry");
        entry_text = (Gtk.Text) entry.get_delegate ();
        entry.changed.connect (on_changed);
        entry.activate.connect (on_activate);
        entry.icon_press.connect (on_icon_press);
        entry.notify["cursor-position"].connect (on_caret);
        entry.notify["selection-bound"].connect (on_caret);
        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);
        entry.add_controller (keys);
        field.append (holder);
        field.append (entry);
        var click = new Gtk.GestureClick ();
        click.released.connect (on_field_click);
        field.add_controller (click);

        right_button = new Gtk.Button.from_icon_name ("view-refresh-symbolic") { focus_on_click = false };
        right_button.add_css_class ("nav-part");
        right_button.add_css_class ("nav-end");
        right_button.clicked.connect (on_right);

        bar.append (left_button);
        bar.append (field);
        bar.append (right_button);
        bar.set_parent (this);

        ghost = new Gtk.Label ("") { can_target = false, visible = false, xalign = 0 };
        ghost.add_css_class ("nav-completion");
        ghost.set_parent (this);
        line = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { can_target = false, visible = false };
        line.add_css_class ("nav-line");
        line.set_parent (this);

        suggestions = new Gtk.Popover () {
            autohide = false, has_arrow = false, position = Gtk.PositionType.BOTTOM, can_focus = false
        };
        suggestions.add_css_class ("nav-popover");
        suggestions.set_offset (0, POPOVER_GAP);
        suggestions.set_parent (this);

        var shortcuts = new Gtk.ShortcutController () { scope = Gtk.ShortcutScope.GLOBAL };
        shortcuts.add_shortcut (new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>l"),
                                                  new Gtk.CallbackAction (on_location_shortcut)));
        add_controller (shortcuts);

        notify["placeholder"].connect (update);
        notify["root"].connect (on_root_changed);
        notify["keep-buttons-while-editing"].connect (update);
        update ();
    }

    // Light text means a dark theme, which a style sheet cannot tell by itself. The bar's own node takes the
    // theme's text colour; only its parts set one
    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        var text = get_color ();
        if (text.red + text.green + text.blue > 1.5f) {
            add_css_class ("night");
        } else {
            remove_css_class ("night");
        }
    }

    public override void dispose () {
        unwatch ();
        if (fit_idle != 0) {
            Source.remove (fit_idle);
            fit_idle = 0;
        }
        if (bar != null) {
            left_popover = null;
            suggestions.unparent ();
            bar.unparent ();
            ghost.unparent ();
            line.unparent ();
            bar = null;
        }
        base.dispose ();
    }

    // The header bar the bar is put in gives it its 6 px above and below
    private void on_root_changed () {
        var header = get_ancestor (typeof (Gtk.HeaderBar));
        if (header != null) {
            header.add_css_class ("navigation-header");
        }
    }

    public override void unroot () {
        unwatch ();
        base.unroot ();
    }

    /** The bar's width in the given room: all of it at first, then easing towards {@link MAXIMUM_WIDTH} */
    public static int width_for (int room) {
        if (room <= TIGHTENING_WIDTH) {
            return room;
        }
        if (room >= FULL_ROOM) {
            return MAXIMUM_WIDTH;
        }
        double rest = 1 - (room - TIGHTENING_WIDTH) / (double) (FULL_ROOM - TIGHTENING_WIDTH);
        return (int) (TIGHTENING_WIDTH + (MAXIMUM_WIDTH - TIGHTENING_WIDTH) * (1 - rest * rest * rest));
    }

    /** Starts editing text, or {@link address}, with all of it selected or the caret at its end */
    public void start_editing (string? initial = null, bool select = true) {
        begin (false, initial ?? address, select);
    }

    /** Starts editing an empty search, with a magnifier */
    public void start_search () {
        begin (true, "", false);
    }

    /** Back to rest, giving the keyboard back to where it was */
    public void stop_editing () {
        if (!editing) {
            return;
        }
        var held = get_root () != null && is_inside (get_root ().get_focus ());
        unwatch ();
        editing = false;
        searching = false;
        completion = null;
        suggestions.popdown ();
        update ();
        if (held) {
            var previous = previous_focus.get () as Gtk.Widget;
            if (previous != null && previous.get_mapped () && !is_inside (previous)) {
                previous.grab_focus ();
            } else {
                get_root ().set_focus (null);
            }
        }
        edit_ended ();
    }

    private string? _completion = null;
    /** The rest of a name the text may be completed with, shown dim after the caret. Tab takes it */
    public string? completion {
        get { return _completion; }
        set {
            _completion = value;
            ghost.label = value ?? "";
            on_caret ();
        }
    }

    public void show_suggestions () {
        if (suggestions.child == null || !editing) {
            return;
        }
        fit_suggestions ();
        suggestions.popup ();
    }

    public void hide_suggestions () {
        suggestions.popdown ();
    }

    private void begin (bool search, string initial, bool select) {
        if (!editing && get_root () != null) {
            previous_focus.set (get_root ().get_focus ());
        }
        editing = true;
        searching = search;
        modified = false;
        completion = null;
        start_text = initial;
        update ();
        text = initial;
        entry.grab_focus_without_selecting ();
        if (select) {
            entry.select_region (0, -1);
        } else {
            entry.set_position (-1);
        }
        watch ();
        edit_started ();
    }

    private void update () {
        bool whole = editing && !keep_buttons_while_editing;
        left_button.visible = !whole;
        right_button.visible = !whole;
        right_button.icon_name = editing ? "go-jump-symbolic" : loading ? "process-stop-symbolic" : "view-refresh-symbolic";
        right_button.tooltip_text = editing ? _("Go") : loading ? _("Stop") : _("Reload");
        right_button.sensitive = editing || loading || can_refresh;
        holder.visible = !editing;
        entry.visible = editing;
        empty.label = placeholder;
        empty.visible = content == null;
        entry.placeholder_text = searching ? search_placeholder : placeholder;
        entry.primary_icon_name = searching ? "system-search-symbolic" : null;
        entry.secondary_icon_name = editing && modified && entry.text != "" ? "edit-clear-symbolic" : null;
        if (editing) {
            field.add_css_class ("editing");
        } else {
            field.remove_css_class ("editing");
        }
        if (whole) {
            field.add_css_class ("whole");
        } else {
            field.remove_css_class ("whole");
        }
    }

    private bool is_inside (Gtk.Widget? widget) {
        return widget != null && (widget == this || widget.is_ancestor (this));
    }

    // Editing ends when the keyboard goes elsewhere or something else is clicked, also something that takes no focus
    private void watch () {
        if (watched_root != null || get_root () == null) {
            return;
        }
        watched_root = get_root ();
        ((GLib.Object) watched_root).notify["focus-widget"].connect (on_focus_moved);
        outside = new Gtk.GestureClick () { button = 0, propagation_phase = Gtk.PropagationPhase.CAPTURE };
        outside.pressed.connect (on_window_press);
        ((Gtk.Widget) watched_root).add_controller (outside);
    }

    private void unwatch () {
        if (watched_root == null) {
            return;
        }
        ((GLib.Object) watched_root).notify["focus-widget"].disconnect (on_focus_moved);
        ((Gtk.Widget) watched_root).remove_controller (outside);
        outside = null;
        watched_root = null;
    }

    private void on_focus_moved () {
        var focus = watched_root.get_focus ();
        if (focus != null && !is_inside (focus)) {
            stop_editing ();
        }
    }

    private void on_window_press (Gtk.GestureClick gesture, int n_press, double x, double y) {
        click_elsewhere (((Gtk.Widget) watched_root).pick (x, y, Gtk.PickFlags.DEFAULT));
    }

    internal void click_elsewhere (Gtk.Widget? target) {
        if (target != null && !is_inside (target)) {
            stop_editing ();
        }
    }

    private void on_left () {
        if (left_popover != null) {
            left_popover.popup ();
        } else {
            left_activated ();
        }
    }

    private void on_right () {
        if (editing) {
            on_activate ();
        } else if (loading) {
            stop ();
        } else {
            refresh ();
        }
    }

    private void on_activate () {
        var typed = entry.text;
        stop_editing ();
        accepted (typed);
    }

    private void on_changed () {
        if (quiet) {
            return;
        }
        modified = true;
        completion = null;
        entry.secondary_icon_name = entry.text != "" ? "edit-clear-symbolic" : null;
        text_edited (entry.text);
    }

    internal void on_icon_press (Gtk.EntryIconPosition position) {
        if (position == Gtk.EntryIconPosition.SECONDARY) {
            entry.text = "";
            suggestions.popdown ();
        }
    }

    private void on_field_click (Gtk.GestureClick gesture, int n_press, double x, double y) {
        click_field (x);
    }

    internal void click_field (double x) {
        if (editing) {
            return;
        }
        start_editing (null, select_all_on_click);
        if (!select_all_on_click) {
            int index, trailing;
            var layout = entry.create_pango_layout (entry.text);
            layout.xy_to_index ((int) (x - 9) * Pango.SCALE, 0, out index, out trailing);
            entry.set_position (entry.text.substring (0, index).char_count () + trailing);
        }
    }

    // Static: an action made from a method would hold the bar, which holds the action
    private static bool on_location_shortcut (Gtk.Widget widget, Variant? args) {
        ((NavigationBar) widget).start_editing ();
        return true;
    }

    internal bool on_key (uint keyval, uint keycode, Gdk.ModifierType state) {
        switch (keyval) {
            case Gdk.Key.Escape:
                escape ();
                return true;
            case Gdk.Key.Tab:
                if (completion == null || !ghost.visible) {
                    return false;
                }
                var full = entry.text + completion;
                entry.text = full;
                entry.set_position (-1);
                return true;
            case Gdk.Key.Up:
            case Gdk.Key.Down:
                if (!suggestions.visible) {
                    return false;
                }
                suggestion_move (keyval == Gdk.Key.Up ? -1 : 1);
                return true;
            default:
                return false;
        }
    }

    // With suggestions open, the first Escape closes them and takes the text back; the next one ends editing
    private void escape () {
        if (!suggestions.visible || searching) {
            stop_editing ();
            return;
        }
        suggestions.popdown ();
        completion = null;
        text = start_text;
    }

    private void on_caret () {
        int start, end;
        bool at_end = !entry.get_selection_bounds (out start, out end) && entry.cursor_position == entry.text.char_count ();
        ghost.visible = editing && at_end && completion != null && completion != "";
        queue_allocate ();
    }

    private void fit_suggestions () {
        suggestions.child.width_request = bar_width;
    }

    private bool on_fit () {
        fit_idle = 0;
        fit_suggestions ();
        return Source.REMOVE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        int child_minimum, child_natural;
        bar.measure (orientation, -1, out child_minimum, out child_natural, null, null);
        if (orientation == Gtk.Orientation.HORIZONTAL) {
            minimum = int.max (MINIMUM_WIDTH, child_minimum);
            natural = FULL_ROOM;
        } else {
            minimum = natural = int.max (HEIGHT, child_minimum);
        }
    }

    public override void size_allocate (int width, int height, int baseline) {
        int minimum;
        bar.measure (Gtk.Orientation.HORIZONTAL, -1, out minimum, null, null, null);
        int previous = bar_width;
        bar_width = int.max (minimum, width_for (width));
        bar_x = (width - bar_width) / 2;
        bar.allocate_size ({ bar_x, 0, bar_width, height }, -1);

        if (line.visible) {
            int filled = (int) Math.round ((bar_width - 2 * LINE_INSET) * progress);
            int x = get_direction () == Gtk.TextDirection.RTL ? bar_x + bar_width - LINE_INSET - filled
                                                               : bar_x + LINE_INSET;
            line.allocate_size ({ x, height - 2, filled, 2 }, -1);
        }
        if (ghost.visible) {
            Graphene.Rect caret;
            entry_text.compute_cursor_extents (entry.cursor_position, out caret, null);
            Graphene.Point at;
            entry_text.compute_point (this, caret.origin, out at);
            int natural, natural_height;
            ghost.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
            ghost.measure (Gtk.Orientation.VERTICAL, -1, null, out natural_height, null, null);
            int room = int.max (0, bar_x + bar_width - 10 - (int) at.x);
            ghost.allocate_size ({ (int) Math.round (at.x), (height - natural_height) / 2,
                                   int.min (natural, room), natural_height }, -1);
        }

        suggestions.set_pointing_to ({ bar_x, 0, bar_width, height });
        suggestions.present ();
        if (bar_width != previous && suggestions.visible && suggestions.child != null && fit_idle == 0) {
            fit_idle = Idle.add (on_fit);
        }
    }
}

}
