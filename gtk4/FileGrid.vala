/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** What is at a point of a {@link Marble.FileGrid} */
public enum FileGridHit {
    /** Between cells, in a margin or after the last item */
    BLANK,
    /** A cell, but none of the parts below */
    CELL,
    ICON,
    /** The name of a folder, which opens with one click */
    NAME,
    /** The check mark that adds to and takes from the selection */
    HELPER
}

/** The rubberband, drawn by the theme */
private class Rubberband : Gtk.Widget {
    class construct {
        set_css_name ("rubberband");
    }

    construct {
        can_target = false;
        visible = false;
    }
}

/**
 * The icon view of a folder: a {@link Gtk.GridView} of {@link Marble.FileCell}s with a file manager's selection, pointer
 * and keyboard behaviour. The application supplies the selection model, whose items are {@link Marble.FileItem}s, and
 * does whatever touches files: opening, menus, renaming, dropping.
 */
public class FileGrid : Gtk.Widget {
    private const int DEFAULT_LEVEL = 1;
    /** How far inside a cell the rubberband has to reach to take it */
    private const int BAND_INSET = 6;

    /** An item is to be opened */
    public signal void activated (uint position, bool new_tab);
    /** A menu is wanted at a point of the grid; position is -1 for the folder's own menu */
    public signal void context_menu_requested (int position, double x, double y);
    public signal void middle_clicked (uint position);
    /** Printable text was typed: for the application's search */
    public signal void characters_typed (string text);
    /** Give the cell a text field with {@link Marble.FileCell.set_editor} */
    public signal void rename_requested (uint position, FileCell cell);
    /** The selected items are being dragged: return what they carry, or null for no drag */
    public signal Gdk.ContentProvider? drag_requested ();
    /** What a drop here would do; position is -1 over blank space */
    public signal Gdk.DragAction drop_hover (int position);
    public signal bool dropped (int position, Value value);

    public Gtk.SelectionModel model { get; construct; }

    private int _zoom_level = DEFAULT_LEVEL;
    /** From 0 (smallest) to 5 */
    public int zoom_level {
        get { return _zoom_level; }
        set {
            var level = value.clamp (0, FileMetrics.LEVELS - 1);
            if (level == _zoom_level) {
                return;
            }
            _zoom_level = level;
            metrics = FileMetrics.for_level (level);
            for (uint i = 0; i < cells.length; i++) {
                cells[i].set_zoom_level (level);
            }
            queue_resize ();
            if (current < model.get_n_items () && model.is_selected (current)) {
                reveal (current);
            }
        }
    }

    internal Gtk.GridView grid;
    internal Gtk.ScrolledWindow scrolled;
    private Gtk.Scrollbar scrollbar;
    private Rubberband band = new Rubberband ();
    private Gtk.DropTarget drop_target;
    private FileMetrics metrics = FileMetrics.for_level (DEFAULT_LEVEL);
    internal GenericArray<FileCell> cells = new GenericArray<FileCell> ();
    private HashTable<FileCell, Gtk.ListItem> list_items = new HashTable<FileCell, Gtk.ListItem> (null, null);

    internal uint columns = 1;
    /** Where the keyboard is, and where a range starts */
    internal uint current = 0;
    internal uint anchor = 0;

    private int press_position = -1;
    private FileGridHit press_hit = FileGridHit.BLANK;
    private bool press_done = true;

    private bool banding = false;
    private double band_x;
    private double band_y;
    private double pointer_x;
    private double pointer_y;
    private bool band_toggles;
    private Gtk.Bitset band_before;
    private Gtk.Bitset band_covered;
    private uint scroll_tick = 0;
    private uint reveal_tick = 0;
    private uint fade = 0;
    private uint reveal_position = 0;
    private int reveal_frames = 0;
    private int drop_position = -1;

    class construct {
        set_css_name ("filegrid");
    }

    static construct {
        var css = new Gtk.CssProvider ();
        css.load_from_string (CSS);
        var display = Gdk.Display.get_default ();
        if (display != null) {
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
            // For stylesheets that name their colours as libadwaita does; a theme's own definitions win over these
            var names = new Gtk.CssProvider ();
            names.load_from_string (FALLBACK_COLORS);
            Gtk.StyleContext.add_provider_for_display (display, names, Gtk.STYLE_PROVIDER_PRIORITY_FALLBACK);
        }
    }

