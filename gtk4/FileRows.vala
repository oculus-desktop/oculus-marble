/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** The blank row of an expanded folder that has nothing in it */
private class PlaceholderItem : GLib.Object, FileItem {
    public string get_display_name () {
        return "";
    }

    public GLib.Icon get_icon () {
        return new ThemedIcon ("text-x-generic");
    }
}

/**
 * What {@link Marble.FileList} and the columns of {@link Marble.FileColumns} share: rows of one fixed height, each
 * beginning with a {@link Marble.FileCell}, with a file manager's selection, pointer, keyboard and renaming behaviour.
 */
public abstract class FileRows : Gtk.Widget, FileView {
    private const int DEFAULT_LEVEL = 2;
    private const int SPRING_MS = 600;

    public Gtk.SelectionModel model { get; private set; }

    internal Gtk.ScrolledWindow scrolled;
    internal GenericArray<FileCell> cells = new GenericArray<FileCell> ();
    private HashTable<FileCell, Gtk.ListItem> list_items = new HashTable<FileCell, Gtk.ListItem> (null, null);
    private Rubberband band = new Rubberband ();
    private Gtk.DropTarget drop_target;

    private Object? cursor_object;
    private Object? anchor_object;
    private uint cursor_at = 0;
    private uint anchor_at = 0;

    private int press_position = -1;
    private FileHit press_hit = FileHit.BLANK;
    private bool press_done = true;

    private bool banding = false;
    private bool band_toggles;
    private double band_x;
    private double band_y;
    private double pointer_x;
    private double pointer_y;
    private Gtk.Bitset band_before;
    private uint scroll_tick = 0;

    private int drop_position = -1;
    /** The right button is down on an item, which may yet be dragged */
    private bool menu_pending = false;

    public bool single_click_open { get; set; default = true; }

    private bool _hover_marks = true;
    public bool hover_marks {
        get { return _hover_marks; }
        set {
            _hover_marks = value;
            restyle ();
        }
    }

    private bool _theme_style = false;
    public bool theme_style {
        get { return _theme_style; }
        set {
            _theme_style = value;
            if (value) {
                add_css_class ("theme-style");
            } else {
                remove_css_class ("theme-style");
            }
            restyle ();
            styled ();
        }
    }

    private bool _name_tooltips = false;
    public bool name_tooltips {
        get { return _name_tooltips; }
        set {
            _name_tooltips = value;
            restyle ();
        }
    }

    public bool renamable { get; set; default = true; }
    public bool user_zoom { get; set; default = true; }
    public bool blank_unselects { get; set; default = true; }
    public Gdk.DragAction drag_actions { get; set; default = DRAG_ACTIONS; }

    private bool _reserve_emblems = true;
    /** Whether rows without emblems keep two emblems' room free after the name, as the others do */
    public bool reserve_emblems {
        get { return _reserve_emblems; }
        set {
            _reserve_emblems = value;
            restyle ();
        }
    }
    /** Whether a right click anywhere on a row is one on its item, beside the name too */
    public bool row_is_item { get; set; default = false; }

    private Pango.EllipsizeMode _name_ellipsize = Pango.EllipsizeMode.END;
    public Pango.EllipsizeMode name_ellipsize {
        get { return _name_ellipsize; }
        set {
            _name_ellipsize = value;
            restyle ();
        }
    }

    internal int _icon_margin = 6;
    internal int _name_spacing = -1;
    internal bool row_notes = false;
    internal bool _folder_arrows = false;

    internal virtual void styled () {
    }

    internal void configure (FileCell cell) {
        cell.set_common_options (_hover_marks, _name_ellipsize, _name_tooltips, !_theme_style);
        cell.reserve_emblems = _reserve_emblems;
        cell.set_row_options (_icon_margin, _name_spacing, row_notes, _folder_arrows);
    }

    internal void restyle () {
        for (uint i = 0; i < cells.length; i++) {
            configure (cells[i]);
        }
        queue_resize ();
    }
    private uint spring = 0;

    internal EditableLabel? editor;
    private FileCell? renaming;

    private int _zoom_level = DEFAULT_LEVEL;
    /** From 0 (smallest); the number of levels is the view's */
    public int zoom_level {
        get { return _zoom_level; }
        set {
            var level = value.clamp (0, levels () - 1);
            if (level == _zoom_level) {
                return;
            }
            finish_rename (true);
            _zoom_level = level;
            for (uint i = 0; i < cells.length; i++) {
                cells[i].set_row_icon (icon_size ());
            }
            queue_resize ();
            if (model != null && model.is_selected (current)) {
                reveal (current);
            }
        }
    }

