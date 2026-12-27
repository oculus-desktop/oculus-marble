/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** One step of a path, as a {@link Marble.Breadcrumbs} shows it. The application decides what a step stands for */
public class Crumb : GLib.Object {
    /** The text, or null or "" for a crumb that is its icon alone */
    public string? label { get; construct; }
    public GLib.Icon? icon { get; construct; }
    /** What the tooltip calls it; the label where not set */
    public string name { get; set; }
    /** The application's own, a location for instance */
    public GLib.Object? data { get; set; }

    public Crumb (string? label, GLib.Icon? icon = null) {
        Object (label: label, icon: icon);
    }

    construct {
        if (name == null) {
            name = label ?? "";
        }
    }

    internal bool same (Crumb other) {
        return label == other.label && name == other.name
            && (icon == null ? other.icon == null : icon.equal (other.icon));
    }
}

/**
 * A path as a row of crumbs with chevrons between them. Where it is too long the crumbs between the first and the last
 * shrink together, with an ellipsis in the middle of each, and then the last one does. Clicks on the space after the
 * last crumb are not taken, so a field around it can use them.
 */
public class Breadcrumbs : Gtk.Widget {
    /** From the start to the first crumb */
    private const int LEAD = 7;
    /** From a crumb to its chevron */
    private const int GAP = 4;
    /** The width of a chevron, whose tip is at its end */
    private const int CHEVRON = 11;
    /** From the start of a chevron to the next crumb */
    private const int AFTER = 19;
    /** Kept free after the last chevron of a shrunk path, to click on */
    private const int SPARE = 40;
    private const int64 DURATION = 150000;

    private class Part {
        public Crumb crumb;
        public Gtk.Box box;
        public Gtk.Label? label;
        /** Where the crumb's chevron starts, from the start edge */
        public int chevron;
        public int clip_start;
        public int clip_end;
    }

    /** A crumb was clicked; state has the keys that were held */
    public signal void activated (int index, Gdk.ModifierType state);
    public signal void middle_clicked (int index);
    /** A menu is wanted for a crumb, at a point of this widget */
    public signal void context_menu_requested (int index, double x, double y);
    /**
     * What a drop on a crumb would do. Nothing is taken until {@link set_drop_types} is called. offered is what the
     * source allows as things stand, (x, y) the pointer in this widget and state the keys and buttons held. Handlers
     * may leave off the arguments they do not need. Returning an action the source does not offer, when it offers
     * {@link Gdk.DragAction.ASK}, asks.
     */
    public signal Gdk.DragAction drop_hover (int index, Gdk.DragAction offered, double x, double y,
                                             Gdk.ModifierType state);
    /** Something was dropped; the arguments are those of {@link drop_hover} */
    public signal bool dropped (int index, Value value, Gdk.DragAction offered, double x, double y,
                                Gdk.ModifierType state);

    private GenericArray<Part> parts = new GenericArray<Part> ();
    /** How many of the parts are on their way out: always the last ones */
    private int leaving = 0;
    /** The parts from here on are growing or going */
    private int moving = 0;
    private bool growing = false;
    private double progress = 1.0;
    private uint tick = 0;
    private int64 started = 0;
    private int pressed = -1;
    private int drop_index = -1;
    private Gtk.DropTarget drop_target;

    class construct {
        set_css_name ("breadcrumbs");
    }