    private const string FALLBACK_COLORS = """
        @define-color base_color @view_bg_color;
        @define-color text_color @view_fg_color;
        @define-color selected_bg_color alpha(@accent_bg_color, 0.25);
    """;

    // Colours are Granite's (its custom properties), or else the theme's named colours. Everything that could move a
    // cell is set to nothing here, so that no theme's spacing adds to the fixed geometry. The hidden look takes a channel
    // value v to 0.6v + 60, or 0.6v + 10 on a dark theme
    private const string CSS = """
        filegrid, filegrid scrolledwindow, filegrid gridview, filegrid gridview > child,
        filecell, filecell > fileicon, filecell > label, filecell > image {
            margin: 0; padding: 0; border: none; border-spacing: 0; min-width: 0; min-height: 0;
        }
        filecell > label { line-height: normal; letter-spacing: 0; }
        filegrid { background-color: var(--bg-level-1, @base_color); }
        filegrid scrolledwindow, filegrid gridview { background: none; box-shadow: none; }
        filegrid gridview > child,
        filegrid gridview > child:selected,
        filegrid gridview > child:hover,
        filegrid gridview > child:focus:focus-visible,
        filegrid gridview > child:backdrop {
            background: none; border-radius: 0; box-shadow: none; outline: none; transition: none;
            color: var(--fg-color, @text_color);
        }
        filegrid > scrollbar { opacity: 0; transition: opacity 200ms; }
        filegrid > scrollbar.active, filegrid > scrollbar:hover { opacity: 1; }
        filegrid > rubberband {
            /* Granite's selection colour is opaque on a dark theme, which would hide what the band is over */
            background-color: alpha(@accent_color, 0.15);
            border: 1px solid alpha(@accent_color, 0.5);
            border-radius: var(--control-radius, 0.25rem);
        }
        filecell { border-radius: 0.25rem; color: var(--fg-color, @text_color); }
        filecell.selected { background-color: color-mix(in srgb, var(--fg-color, @text_color) 15%, transparent); }
        filegrid:focus-within filecell.selected:not(.renaming) {
            background-color: var(--selected-bg-color, @selected_bg_color);
        }
        filecell .helper { opacity: 0; }
        filecell.selected .helper { opacity: 1; }
        filecell:hover:not(.selected) .helper,
        filecell.drop-target:not(.selected) .helper { opacity: 1; filter: grayscale(1) brightness(1.35); }
        filecell:hover .icon,
        filecell.drop-target .icon { filter: brightness(1.2); }
        filecell.file-hidden .icon { filter: contrast(0.5604) brightness(1.0706); }
        filecell.file-hidden:hover .icon { filter: contrast(0.5604) brightness(1.0706) brightness(1.2); }
        filecell.night.file-hidden .icon { filter: contrast(0.885) brightness(0.678); }
        filecell.night.file-hidden:hover .icon { filter: contrast(0.885) brightness(0.678) brightness(1.2); }
        filecell.file-cut .icon { opacity: 0.5; }
    """;

    public FileGrid (Gtk.SelectionModel model) {
        Object (model: model);
    }

    construct {
        overflow = Gtk.Overflow.HIDDEN;
        hexpand = vexpand = true;

        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (on_setup);
        factory.bind.connect (on_bind);
        factory.unbind.connect (on_unbind);
        factory.teardown.connect (on_teardown);

        grid = new Gtk.GridView (model, factory);
        grid.min_columns = 1;
        grid.max_columns = 1;

        scrolled = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            vscrollbar_policy = Gtk.PolicyType.EXTERNAL,
            child = grid
        };
        scrolled.set_parent (this);

        scrollbar = new Gtk.Scrollbar (Gtk.Orientation.VERTICAL, scrolled.vadjustment);
        scrollbar.add_css_class ("overlay-indicator");
        scrollbar.set_parent (this);
        band.set_parent (this);