    /** Height of what stays at the top while the rows scroll */
    internal virtual int header_height () {
        return 0;
    }

    internal abstract int levels ();
    /** The view's own way of scrolling a row into sight */
    internal abstract void scroll_to (uint position);
    internal abstract FileItem item_at (uint position);

    internal int icon_size () {
        const int[] SIZES = { 16, 24, 32, 48, 64 };
        return SIZES[_zoom_level];
    }

    internal virtual int row_height () {
        return icon_size () + 6;
    }

    private const string CSS = """
        .filerows, .filerows scrolledwindow, .filerows listview, .filerows columnview, .filerows listview > row,
        .filerows listview > row > cell, .filerows treeexpander, .filerows treeexpander > indent,
        .filerows treeexpander > expander, .filerows filecell, .filerows filecell > fileicon,
        .filerows filecell > label, .filerows filecell > image {
            margin: 0; padding: 0; border: none; border-spacing: 0; min-width: 0; min-height: 0;
            box-shadow: none; outline: none; transition: none; border-radius: 0;
        }
        .filerows filecell > label, .filerows .filetext { line-height: normal; letter-spacing: 0; }
        .filerows {
            background-color: var(--bg-level-1, @base_color); color: var(--fg-color, @text_color);
        }
        .filerows scrolledwindow, .filerows columnview, .filerows listview { background: none; }
        .filerows listview > row, .filerows listview > row:hover, .filerows listview > row:backdrop {
            background: none; color: var(--fg-color, @text_color);
        }
        .filerows listview > row:selected {
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 17%, transparent);
        }
        .filerows:focus-within listview > row:selected.cursor:not(.renaming) {
            background-color: var(--selected-bg-color, @selected_bg_color);
            color: var(--selected-fg-color, @text_color);
        }
        /* The dark desktop theme's content colour and the grey of its selected rows */
        .filerows.dark-scheme { background-color: #3a3a3a; }
        .filerows.dark-scheme listview > row:selected {
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 11.7%, transparent);
        }
        .filerows filecell { color: inherit; }
        .filerows treeexpander > indent { min-width: 15px; -gtk-icon-size: 15px; }
        .filerows treeexpander > expander {
            min-width: 15px; min-height: 15px; -gtk-icon-size: 15px;
        }
        .filerows listview > row:hover filecell .icon,
        .filerows filecell.drop-target .icon { filter: brightness(1.2); }
        .filerows listview > row:hover filecell:not(.selected) .helper,
        .filerows filecell.drop-target:not(.selected) .helper { opacity: 1; filter: grayscale(1) brightness(1.35); }
        .filerows listview > row:hover filecell.file-hidden .icon {
            filter: contrast(0.5604) brightness(1.0706) brightness(1.2);
        }
        .filerows listview > row:hover filecell.no-marks:not(.drop-target) .icon { filter: none; }
        .filerows listview > row:hover filecell.no-marks.file-hidden .icon { filter: contrast(0.5604) brightness(1.0706); }
        .filerows listview > row:hover filecell.no-marks.night.file-hidden .icon {
            filter: contrast(0.885) brightness(0.678);
        }
        /* As the desktop theme's lists: a grey selection, focused or not, but on a dark theme the row the keys are on is
           accented */
        .filerows.theme-style listview > row:selected,
        .filerows.theme-style:focus-within listview > row:selected.cursor:not(.renaming) {
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 13.7%, transparent);
            color: var(--fg-color, @text_color);
        }
        .filerows > rubberband {
            background-color: alpha(@accent_color, 0.15);
            border: 1px solid alpha(@accent_color, 0.5);
            border-radius: var(--control-radius, 0.25rem);
        }
        /* A Granite application's light style has no accent among the named colours, only as a property. The desktop
           theme's band is filled and has no edge */
        .filerows:not(.dark-scheme) > rubberband {
            background-color: color-mix(in srgb, var(--accent-color, @accent_color) 15%, transparent);
            border-color: color-mix(in srgb, var(--accent-color, @accent_color) 50%, transparent);
        }
        .filerows.theme-style:not(.dark-scheme) > rubberband {
            background-color: color-mix(in srgb, var(--accent-color, @accent_color) 25%, transparent);
            border-color: transparent;
        }
        .filerows.theme-style.dark-scheme.keyed:focus-within listview > row:selected.cursor:not(.renaming):not(:backdrop) {
            color: @selected_fg_color;
            background-color: color-mix(in srgb, @selected_fg_color 14%, transparent);
        }
    """;