    static construct {
        var css = new Gtk.CssProvider ();
        css.load_from_string ("""
            breadcrumbs, breadcrumbs > box, breadcrumbs > box > label, breadcrumbs > box > image {
                margin: 0; padding: 0; border: none; min-width: 0; min-height: 0;
            }
            /* the 15px line in an odd space sits low, as the reference has it */
            breadcrumbs > box > label { font-weight: normal; letter-spacing: 0; padding-top: 1px; }
            breadcrumbs > box:focus-visible {
                outline: 2px solid alpha(@accent_color, 0.5); outline-offset: 0; border-radius: 3px;
            }
        """);
        var display = Gdk.Display.get_default ();
        if (display != null) {
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
        Tokyo.add_rules ("""
            breadcrumbs > box:focus-visible {
                outline: var(--focus-outline, 1px solid @tokyo_dim); border-radius: 0;
            }
        """);
    }

    private bool _focus_crumbs = false;
    /**
     * Lets the keyboard reach the crumbs: Tab and the left and right arrows go from one to the next, Return or Space
     * activates, the menu key asks for a crumb's menu
     */
    public bool focus_crumbs {
        get { return _focus_crumbs; }
        set {
            _focus_crumbs = value;
            for (uint i = 0; i < parts.length; i++) {
                parts[i].box.focusable = value;
            }
        }
    }

    construct {
        overflow = Gtk.Overflow.HIDDEN;
        has_tooltip = true;

        var keys = new Gtk.EventControllerKey ();
        keys.key_pressed.connect (on_key);
        add_controller (keys);
        query_tooltip.connect (on_tooltip);

        var click = new Gtk.GestureClick () { button = 0 };
        click.pressed.connect (on_pressed);
        click.released.connect (on_released);
        add_controller (click);

        drop_target = new Gtk.DropTarget (Type.INVALID,
                                          Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK
                                          | Gdk.DragAction.ASK);
        drop_target.enter.connect (on_target_motion);
        drop_target.motion.connect (on_target_motion);
        drop_target.leave.connect (on_drop_leave);
        drop_target.drop.connect (on_target_drop);
        add_controller (drop_target);
    }

    public override void dispose () {
        stop_animation ();
        remove_from (0);
        base.dispose ();
    }

    public int n_crumbs {
        get { return parts.length - leaving; }
    }

    public Crumb? get_crumb (int index) {
        return index >= 0 && index < n_crumbs ? parts[index].crumb : null;
    }

    /** The path, outermost first. Steps added to or taken from its end are animated */
    public void set_crumbs (Crumb[] crumbs) {
        stop_animation ();
        int kept = n_crumbs;
        int common = 0;
        while (common < kept && common < crumbs.length && parts[common].crumb.same (crumbs[common])) {
            parts[common].crumb = crumbs[common];
            common++;
        }
        bool animate = get_mapped () && get_settings ().gtk_enable_animations && common > 0;
        if (animate && common == crumbs.length && common < kept) {
            leaving = kept - common;
            start_animation (common, false);
        } else {
            remove_from (common);
            for (int i = common; i < crumbs.length; i++) {
                add_part (crumbs[i]);
            }
            if (animate && common == kept && common < crumbs.length) {
                start_animation (common, true);
            }
        }
        queue_resize ();
    }

    /** Whether crumbs are still growing or going */
    public bool animating {
        get { return tick != 0; }
    }

    public void set_drop_types (Type[] types) {
        drop_target.set_gtypes (types);
    }

    /** The crumb at a horizontal position, or -1 */
    public int crumb_at (double x) {
        double start = get_direction () == Gtk.TextDirection.RTL ? get_width () - x : x;
        for (int i = 0; i < n_crumbs; i++) {
            if (start >= 0 && start < parts[i].chevron + CHEVRON / 2) {
                return i;
            }
        }
        return -1;
    }

    private void add_part (Crumb crumb) {
        // The role can only be given when the widget is made
        var box = (Gtk.Box) Object.new (typeof (Gtk.Box), accessible_role: Gtk.AccessibleRole.BUTTON, spacing: 3);
        box.focusable = _focus_crumbs;
        box.update_property (Gtk.AccessibleProperty.LABEL, crumb.name, -1);
        var part = new Part () { crumb = crumb, box = box };
        if (crumb.icon != null) {
            part.box.append (new Gtk.Image.from_gicon (crumb.icon) { pixel_size = 16 });
        }
        if (crumb.label != null && crumb.label != "") {
            part.label = new Gtk.Label (crumb.label) {
                ellipsize = Pango.EllipsizeMode.MIDDLE, single_line_mode = true, hexpand = true, xalign = 0
            };
            part.box.append (part.label);
        }
        part.box.set_parent (this);
        parts.add (part);
    }

    // Tab stops at each crumb in turn
    public override bool focus (Gtk.DirectionType direction) {
        if (!_focus_crumbs || n_crumbs == 0) {
            return base.focus (direction);
        }
        int index = focused_crumb ();
        bool back = direction == Gtk.DirectionType.TAB_BACKWARD || direction == Gtk.DirectionType.UP
                    || direction == (get_direction () == Gtk.TextDirection.RTL ? Gtk.DirectionType.RIGHT
                                                                                : Gtk.DirectionType.LEFT);
        int next = index < 0 ? (back ? n_crumbs - 1 : 0) : index + (back ? -1 : 1);
        return next >= 0 && next < n_crumbs && parts[next].box.grab_focus ();
    }

    private int focused_crumb () {
        var root = get_root ();
        var focus = root != null ? root.get_focus () : null;
        for (int i = 0; i < n_crumbs; i++) {
            if (focus == parts[i].box) {
                return i;
            }
        }
        return -1;
    }

    private bool on_key (uint keyval, uint keycode, Gdk.ModifierType state) {
        return key (keyval, state);
    }

    internal bool key (uint keyval, Gdk.ModifierType state) {
        int index = focused_crumb ();
        if (index < 0 || (state & Gdk.ModifierType.ALT_MASK) != 0) {
            return false;
        }
        int forward = get_direction () == Gtk.TextDirection.RTL ? -1 : 1;
        switch (keyval) {
            case Gdk.Key.Left:
            case Gdk.Key.KP_Left:
                parts[(index - forward).clamp (0, n_crumbs - 1)].box.grab_focus ();
                return true;
            case Gdk.Key.Right:
            case Gdk.Key.KP_Right:
                parts[(index + forward).clamp (0, n_crumbs - 1)].box.grab_focus ();
                return true;
            case Gdk.Key.Return:
            case Gdk.Key.KP_Enter:
            case Gdk.Key.ISO_Enter:
            case Gdk.Key.space:
            case Gdk.Key.KP_Space:
                activated (index, state);
                return true;
            case Gdk.Key.Menu:
                Graphene.Rect bounds = {};
                if (parts[index].box.compute_bounds (this, out bounds)) {
                    context_menu_requested (index, bounds.origin.x + bounds.size.width / 2, bounds.size.height);
                }
                return true;
            default:
                return false;
        }
    }

    private void remove_from (int first) {
        while (parts.length > first) {
            parts[parts.length - 1].box.unparent ();
            parts.remove_index (parts.length - 1);
        }
        leaving = 0;
    }

    private void start_animation (int first, bool grow) {
        moving = first;
        growing = grow;
        progress = grow ? 0.0 : 1.0;
        started = get_frame_clock ().get_frame_time ();
        tick = add_tick_callback (on_tick);
    }

    private bool on_tick (Gtk.Widget widget, Gdk.FrameClock clock) {
        double t = ((clock.get_frame_time () - started) / (double) DURATION).clamp (0, 1);
        double eased = 1 - (1 - t) * (1 - t);
        progress = growing ? eased : 1 - eased;
        queue_allocate ();
        if (t < 1) {
            return Source.CONTINUE;
        }
        tick = 0;
        finish_animation ();
        return Source.REMOVE;
    }

    private void stop_animation () {
        if (tick != 0) {
            remove_tick_callback (tick);
            tick = 0;
            finish_animation ();
        }
    }

    private void finish_animation () {
        if (leaving > 0) {
            remove_from (parts.length - leaving);
        }
        progress = 1.0;
        queue_resize ();
    }

    private static int width_of (Gtk.Widget widget, out int minimum) {
        int natural;
        widget.measure (Gtk.Orientation.HORIZONTAL, -1, out minimum, out natural, null, null);
        return natural;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        minimum = natural = 0;
        int unused;
        if (orientation == Gtk.Orientation.HORIZONTAL) {
            natural = LEAD;
            foreach (unowned var part in parts) {
                natural += width_of (part.box, out unused) + GAP + AFTER;
            }
        } else {
            foreach (unowned var part in parts) {
                int height, m;
                part.box.measure (orientation, -1, out m, out height, null, null);
                natural = int.max (natural, height);
            }
            minimum = natural;
        }
    }

    /** The widths of the crumbs in the given room */
    private int[] fit (int width) {
        var widths = new int[parts.length];
        var minimum = new int[parts.length];
        int total = LEAD;
        for (int i = 0; i < parts.length; i++) {
            widths[i] = width_of (parts[i].box, out minimum[i]);
            total += widths[i] + GAP + AFTER;
        }
        // The last chevron's end, not where a next crumb would start
        if (total - AFTER + CHEVRON <= width || parts.length == 0) {
            return widths;
        }
        int over = total + SPARE - width;
        int last = parts.length - 1;
        int shrinkable = 0;
        for (int i = 1; i < last; i++) {
            shrinkable += widths[i] - minimum[i];
        }
        if (shrinkable > 0) {
            double share = double.min (1.0, over / (double) shrinkable);
            for (int i = 1; i < last; i++) {
                int less = (int) Math.ceil ((widths[i] - minimum[i]) * share);
                widths[i] -= less;
                over -= less;
            }
        }
        if (over > 0 && last > 0) {
            widths[last] = int.max (minimum[last], widths[last] - over);
        }
        return widths;
    }

    public override void size_allocate (int width, int height, int baseline) {
        var widths = fit (width);
        bool rtl = get_direction () == Gtk.TextDirection.RTL;
        int x = LEAD;
        int edge = 0;
        for (int i = 0; i < parts.length; i++) {
            unowned var part = parts[i];
            int full = widths[i] + GAP + AFTER;
            int slot = i >= moving && progress < 1 ? (int) Math.round (full * progress) : full;
            // A part that is not all there is slid under the chevron before it
            int start = x - (full - slot);
            part.chevron = start + widths[i] + GAP;
            part.clip_start = edge;
            part.clip_end = int.max (edge, part.chevron + CHEVRON);
            Gtk.Allocation allocation = { rtl ? width - start - widths[i] : start, 0, widths[i], height };
            part.box.allocate_size (allocation, -1);
            edge = int.max (edge, part.chevron + CHEVRON / 2);
            x += slot;
        }
    }

    // Custom drawing: the chevrons, one-pixel lines the height of the widget, which no standard widget gives
    public override void snapshot (Gtk.Snapshot snapshot) {
        int width = get_width ();
        float height = get_height ();
        bool rtl = get_direction () == Gtk.TextDirection.RTL;
        var colour = get_color ();
        if (Tokyo.active) {
            // A flat line, in either style
            colour.alpha *= 0.25f;
        } else if (colour.red + colour.green + colour.blue > 1.5f) {
            // Light text means a dark style, where the lines are cut into the field, not lit on it
            colour = { 0, 0, 0, 0.26f };
        } else {
            colour.alpha *= 0.22f;
        }
        var stroke = new Gsk.Stroke (1);
        foreach (unowned var part in parts) {
            int from = rtl ? width - part.clip_end : part.clip_start;
            snapshot.push_clip ({ { from, 0 }, { part.clip_end - part.clip_start, height } });
            snapshot_child (part.box, snapshot);
            float start = rtl ? width - part.chevron : part.chevron;
            float way = rtl ? -1 : 1;
            var path = new Gsk.PathBuilder ();
            path.move_to (start + way * 0.5f, 0);
            path.line_to (start + way * (CHEVRON - 0.5f), height / 2);
            path.line_to (start + way * 0.5f, height);
            snapshot.append_stroke (path.to_path (), stroke, colour);
            snapshot.pop ();
        }
    }

    private bool on_tooltip (int x, int y, bool keyboard, Gtk.Tooltip tooltip) {
        int index = keyboard ? -1 : crumb_at (x);
        if (index < 0) {
            return false;
        }
        tooltip.set_text (_("Go to %s").printf (parts[index].crumb.name));
        return true;
    }

    private void on_pressed (Gtk.GestureClick gesture, int n_press, double x, double y) {
        press (gesture.get_current_button (), x, y);
        if (pressed >= 0) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        }
    }