        scrolled.vadjustment.changed.connect (on_adjustment_changed);
        scrolled.vadjustment.value_changed.connect (on_scrolled);
        model.items_changed.connect (on_items_changed);

        var click = new Gtk.GestureClick () { button = 0, propagation_phase = Gtk.PropagationPhase.CAPTURE };
        click.pressed.connect (on_pressed);
        click.released.connect (on_released);
        add_controller (click);

        var drag = new Gtk.GestureDrag () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        drag.drag_update.connect (on_drag_update);
        drag.drag_end.connect (on_drag_end);
        add_controller (drag);

        var source = new Gtk.DragSource () {
            actions = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        source.prepare.connect (on_drag_prepare);
        add_controller (source);

        drop_target = new Gtk.DropTarget (Type.INVALID,
                                          Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK);
        drop_target.enter.connect (on_drop_motion);
        drop_target.motion.connect (on_drop_motion);
        drop_target.leave.connect (on_drop_leave);
        drop_target.drop.connect (on_drop);
        add_controller (drop_target);

        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);
        add_controller (keys);

        var wheel = new Gtk.EventControllerScroll (Gtk.EventControllerScrollFlags.VERTICAL) {
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        wheel.scroll.connect (on_wheel);
        add_controller (wheel);

        var motion = new Gtk.EventControllerMotion ();
        motion.motion.connect (on_motion);
        add_controller (motion);
    }

    public override void dispose () {
        stop_band ();
        stop_reveal ();
        if (scrolled != null) {
            model.items_changed.disconnect (on_items_changed);
            scrolled.vadjustment.changed.disconnect (on_adjustment_changed);
            scrolled.vadjustment.value_changed.disconnect (on_scrolled);
            grid.model = null;
            scrolled.unparent ();
            scrollbar.unparent ();
            band.unparent ();
            scrolled = null;
        }
        base.dispose ();
    }

    /** The types a drop may carry. Until this is called, nothing can be dropped */
    public void set_drop_types (Type[] types) {
        drop_target.set_gtypes (types);
    }

    public void zoom_in () {
        zoom_level++;
    }

    public void zoom_out () {
        zoom_level--;
    }

    public void zoom_reset () {
        zoom_level = DEFAULT_LEVEL;
    }

    public uint[] get_selected () {
        var bitset = model.get_selection ();
        var result = new uint[(uint) bitset.get_size ()];
        for (uint i = 0; i < result.length; i++) {
            result[i] = bitset.get_nth (i);
        }
        return result;
    }

    /** Selects one item, or adds it to the selection, and puts the keyboard there */
    public void select (uint position, bool only = true) {
        if (position >= model.get_n_items ()) {
            return;
        }
        current = anchor = position;
        model.select_item (position, only);
    }

    public void select_all () {
        model.select_all ();
    }

    public void unselect_all () {
        model.unselect_all ();
    }

    /** Scrolls as little as needed to show the item's whole cell */
    public void reveal (uint position) {
        if (position >= model.get_n_items ()) {
            return;
        }
        grid.scroll_to (position, Gtk.ListScrollFlags.FOCUS, null);
        // The cell may not exist, or be in its place, until the next frame
        stop_reveal ();
        reveal_position = position;
        reveal_frames = 0;
        reveal_tick = add_tick_callback (settle_reveal);
    }

    private bool settle_reveal () {
        var cell = cell_at (reveal_position);
        Graphene.Rect rect = {};
        if (cell != null && cell.get_child_visible () && cell.compute_bounds (this, out rect)) {
            var adjustment = scrolled.vadjustment;
            if (rect.origin.y < 0) {
                adjustment.value += rect.origin.y;
            } else if (rect.origin.y + rect.size.height > get_height ()) {
                adjustment.value += double.min (rect.origin.y + rect.size.height - get_height (), rect.origin.y);
            }
        }
        if (++reveal_frames < 3) {
            return Source.CONTINUE;
        }
        reveal_tick = 0;
        return Source.REMOVE;
    }

    // Tick callbacks hold the grid, so none may outlive its place in a window
    public override void unrealize () {
        stop_band ();
        stop_reveal ();
        stop_fade ();
        base.unrealize ();
    }