    private const string TOKYO_CSS = """
        .filerows.dark-scheme { background-color: @tokyo_page; }
        .filerows listview > row:selected { background-color: alpha(@tokyo_dim, 0.18); }
        .filerows > rubberband, .filerows:not(.dark-scheme) > rubberband {
            background-color: alpha(@accent_color, 0.15); border: 1px solid alpha(@accent_color, 0.5);
            border-radius: 0;
        }
    """;

    static construct {
        add_fallback_colors ();
        var display = Gdk.Display.get_default ();
        if (display != null) {
            var css = new Gtk.CssProvider ();
            css.load_from_string (CSS);
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
        Tokyo.add_rules (TOKYO_CSS);
        // The cell's own looks come with the grid's style sheet
        typeof (FileGrid).class_ref ();
    }

    /**
     * To be called before the list is given the model, so that a rename field leaves while its cell is still there
     */
    internal void watch_model (Gtk.SelectionModel model) {
        this.model = model;
        model.items_changed.connect (on_items_leaving);
    }

    private void on_items_leaving () {
        if (editor != null && position_of (renaming.item) == uint.MAX) {
            finish_rename (true);
        }
    }

    internal void init_view (Gtk.Widget view) {
        add_css_class ("filerows");
        overflow = Gtk.Overflow.HIDDEN;

        scrolled = new Gtk.ScrolledWindow () { child = view, hexpand = true, vexpand = true };
        scrolled.set_parent (this);
        band.set_parent (this);

        model.items_changed.connect (on_items_changed);
        model.selection_changed.connect (on_selection_changed);
        scrolled.vadjustment.value_changed.connect (on_scrolled);

        var click = new Gtk.GestureClick () { button = 0, propagation_phase = Gtk.PropagationPhase.CAPTURE };
        click.pressed.connect (on_pressed);
        click.released.connect (on_released);
        add_controller (click);

        var drag = new Gtk.GestureDrag () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        drag.drag_update.connect (on_drag_update);
        drag.drag_end.connect (on_drag_end);
        add_controller (drag);

        // Any button, so that the right one can drag too
        var source = new Gtk.DragSource () {
            button = 0,
            actions = source_actions (Gdk.BUTTON_PRIMARY, drag_actions),
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        source.prepare.connect (on_drag_prepare);
        add_controller (source);

        drop_target = new Gtk.DropTarget (Type.INVALID,
                                          Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK
                                          | Gdk.DragAction.ASK);
        drop_target.enter.connect (on_target_motion);
        drop_target.motion.connect (on_target_motion);
        drop_target.leave.connect (on_drop_leave);
        drop_target.drop.connect (on_target_drop);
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
        finish_rename (false);
        stop_band ();
        stop_spring ();
        if (scrolled != null) {
            model.items_changed.disconnect (on_items_changed);
            model.items_changed.disconnect (on_items_leaving);
            model.selection_changed.disconnect (on_selection_changed);
            scrolled.vadjustment.value_changed.disconnect (on_scrolled);
            release_view ();
            scrolled.unparent ();
            band.unparent ();
            scrolled = null;
        }
        base.dispose ();
    }

    /** Lets the list let go of its model, so that every cell is unbound */
    internal abstract void release_view ();

    // A view that goes from sight gives up its rename field, before the window takes the keyboard from it
    public override void unmap () {
        finish_rename (false);
        base.unmap ();
    }

    public override void unrealize () {
        stop_band ();
        stop_spring ();
        base.unrealize ();
    }

    public override Gtk.SizeRequestMode get_request_mode () {
        return Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        scrolled.measure (orientation, -1, out minimum, out natural, null, null);
        natural = int.max (natural, orientation == Gtk.Orientation.HORIZONTAL ? minimum : 600);
    }

    public override void size_allocate (int width, int height, int baseline) {
        scrolled.allocate_size ({ 0, 0, width, height }, -1);
        if (band.visible) {
            var top = band_y - scrolled.vadjustment.value + header_height ();
            var x1 = (int) double.max (0, double.min (band_x, pointer_x));
            var x2 = (int) double.min (width, double.max (band_x, pointer_x));
            var y1 = (int) double.max (header_height (), double.min (top, pointer_y));
            var y2 = (int) double.min (height + 2, double.max (top, pointer_y));
            band.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
            band.allocate_size ({ x1, y1, int.max (2, x2 - x1 + 1), int.max (2, y2 - y1 + 1) }, -1);
        }
    }

    // The rows: the subclass's factory makes the cells and tells of them here

    internal FileCell new_cell (int start, int end, int name_end) {
        var cell = new FileCell.in_row ();
        cell.editor_start = start;
        cell.editor_end = end;
        cell.name_end = name_end;
        cell.set_row_icon (icon_size ());
        configure (cell);
        return cell;
    }

    internal void cell_bound (FileCell cell, Gtk.ListItem list_item, FileItem item) {
        configure (cell);
        cell.bind (item);
        cell.selected = list_item.selected;
        list_items[cell] = list_item;
        cells.add (cell);
        list_item.notify["selected"].connect (on_item_notify);
        list_item.notify["position"].connect (on_item_notify);
        mark (cell);
    }

    internal void cell_unbound (FileCell cell, Gtk.ListItem list_item) {
        if (cell == renaming) {
            finish_rename (false);
        }
        list_item.notify["selected"].disconnect (on_item_notify);
        list_item.notify["position"].disconnect (on_item_notify);
        unmark (cell);
        cell.unbind ();
        cells.remove (cell);
        list_items.remove (cell);
    }

    internal FileCell? cell_of (Gtk.ListItem list_item) {
        for (uint i = 0; i < cells.length; i++) {
            if (list_items[cells[i]] == list_item) {
                return cells[i];
            }
        }
        return null;
    }

    private void on_item_notify (Object object, ParamSpec property) {
        var cell = cell_of ((Gtk.ListItem) object);
        if (cell != null) {
            cell.selected = ((Gtk.ListItem) object).selected;
            mark (cell);
        }
    }

    /** The row widget around a cell, which carries the selection's background */
    internal Gtk.Widget? row_of (FileCell cell) {
        for (var widget = cell.get_parent (); widget != null && widget != this; widget = widget.get_parent ()) {
            if (widget.get_css_name () == "row") {
                return widget;
            }
        }
        return null;
    }

    private void mark (FileCell cell) {
        var row = row_of (cell);
        if (row == null) {
            return;
        }
        if (list_items[cell].position == current) {
            row.add_css_class ("cursor");
        } else {
            row.remove_css_class ("cursor");
        }
    }

    private void unmark (FileCell cell) {
        var row = row_of (cell);
        if (row != null) {
            row.remove_css_class ("cursor");
            row.remove_css_class ("renaming");
        }
    }

    private void mark_all () {
        for (uint i = 0; i < cells.length; i++) {
            mark (cells[i]);
        }
    }

    public FileCell? get_cell (uint position) {
        for (uint i = 0; i < cells.length; i++) {
            if (list_items[cells[i]].position == position) {
                return cells[i];
            }
        }
        return null;
    }

    // The cursor and the anchor follow their items when the model is sorted or a folder expanded

    private uint follow (Object? object, uint position) {
        var n = model.get_n_items ();
        if (object != null && position < n && model.get_item (position) == object) {
            return position;
        }
        if (object != null) {
            for (uint i = 0; i < n; i++) {
                if (model.get_item (i) == object) {
                    return i;
                }
            }
        }
        return n == 0 ? 0 : uint.min (position, n - 1);
    }

    internal uint current {
        get {
            cursor_at = follow (cursor_object, cursor_at);
            return cursor_at;
        }
        set {
            cursor_at = value;
            cursor_object = value < model.get_n_items () ? model.get_item (value) : null;
            mark_all ();
        }
    }

    internal uint anchor {
        get {
            anchor_at = follow (anchor_object, anchor_at);
            return anchor_at;
        }
        set {
            anchor_at = value;
            anchor_object = value < model.get_n_items () ? model.get_item (value) : null;
        }
    }

    private void on_items_changed (uint position, uint removed, uint added) {
        queue_resize ();
        model_changed (removed, position, added);
    }

    internal virtual void model_changed (uint removed, uint position, uint added) {
    }

    internal virtual void on_selection_changed (uint position, uint n_items) {
        mark_all ();
    }

    // The surface every view has

    public uint[] get_selected () {
        var bitset = model.get_selection ();
        var result = new uint[(uint) bitset.get_size ()];
        for (uint i = 0; i < result.length; i++) {
            result[i] = bitset.get_nth (i);
        }
        return result;
    }

    public FileItem[] get_selected_items () {
        FileItem[] items = {};
        foreach (var position in get_selected ()) {
            var item = item_at (position);
            if (!(item is PlaceholderItem)) {
                items += item;
            }
        }
        return items;
    }

    public void select (uint position, bool only = true) {
        if (position >= model.get_n_items ()) {
            return;
        }
        current = position;
        anchor = position;
        model.select_item (position, only);
    }

    internal uint position_of (FileItem item) {
        for (uint i = 0; i < model.get_n_items (); i++) {
            if (item_at (i) == item) {
                return i;
            }
        }
        return uint.MAX;
    }

    public void select_item (FileItem item, bool only = true) {
        select (position_of (item), only);
    }

    public void select_all () {
        model.select_all ();
    }

    public void unselect_all () {
        model.unselect_all ();
    }

    public void reveal (uint position) {
        if (position < model.get_n_items ()) {
            scroll_to (position);
        }
    }

    public void reveal_item (FileItem item) {
        reveal (position_of (item));
    }

    public void zoom_reset () {
        zoom_level = DEFAULT_LEVEL;
    }

    public void set_drop_types (Type[] types) {
        drop_target.set_gtypes (types);
    }

    // Renaming

    public void rename_selected () {
        if (current < model.get_n_items () && model.is_selected (current)) {
            start_rename (current);
        }
    }

    public void start_rename (uint position) {
        var cell = get_cell (position);
        if (cell == null || cell.placeholder || !renamable) {
            return;
        }
        select (position);
        finish_rename (false);
        editor = new EditableLabel (cell.item.get_display_name ());
        renaming = cell;
        editor.committed.connect (on_committed);
        editor.cancelled.connect (on_cancelled);
        cell.set_editor (editor);
        var row = row_of (cell);
        if (row != null) {
            row.add_css_class ("renaming");
        }
        editor.start (FileItemState.FOLDER in cell.item.get_state ());
    }

    private void on_committed (string name) {
        var item = renaming.item;
        finish_rename (true);
        if (item != null && name != "" && name != item.get_display_name ()) {
            renamed (item, name);
        }
    }

    private void on_cancelled () {
        finish_rename (true);
    }

    internal void finish_rename (bool refocus) {
        if (editor == null) {
            return;
        }
        var field = editor;
        var cell = renaming;
        editor = null;
        renaming = null;
        field.committed.disconnect (on_committed);
        field.cancelled.disconnect (on_cancelled);
        var root = get_root ();
        var focus = root != null ? root.get_focus () : null;
        var had = focus != null && focus.is_ancestor (field);
        var row = row_of (cell);
        if (row != null) {
            row.remove_css_class ("renaming");
        }
        // The window is not left holding a focus widget that goes
        if (had && refocus) {
            focus_view ();
        } else if (had) {
            root.set_focus (null);
        }
        cell.set_editor (null);
    }

    /** Gives the keyboard to the rows */
    public void focus_view () {
        if (!scrolled.child.grab_focus ()) {
            focusable = true;
            base.grab_focus ();
        }
    }

    // The pointer

    /** The row at a height of the view, or -1 */
    private int position_at (double y) {
        if (y < header_height ()) {
            return -1;
        }
        var content = y - header_height () + scrolled.vadjustment.value;
        var position = (int) Math.floor (content / row_height ());
        return position < model.get_n_items () ? position : -1;
    }

    public FileHit hit_test (double x, double y, out int position) {
        position = position_at (y);
        if (position < 0) {
            return FileHit.BLANK;
        }
        var cell = get_cell (position);
        Graphene.Rect bounds = {};
        if (cell == null || cell.placeholder || !cell.compute_bounds (this, out bounds)) {
            return FileHit.ROW;
        }
        Graphene.Point point = { (float) (x - bounds.origin.x), (float) (y - bounds.origin.y) };
        if (cell.get_helper_rect ().contains_point (point)) {
            return FileHit.HELPER;
        }
        if (cell.get_icon_rect ().contains_point (point)) {
            return FileHit.ICON;
        }
        if (cell.get_name_rect ().contains_point (point)) {
            return FileHit.NAME;
        }
        return is_expander (cell, point) ? FileHit.EXPANDER : FileHit.ROW;
    }

    internal virtual bool is_expander (FileCell cell, Graphene.Point point) {
        return false;
    }

    private bool is_folder (int position) {
        return position >= 0 && FileItemState.FOLDER in item_at (position).get_state ();
    }

    private static bool on_item (FileHit hit) {
        return hit == FileHit.ICON || hit == FileHit.NAME;
    }

    /** A folder's icon or name was clicked, or a drag rested on it */
    internal virtual void open_folder (uint position) {
        activated (item_at (position), false);
    }

    internal virtual void toggle_expanded (uint position) {
    }

    /** Whether the second click of a double click on a folder's icon or name is still to open it */
    internal virtual bool reactivates_folder () {
        return false;
    }

    private bool in_chrome (double x, double y) {
        for (var widget = pick (x, y, Gtk.PickFlags.DEFAULT); widget != null && widget != this;
             widget = widget.get_parent ()) {
            if (widget is Gtk.Scrollbar) {
                return true;
            }
        }
        return y < header_height ();
    }

    private void on_pressed (Gtk.GestureClick gesture, int n_press, double x, double y) {
        if (press (gesture.get_current_button (), n_press, x, y, gesture.get_current_event_state ())) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        }
    }

    private void on_released (Gtk.GestureClick gesture, int n_press, double x, double y) {
        release (gesture.get_current_button (), x, y);
        // The list's own rows would select again on a click with a modifier, undoing what the press did. Claimed only
        // now, so that a band may still be dragged out
        var modifiers = gesture.get_current_event_state ();
        if ((modifiers & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) != 0) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        }
    }