    private void on_released (Gtk.GestureClick gesture, int n_press, double x, double y) {
        release (gesture.get_current_button (), x, gesture.get_current_event_state ());
    }

    internal void press (uint button, double x, double y) {
        pressed = crumb_at (x);
        if (pressed >= 0 && button == Gdk.BUTTON_SECONDARY) {
            context_menu_requested (pressed, x, y);
        }
    }

    internal void release (uint button, double x, Gdk.ModifierType state) {
        int index = pressed;
        pressed = -1;
        if (index < 0 || index != crumb_at (x)) {
            return;
        }
        if (button == Gdk.BUTTON_PRIMARY) {
            activated (index, state);
        } else if (button == Gdk.BUTTON_MIDDLE) {
            middle_clicked (index);
        }
    }

    private void mark_drop (int index) {
        if (drop_index >= 0 && drop_index < parts.length) {
            parts[drop_index].box.remove_css_class ("drop-target");
        }
        drop_index = index;
        if (index >= 0) {
            parts[index].box.add_css_class ("drop-target");
        }
    }

    private Gdk.DragAction on_target_motion (Gtk.DropTarget target, double x, double y) {
        var drop = target.get_current_drop ();
        return on_drop_motion (x, y, drop != null ? drop.actions : Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                              target.get_current_event_state ());
    }

    private bool on_target_drop (Gtk.DropTarget target, Value value, double x, double y) {
        var drop = target.get_current_drop ();
        return on_drop (value, x, y, drop != null ? drop.actions : Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                              target.get_current_event_state ());
    }

    internal Gdk.DragAction on_drop_motion (double x, double y,
                                            Gdk.DragAction offered = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                                            Gdk.ModifierType state = 0) {
        int index = crumb_at (x);
        var action = index < 0 ? (Gdk.DragAction) 0 : drop_hover (index, offered, x, y, state);
        if (action != 0 && (action & offered) == 0 && (offered & Gdk.DragAction.ASK) != 0) {
            action = Gdk.DragAction.ASK;
        }
        mark_drop (action != 0 ? index : -1);
        return action;
    }

    internal void on_drop_leave () {
        mark_drop (-1);
    }

    internal bool on_drop (Value value, double x, double y,
                           Gdk.DragAction offered = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                           Gdk.ModifierType state = 0) {
        int index = crumb_at (x);
        mark_drop (-1);
        return index >= 0 && dropped (index, value, offered, x, y, state);
    }
}

}