    private void stop_reveal () {
        if (reveal_tick != 0) {
            remove_tick_callback (reveal_tick);
            reveal_tick = 0;
        }
    }

    /** The cell showing an item, if the view has made one for it */
    public FileCell? get_cell (uint position) {
        return cell_at (position);
    }

    public void start_rename (uint position) {
        var cell = cell_at (position);
        if (cell != null) {
            select (position);
            rename_requested (position, cell);
        }
    }

    /** What is at a point of the grid; position is -1 for blank space */
    public FileGridHit hit_test (double x, double y, out int position) {
        position = -1;
        for (uint i = 0; i < cells.length; i++) {
            var cell = cells[i];
            Graphene.Rect bounds = {};
            if (!cell.get_child_visible () || !cell.compute_bounds (this, out bounds)) {
                continue;
            }
            Graphene.Point point = { (float) (x - bounds.origin.x), (float) (y - bounds.origin.y) };
            if (point.x < 0 || point.y < 0 || point.x >= bounds.size.width || point.y >= bounds.size.height) {
                continue;
            }
            position = (int) list_items[cell].position;
            if (cell.get_helper_rect ().contains_point (point)) {
                return FileGridHit.HELPER;
            }
            if (is_folder (cell) && cell.get_name_rect ().contains_point (point)) {
                return FileGridHit.NAME;
            }
            return cell.get_icon_rect ().contains_point (point) ? FileGridHit.ICON : FileGridHit.CELL;
        }
        return FileGridHit.BLANK;
    }

    private static bool is_folder (FileCell cell) {
        return cell.item != null && FileItemState.FOLDER in cell.item.get_state ();
    }

    private FileCell? cell_at (uint position) {
        for (uint i = 0; i < cells.length; i++) {
            if (list_items[cells[i]].position == position) {
                return cells[i];
            }
        }
        return null;
    }

    // The list

    private void on_setup (Object object) {
        var list_item = (Gtk.ListItem) object;
        var cell = new FileCell ();
        cell.set_zoom_level (_zoom_level);
        list_item.child = cell;
        // Pointer and keyboard are handled here, not by the list
        list_item.selectable = false;
        list_item.activatable = false;
        list_item.notify["selected"].connect (on_item_notify);
        list_item.notify["position"].connect (on_item_notify);
    }

    private void on_bind (Object object) {
        var list_item = (Gtk.ListItem) object;
        var cell = (FileCell) list_item.child;
        cell.bind ((FileItem) list_item.item);
        cell.selected = list_item.selected;
        list_items[cell] = list_item;
        cells.add (cell);
        set_margins (cell, list_item.position);
    }

    private void on_unbind (Object object) {
        var cell = (FileCell) ((Gtk.ListItem) object).child;
        cell.set_editor (null);
        cell.unbind ();
        cells.remove (cell);
        list_items.remove (cell);
    }

    private void on_teardown (Object object) {
        var list_item = (Gtk.ListItem) object;
        list_item.notify["selected"].disconnect (on_item_notify);
        list_item.notify["position"].disconnect (on_item_notify);
    }

    private void on_item_notify (Object object, ParamSpec property) {
        var list_item = (Gtk.ListItem) object;
        var cell = list_item.child as FileCell;
        if (cell != null && cell.item != null) {
            cell.selected = list_item.selected;
            set_margins (cell, list_item.position);
        }
    }

    /** The view's margin above the first row and below the last, the gap below the others */
    private void set_margins (FileCell cell, uint position) {
        var n = model.get_n_items ();
        var last_row = n == 0 ? 0 : (n - 1) / columns * columns;
        var top = position < columns ? FileMetrics.MARGIN : 0;
        var bottom = position >= last_row ? FileMetrics.MARGIN : metrics.gap;
        if (cell.margin_top != top) {
            cell.margin_top = top;
        }
        if (cell.margin_bottom != bottom) {
            cell.margin_bottom = bottom;
        }
    }

    private void on_items_changed (uint position, uint removed, uint added) {
        var n = model.get_n_items ();
        current = n == 0 ? 0 : uint.min (current, n - 1);
        anchor = n == 0 ? 0 : uint.min (anchor, n - 1);
        queue_resize ();
    }