    /** Returns whether nothing else is to see this press */
    internal bool press (uint button, int n_press, double x, double y, Gdk.ModifierType modifiers) {
        press_done = true;
        // The keyboard's row is shown as such until the pointer is used again alone; a click with a key held counts as
        // the keyboard's, as GTK shows the focus then
        if ((modifiers & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) != 0) {
            add_css_class ("keyed");
        } else {
            remove_css_class ("keyed");
        }
        if (in_chrome (x, y)) {
            return false;
        }
        int position;
        var hit = hit_test (x, y, out position);
        press_position = position;
        press_hit = hit;

        if (editor != null) {
            Graphene.Rect bounds = {};
            editor.compute_bounds (this, out bounds);
            if (bounds.contains_point ({ (float) x, (float) y })) {
                return false;
            }
            editor.commit ();
        }
        focus_view ();

        var control = Gdk.ModifierType.CONTROL_MASK in modifiers;
        var shift = Gdk.ModifierType.SHIFT_MASK in modifiers;

        menu_pending = false;
        if (button == Gdk.BUTTON_SECONDARY) {
            if (on_item (hit) || hit == FileHit.HELPER || (row_is_item && hit == FileHit.ROW && position >= 0)) {
                if (!model.is_selected (position)) {
                    select (position);
                }
                if (on_item (hit) && drags ()) {
                    menu_pending = true;
                    return false;
                }
                context_menu_requested (item_at (position), x, y);
            } else {
                if (blank_unselects) {
                    unselect_all ();
                }
                context_menu_requested (null, x, y);
            }
            return true;
        }
        if (button == Gdk.BUTTON_MIDDLE) {
            if (on_item (hit) && is_folder (position)) {
                middle_clicked (item_at (position));
            }
            return true;
        }
        if (button != Gdk.BUTTON_PRIMARY) {
            return false;
        }
        if (position < 0) {
            start_band (x, y, control);
        } else if (hit == FileHit.EXPANDER) {
            toggle_expanded (position);
            return true;
        } else if (hit == FileHit.HELPER || control) {
            // A band may start in a row with Ctrl too, toggling against what was selected before
            if (hit == FileHit.ROW) {
                start_band (x, y, true, true);
            }
            current = position;
            anchor = position;
            if (model.is_selected (position)) {
                model.unselect_item (position);
            } else {
                model.select_item (position, false);
            }
        } else if (shift) {
            select_range (position);
        } else if (n_press == 2) {
            // The first click on a folder's icon or name has opened it already
            if (!single_click_open && is_folder (position) && on_item (hit)) {
                open_folder (position);
            } else if (!is_folder (position) || !on_item (hit) || reactivates_folder ()) {
                activated (item_at (position), false);
            }
        } else {
            press_done = false;
            current = position;
            anchor = position;
            if (!model.is_selected (position)) {
                select (position);
            }
            if (hit == FileHit.ROW) {
                start_band (x, y, false, true);
            }
        }
        return false;
    }