    // Layout: columns of a fixed pitch from the start edge, spare width at the end

    public override Gtk.SizeRequestMode get_request_mode () {
        return Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        minimum = metrics.cell + 2 * FileMetrics.MARGIN;
        natural = orientation == Gtk.Orientation.HORIZONTAL ? 808 : 600;
    }

    public override void size_allocate (int width, int height, int baseline) {
        var pitch = metrics.cell + metrics.gap;
        columns = (uint) int.max (1, (width - 2 * FileMetrics.MARGIN + metrics.gap) / pitch);
        if (columns > grid.max_columns) {
            grid.max_columns = columns;
            grid.min_columns = columns;
        } else {
            grid.min_columns = columns;
            grid.max_columns = columns;
        }
        for (uint i = 0; i < cells.length; i++) {
            set_margins (cells[i], list_items[cells[i]].position);
        }

        // The list shares its width among the columns, so it is made exactly as wide as they are
        var span = (int) columns * pitch;
        var x = get_direction () == Gtk.TextDirection.RTL ? width - FileMetrics.MARGIN - span : FileMetrics.MARGIN;
        scrolled.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
        scrolled.allocate_size ({ x, 0, span, height }, -1);

        int bar;
        scrollbar.measure (Gtk.Orientation.HORIZONTAL, -1, null, out bar, null, null);
        var bar_x = get_direction () == Gtk.TextDirection.RTL ? 0 : width - bar;
        scrollbar.allocate_size ({ bar_x, 0, bar, height }, -1);

        if (band.visible) {
            var top = band_y - scrolled.vadjustment.value;
            var x1 = (int) double.max (0, double.min (band_x, pointer_x));
            var x2 = (int) double.min (width, double.max (band_x, pointer_x));
            var y1 = (int) double.max (-2, double.min (top, pointer_y));
            var y2 = (int) double.min (height + 2, double.max (top, pointer_y));
            band.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
            band.allocate_size ({ x1, y1, int.max (2, x2 - x1 + 1), int.max (2, y2 - y1 + 1) }, -1);
        }
    }

    private void on_adjustment_changed () {
        scrollbar.set_child_visible (scrolled.vadjustment.upper > scrolled.vadjustment.page_size);
    }

    private void on_scrolled () {
        show_scrollbar ();
        if (banding) {
            update_band (pointer_x, pointer_y);
        }
    }

    /** The scrollbar is an overlay: there while the view moves and for a moment after */
    private void show_scrollbar () {
        if (!get_realized ()) {
            return;
        }
        scrollbar.add_css_class ("active");
        stop_fade ();
        fade = Timeout.add (1000, hide_scrollbar);
    }

    private bool hide_scrollbar () {
        fade = 0;
        scrollbar.remove_css_class ("active");
        return Source.REMOVE;
    }

    private void stop_fade () {
        if (fade != 0) {
            Source.remove (fade);
            fade = 0;
        }
    }

    // The pointer

    internal void on_pressed (Gtk.GestureClick gesture, int n_press, double x, double y) {
        press (gesture.get_current_button (), n_press, x, y, gesture.get_current_event_state ());
    }

    internal void on_released (Gtk.GestureClick gesture, int n_press, double x, double y) {
        release (gesture.get_current_button (), x, y);
    }

    internal void press (uint button, int n_press, double x, double y, Gdk.ModifierType modifiers) {
        int position;
        var hit = hit_test (x, y, out position);
        press_position = position;
        press_hit = hit;
        press_done = true;

        // Clicks in the rename field are its own
        var cell = position >= 0 ? cell_at (position) : null;
        if (cell != null && cell.has_css_class ("renaming") && cell.get_editor_rect ().contains_point (local (cell, x, y))) {
            return;
        }
        grab_view ();

        var control = Gdk.ModifierType.CONTROL_MASK in modifiers;
        var shift = Gdk.ModifierType.SHIFT_MASK in modifiers;

        if (button == Gdk.BUTTON_SECONDARY) {
            if (position < 0) {
                unselect_all ();
            } else if (!model.is_selected (position)) {
                select (position);
            }
            context_menu_requested (position, x, y);
        } else if (button == Gdk.BUTTON_MIDDLE) {
            if (hit == FileGridHit.NAME) {
                middle_clicked (position);
            }
        } else if (button != Gdk.BUTTON_PRIMARY) {
            return;
        } else if (position < 0) {
            start_band (x, y, control);
        } else if (hit == FileGridHit.HELPER || control) {
            current = position;
            if (model.is_selected (position)) {
                model.unselect_item (position);
            } else {
                model.select_item (position, false);
            }
        } else if (shift) {
            select_range (position);
        } else if (n_press == 2) {
            // A folder's name has already opened it
            if (hit != FileGridHit.NAME) {
                activated (position, false);
            }
        } else {
            press_done = false;
            if (!model.is_selected (position) && hit != FileGridHit.NAME) {
                select (position);
            }
        }
    }

    /** A plain click acts on release, so that it can turn into a drag instead */
    internal void release (uint button, double x, double y) {
        if (button != Gdk.BUTTON_PRIMARY || press_done) {
            return;
        }
        press_done = true;
        int position;
        var hit = hit_test (x, y, out position);
        if (position == press_position && hit == FileGridHit.NAME && press_hit == FileGridHit.NAME) {
            activated (position, false);
        }
    }

    /** A point of the grid, in a cell's coordinates */
    private Graphene.Point local (FileCell cell, double x, double y) {
        Graphene.Rect bounds = {};
        cell.compute_bounds (this, out bounds);
        return { (float) (x - bounds.origin.x), (float) (y - bounds.origin.y) };
    }

    private void grab_view () {
        var root = get_root ();
        var focus = root != null ? root.get_focus () : null;
        if (focus == null || !focus.is_ancestor (this)) {
            grid.grab_focus ();
        }
    }

    internal void on_motion (double x, double y) {
        int position;
        var hit = hit_test (x, y, out position);
        string? name = null;
        if (position >= 0 && hit != FileGridHit.HELPER) {
            var cell = cell_at (position);
            var bottom = cell.get_name_rect ();
            if (is_folder (cell) && local (cell, x, y).y < bottom.origin.y + bottom.size.height) {
                name = "pointer";
            }
        }
        set_cursor_from_name (name);
    }

    internal Gdk.ContentProvider? on_drag_prepare (Gtk.DragSource source, double x, double y) {
        int position;
        var hit = hit_test (x, y, out position);
        if (position < 0 || hit == FileGridHit.HELPER) {
            return null;
        }
        if (!model.is_selected (position)) {
            select (position);
        }
        var provider = drag_requested ();
        if (provider != null) {
            press_done = true;
            var cell = cell_at (position);
            Graphene.Rect bounds = {};
            cell.compute_bounds (this, out bounds);
            source.set_icon (new Gtk.WidgetPaintable (cell),
                             (int) (x - bounds.origin.x), (int) (y - bounds.origin.y));
        }
        return provider;
    }

    internal Gdk.DragAction on_drop_motion (double x, double y) {
        int position;
        hit_test (x, y, out position);
        var action = drop_hover (position);
        show_drop (action != 0 ? position : -1);
        return action;
    }

    private void show_drop (int position) {
        if (drop_position >= 0) {
            var cell = cell_at (drop_position);
            if (cell != null) {
                cell.remove_css_class ("drop-target");
            }
        }
        drop_position = position;
        if (position >= 0) {
            var cell = cell_at (position);
            if (cell != null) {
                cell.add_css_class ("drop-target");
            }
        }
    }

    internal void on_drop_leave () {
        show_drop (-1);
    }

    internal bool on_drop (Value value, double x, double y) {
        int position;
        hit_test (x, y, out position);
        show_drop (-1);
        return dropped (position, value);
    }

    // The rubberband. Its start is kept in content coordinates, so that it stays put while the view scrolls

    private void start_band (double x, double y, bool toggles) {
        banding = true;
        band_toggles = toggles;
        band_before = model.get_selection ().copy ();
        band_covered = new Gtk.Bitset.empty ();
        band_x = x;
        band_y = y + scrolled.vadjustment.value;
        pointer_x = x;
        pointer_y = y;
        if (!toggles) {
            unselect_all ();
        }
    }