    internal void release (uint button, double x, double y) {
        if (button == Gdk.BUTTON_SECONDARY && menu_pending) {
            menu_pending = false;
            context_menu_requested (item_at (press_position), x, y);
            return;
        }
        if (button != Gdk.BUTTON_PRIMARY || press_done) {
            return;
        }
        press_done = true;
        int position;
        var hit = hit_test (x, y, out position);
        if (single_click_open && position == press_position && on_item (hit) && on_item (press_hit)
            && is_folder (position)) {
            open_folder (position);
        }
    }

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        follow_scheme (this);
    }

    /** Whether items can be dragged out at all */
    internal virtual bool drags () {
        return Signal.has_handler_pending (this, Signal.lookup ("drag-requested", typeof (FileView)), 0, false);
    }

    private void on_motion (Gtk.EventControllerMotion controller, double x, double y) {
        motion (x, y);
    }

    internal void motion (double x, double y) {
        int position;
        var hit = hit_test (x, y, out position);
        set_cursor_from_name (single_click_open && on_item (hit) && is_folder (position) ? "pointer" : null);
    }

    internal Gdk.ContentProvider? on_drag_prepare (Gtk.DragSource source, double x, double y) {
        int position;
        var hit = hit_test (x, y, out position);
        if (!on_item (hit)) {
            return null;
        }
        if (!model.is_selected (position)) {
            select (position);
        }
        var button = source.get_current_button ();
        if (button == Gdk.BUTTON_MIDDLE) {
            return null;
        }
        source.actions = source_actions (button, drag_actions);
        var provider = drag_requested ();
        if (provider != null) {
            menu_pending = false;
            press_done = true;
            var cell = get_cell (position);
            var icon = Gtk.IconTheme.get_for_display (get_display ()).lookup_by_gicon (
                cell.item.get_icon (), 32, scale_factor, get_direction (), 0);
            source.set_icon (icon, 16, 16);
        }
        return provider;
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
        int position;
        hit_test (x, y, out position);
        var action = drop_hover (position < 0 ? null : item_at (position), offered, x, y, state);
        action = asked (action, offered);
        show_drop (action != 0 ? position : -1);
        return action;
    }

    private void show_drop (int position) {
        if (position == drop_position) {
            return;
        }
        if (drop_position >= 0 && get_cell (drop_position) != null) {
            get_cell (drop_position).remove_css_class ("drop-target");
        }
        stop_spring ();
        drop_position = position;
        if (position >= 0 && get_cell (position) != null) {
            get_cell (position).add_css_class ("drop-target");
            if (is_folder (position)) {
                spring = Timeout.add (SPRING_MS, spring_open);
            }
        }
    }

    private bool spring_open () {
        spring = 0;
        if (drop_position >= 0 && drop_position < model.get_n_items ()) {
            open_folder (drop_position);
        }
        return Source.REMOVE;
    }

    private void stop_spring () {
        if (spring != 0) {
            Source.remove (spring);
            spring = 0;
        }
    }

    internal void on_drop_leave () {
        show_drop (-1);
    }

    internal bool on_drop (Value value, double x, double y,
                           Gdk.DragAction offered = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                           Gdk.ModifierType state = 0) {
        int position;
        hit_test (x, y, out position);
        show_drop (-1);
        return dropped (position < 0 ? null : item_at (position), value, offered, x, y, state);
    }

    // The rubberband. Its start is kept in content coordinates, so that it stays put while the view scrolls

    private void start_band (double x, double y, bool toggles, bool from_row = false) {
        banding = true;
        band_toggles = toggles;
        band_before = model.get_selection ().copy ();
        band_x = x;
        band_y = y - header_height () + scrolled.vadjustment.value;
        pointer_x = x;
        pointer_y = y;
        if (!toggles && !from_row && blank_unselects) {
            unselect_all ();
        }
    }

    private void on_drag_update (Gtk.GestureDrag gesture, double dx, double dy) {
        double x, y;
        gesture.get_start_point (out x, out y);
        update_band (x + dx, y + dy);
        // The row the band began in has a click of its own, which would select it alone on release
        if (band.visible) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        }
    }

    private void on_drag_end (double dx, double dy) {
        stop_band ();
    }

    internal void update_band (double x, double y) {
        if (!banding) {
            return;
        }
        pointer_x = x;
        pointer_y = y;
        var content = y - header_height () + scrolled.vadjustment.value;
        if (!band.visible) {
            if (Math.fabs (x - band_x) < 4 && Math.fabs (content - band_y) < 4) {
                return;
            }
            band.visible = true;
            press_done = true;
        }

        var covered = new Gtk.Bitset.empty ();
        var n = (int) model.get_n_items ();
        var first = (int) Math.floor (double.max (0, double.min (band_y, content)) / row_height ());
        var last = int.min (n - 1, (int) Math.floor (double.max (band_y, content) / row_height ()));
        if (double.max (band_y, content) >= 0 && first <= last) {
            covered.add_range (first, last - first + 1);
        }
        var selection = covered;
        if (band_toggles) {
            selection = band_before.copy ();
            selection.difference (covered);
        }
        model.set_selection (selection, new Gtk.Bitset.range (0, n));
        queue_allocate ();

        if ((y < header_height () || y > get_height ()) && scroll_tick == 0) {
            scroll_tick = add_tick_callback (autoscroll);
        }
    }

    private bool autoscroll () {
        var top = header_height ();
        var beyond = pointer_y < top ? pointer_y - top : pointer_y - get_height ();
        if (!banding || (pointer_y >= top && pointer_y <= get_height ())) {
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

    private void on_scrolled () {
        if (banding) {
            update_band (pointer_x, pointer_y);
        }
    }

    private bool on_wheel (Gtk.EventControllerScroll controller, double dx, double dy) {
        return wheel (dy, controller.get_current_event_state ());
    }

    /** Ctrl and the wheel zoom; the rest is the list's */
    internal bool wheel (double dy, Gdk.ModifierType modifiers) {
        if (!user_zoom || !(Gdk.ModifierType.CONTROL_MASK in modifiers)) {
            return false;
        }
        if (dy < 0) {
            zoom_in ();
        } else if (dy > 0) {
            zoom_out ();
        }
        return true;
    }

    // The keyboard

    private bool on_key (uint keyval, uint keycode, Gdk.ModifierType modifiers) {
        // Keys in the rename field are its own
        return editor == null && key (keyval, modifiers);
    }

    /** Right (or, right to left, Left) when `into` is true; the other arrow when it is false */
    internal virtual void step (bool into) {
    }

    internal bool key (uint keyval, Gdk.ModifierType modifiers) {
        var control = Gdk.ModifierType.CONTROL_MASK in modifiers;
        var shift = Gdk.ModifierType.SHIFT_MASK in modifiers;
        var rtl = get_direction () == Gtk.TextDirection.RTL;
        var n = (int) model.get_n_items ();
        var cursor = (int) current;
        var none = model.get_selection ().is_empty ();

        if (control) {
            if (!user_zoom && is_zoom_key (keyval)) {
                return false;
            }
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
                default:
                    return false;
            }
        }
        if (Gdk.ModifierType.ALT_MASK in modifiers) {
            return false;
        }

        if ((keyval >= Gdk.Key.Home && keyval <= Gdk.Key.End) || (keyval >= Gdk.Key.KP_Home && keyval <= Gdk.Key.KP_End)) {
            add_css_class ("keyed");
        }
        var per_page = int.max (1, (int) scrolled.vadjustment.page_size / row_height () - 2);
        switch (keyval) {
            case Gdk.Key.Up:
            case Gdk.Key.KP_Up:
                move_cursor (none ? 0 : cursor - 1, shift && !none);
                return true;
            case Gdk.Key.Down:
            case Gdk.Key.KP_Down:
                move_cursor (none ? 0 : cursor + 1, shift && !none);
                return true;
            case Gdk.Key.Left:
            case Gdk.Key.KP_Left:
                step (rtl);
                return true;
            case Gdk.Key.Right:
            case Gdk.Key.KP_Right:
                step (!rtl);
                return true;
            case Gdk.Key.Home:
                move_cursor (0, shift);
                return true;
            case Gdk.Key.End:
                move_cursor (n - 1, shift);
                return true;
            case Gdk.Key.Page_Up:
                page_to (int.max (0, cursor - per_page), shift);
                return true;
            case Gdk.Key.Page_Down:
                page_to (int.min (n - 1, cursor + per_page), shift);
                return true;
            case Gdk.Key.Return:
            case Gdk.Key.KP_Enter:
                activate_return ();
                return true;
            case Gdk.Key.space:
                activate_cursor ();
                return true;
            case Gdk.Key.Escape:
                unselect_all ();
                return true;
            case Gdk.Key.F2:
                if (!renamable) {
                    return false;
                }
                rename_selected ();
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

    internal bool cursor_selected () {
        return current < model.get_n_items () && model.is_selected (current);
    }

    internal virtual void activate_return () {
        if (cursor_selected () && !(item_at (current) is PlaceholderItem)) {
            activated (item_at (current), false);
        }
    }

    /** Space opens in a new tab if it is a folder */
    private void activate_cursor () {
        if (cursor_selected () && !(item_at (current) is PlaceholderItem)) {
            activated (item_at (current), is_folder ((int) current));
        }
    }

    private void menu_key () {
        var item = cursor_selected () ? item_at (current) : null;
        var cell = item != null ? get_cell (current) : null;
        Graphene.Rect bounds = { { 0, 0 }, { 0, 0 } };
        if (cell != null) {
            cell.compute_bounds (this, out bounds);
        }
        context_menu_requested (item, bounds.origin.x + bounds.size.width / 2,
                                bounds.origin.y + bounds.size.height / 2);
    }

    private void page_to (int position, bool extend) {
        move_cursor (position, extend);
        // A page on, the cursor's row is at the top
        scrolled.vadjustment.value = position * row_height ();
    }

    internal void move_cursor (int position, bool extend) {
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
        var from = anchor;
        current = position;
        var first = uint.min (from, position);
        model.select_range (first, uint.max (from, position) - first + 1, true);
    }
}

}