    internal void on_drag_update (Gtk.GestureDrag gesture, double dx, double dy) {
        double x, y;
        gesture.get_start_point (out x, out y);
        update_band (x + dx, y + dy);
    }

    internal void on_drag_end (double dx, double dy) {
        stop_band ();
    }

    internal void update_band (double x, double y) {
        if (!banding) {
            return;
        }
        pointer_x = x;
        pointer_y = y;
        if (!band.visible) {
            if (Math.fabs (x - band_x) < 2 && Math.fabs (y + scrolled.vadjustment.value - band_y) < 2) {
                return;
            }
            band.visible = true;
        }

        var offset = scrolled.vadjustment.value;
        var left = double.min (band_x, x);
        var right = double.max (band_x, x);
        var top = double.min (band_y, y + offset);
        var bottom = double.max (band_y, y + offset);
        // Items that have scrolled away keep what they had; the ones that exist are looked at again
        for (uint i = 0; i < cells.length; i++) {
            var cell = cells[i];
            Graphene.Rect r = {};
            if (!cell.get_child_visible () || !cell.compute_bounds (this, out r)) {
                continue;
            }
            var position = list_items[cell].position;
            if (left < r.origin.x + r.size.width - BAND_INSET && right > r.origin.x + BAND_INSET &&
                top < r.origin.y + offset + r.size.height - BAND_INSET && bottom > r.origin.y + offset + BAND_INSET) {
                band_covered.add (position);
            } else {
                band_covered.remove (position);
            }
        }

        var selection = band_toggles ? band_before.copy () : band_covered.copy ();
        if (band_toggles) {
            selection.difference (band_covered);
        }
        var mask = new Gtk.Bitset.range (0, model.get_n_items ());
        model.set_selection (selection, mask);
        queue_allocate ();

        if ((y < 0 || y > get_height ()) && scroll_tick == 0) {
            scroll_tick = add_tick_callback (autoscroll);
        }
    }

    private bool autoscroll () {
        var beyond = pointer_y < 0 ? pointer_y : pointer_y - get_height ();
        if (!banding || (pointer_y >= 0 && pointer_y <= get_height ())) {
            scroll_tick = 0;
            return Source.REMOVE;
        }
        scrolled.vadjustment.value += beyond.clamp (-40, 40) / 2;
        return Source.CONTINUE;
    }

    internal void stop_band () {
        banding = false;
        band.visible = false;
        if (scroll_tick != 0) {
            remove_tick_callback (scroll_tick);
            scroll_tick = 0;
        }
    }

    internal bool on_wheel (Gtk.EventControllerScroll controller, double dx, double dy) {
        return wheel (dy, controller.get_current_event_state (), controller.get_unit ());
    }

    internal bool wheel (double dy, Gdk.ModifierType modifiers, Gdk.ScrollUnit unit) {
        if (Gdk.ModifierType.CONTROL_MASK in modifiers) {
            if (dy < 0) {
                zoom_in ();
            } else if (dy > 0) {
                zoom_out ();
            }
            return true;
        }
        // The list does not reach into the spare width, but the wheel should work there
        var adjustment = scrolled.vadjustment;
        adjustment.value += unit == Gdk.ScrollUnit.WHEEL ? dy * Math.pow (adjustment.page_size, 2.0 / 3.0) : dy;
        return true;
    }

    // The keyboard

    internal bool on_key (uint keyval, uint keycode, Gdk.ModifierType modifiers) {
        // Keys in the rename field are its own
        for (uint i = 0; i < cells.length; i++) {
            if (cells[i].has_css_class ("renaming")) {
                return false;
            }
        }
        return key (keyval, modifiers);
    }

    internal bool key (uint keyval, Gdk.ModifierType modifiers) {
        var control = Gdk.ModifierType.CONTROL_MASK in modifiers;
        var shift = Gdk.ModifierType.SHIFT_MASK in modifiers;
        var alt = Gdk.ModifierType.ALT_MASK in modifiers;
        var n = (int) model.get_n_items ();
        var forward = get_direction () == Gtk.TextDirection.RTL ? -1 : 1;

        if (control) {
            switch (keyval) {
                case Gdk.Key.plus:
                case Gdk.Key.equal:
                case Gdk.Key.KP_Add:
                    zoom_in ();
                    return true;
                case Gdk.Key.minus:
                case Gdk.Key.KP_Subtract:
                    zoom_out ();
                    return true;
                case Gdk.Key.@0:
                case Gdk.Key.KP_0:
                    zoom_reset ();
                    return true;
                case Gdk.Key.a:
                    select_all ();
                    return true;
                case Gdk.Key.space:
                    activate_cursor ();
                    return true;
                case Gdk.Key.Left:
                case Gdk.Key.Right:
                case Gdk.Key.Up:
                case Gdk.Key.Down:
                    return true;
                default:
                    return false;
            }
        }
        if (alt) {
            return false;
        }

        switch (keyval) {
            case Gdk.Key.Left:
            case Gdk.Key.KP_Left:
                move_cursor ((int) current - forward, shift);
                return true;
            case Gdk.Key.Right:
            case Gdk.Key.KP_Right:
                move_cursor ((int) current + forward, shift);
                return true;
            case Gdk.Key.Up:
            case Gdk.Key.KP_Up:
                if (current >= columns) {
                    move_cursor ((int) (current - columns), shift);
                }
                return true;
            case Gdk.Key.Down:
            case Gdk.Key.KP_Down:
                // Into a short last row, to its last item
                if (n > 0 && current / columns < (n - 1) / columns) {
                    move_cursor (int.min ((int) (current + columns), n - 1), shift);
                }
                return true;
            case Gdk.Key.Home:
                move_cursor (0, shift);
                return true;
            case Gdk.Key.End:
                move_cursor (n - 1, shift);
                return true;
            case Gdk.Key.Page_Up:
                move_cursor (int.max (0, (int) current - page ()), shift);
                return true;
            case Gdk.Key.Page_Down:
                move_cursor (int.min (n - 1, (int) current + page ()), shift);
                return true;
            case Gdk.Key.Return:
            case Gdk.Key.KP_Enter:
                if (n > 0 && model.is_selected (current)) {
                    activated (current, false);
                }
                return true;
            case Gdk.Key.space:
                activate_cursor ();
                return true;
            case Gdk.Key.Escape:
                unselect_all ();
                return true;
            case Gdk.Key.F2:
                if (n > 0 && model.is_selected (current)) {
                    start_rename (current);
                }
                return true;
            case Gdk.Key.Menu:
                menu_key ();
                return true;
            default:
                var character = (unichar) Gdk.keyval_to_unicode (keyval);
                if (character.isprint ()) {
                    characters_typed (character.to_string ());
                    return true;
                }
                return false;
        }
    }

    /** Space opens in a new tab if it is a folder */
    private void activate_cursor () {
        if (current < model.get_n_items () && model.is_selected (current)) {
            var item = (FileItem) model.get_item (current);
            activated (current, FileItemState.FOLDER in item.get_state ());
        }
    }

    private void menu_key () {
        var position = current < model.get_n_items () && model.is_selected (current) ? (int) current : -1;
        var cell = position >= 0 ? cell_at (position) : null;
        Graphene.Rect bounds = { { 0, 0 }, { 0, 0 } };
        if (cell != null) {
            cell.compute_bounds (this, out bounds);
        }
        context_menu_requested (position, bounds.origin.x + bounds.size.width / 2,
                                bounds.origin.y + bounds.size.height / 2);
    }

    /** As many rows as fit the view, going by the cursor's */
    private int page () {
        var cell = cell_at (current);
        var row = (cell != null ? cell.get_height () : metrics.text_y + 15 + metrics.bottom) + metrics.gap;
        return (int) (int.max (1, get_height () / row) * columns);
    }

    private void move_cursor (int position, bool extend) {
        if (position < 0 || position >= model.get_n_items ()) {
            return;
        }
        if (extend) {
            select_range (position);
        } else {
            select (position);
        }
        reveal (position);
    }

    private void select_range (uint position) {
        current = position;
        var first = uint.min (anchor, position);
        model.select_range (first, uint.max (anchor, position) - first + 1, true);
    }
}

}
