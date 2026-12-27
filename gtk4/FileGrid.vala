/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/**
 * The icon view of a folder: a {@link Gtk.GridView} of {@link Marble.FileCell}s with a file manager's selection, pointer
 * and keyboard behaviour. The application supplies the selection model, whose items are {@link Marble.FileItem}s, and
 * does whatever touches files: opening, menus, renaming, dropping.
 */
public class FileGrid : Gtk.Widget, FileView {
    private const int DEFAULT_LEVEL = 1;
    /** How far inside a cell the rubberband has to reach to take it */
    private const int BAND_INSET = 6;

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
            metrics = metrics_for (level);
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
    private FileHit press_hit = FileHit.BLANK;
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
    internal EditableLabel? editor;
    private FileCell? renaming;
    private uint reveal_tick = 0;
    private uint fade = 0;
    private uint reveal_position = 0;
    private int reveal_frames = 0;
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

    private Pango.EllipsizeMode _name_ellipsize = Pango.EllipsizeMode.END;
    public Pango.EllipsizeMode name_ellipsize {
        get { return _name_ellipsize; }
        set {
            _name_ellipsize = value;
            restyle ();
        }
    }

    private int _name_lines = 5;
    /** The most lines a name takes */
    public int name_lines {
        get { return _name_lines; }
        set {
            _name_lines = int.max (1, value);
            restyle ();
        }
    }

    private bool _compact = false;
    /** Cells little wider than their icons, spaced as the desktop theme's grids are */
    public bool compact {
        get { return _compact; }
        set {
            _compact = value;
            metrics = metrics_for (_zoom_level);
            restyle ();
        }
    }

    private bool _fill_columns = false;
    /**
     * With {@link compact}: the columns share the whole width, and a cell's hover and selection fill its column but
     * for the gap. Names are 6px under the icon and wrapped 10px short of the narrowest tile
     */
    public bool fill_columns {
        get { return _fill_columns; }
        set {
            _fill_columns = value;
            metrics = metrics_for (_zoom_level);
            restyle ();
        }
    }

    private bool _tooltips_on_name = false;
    /** With {@link name_tooltips}: whether one shows only with the pointer on the name, not anywhere on the cell */
    public bool tooltips_on_name {
        get { return _tooltips_on_name; }
        set {
            _tooltips_on_name = value;
            restyle ();
        }
    }

    /** What a drag out of the view offers. With ask among them, the right button offers only that */
    public Gdk.DragAction drag_actions { get; set; default = DRAG_ACTIONS; }

    private bool filling () {
        return _compact && _fill_columns;
    }

    private FileMetrics metrics_for (int level) {
        return !_compact ? FileMetrics.for_level (level)
               : _fill_columns ? FileMetrics.fill_for_level (level) : FileMetrics.compact_for_level (level);
    }

    private void configure (FileCell cell) {
        cell.set_common_options (_hover_marks, _name_ellipsize, _name_tooltips, !_theme_style);
        cell.set_grid_options (_compact, _name_lines, filling ());
        cell.tooltip_on_name = _tooltips_on_name;
        cell.margin_end = filling () ? metrics.gap : 0;
    }

    private void restyle () {
        for (uint i = 0; i < cells.length; i++) {
            configure (cells[i]);
        }
        queue_resize ();
    }

    class construct {
        set_css_name ("filegrid");
    }

    private const string TOKYO_CSS = """
        filegrid, filegrid.dark-scheme { background-color: @tokyo_page; }
        filegrid > rubberband, filegrid:not(.dark-scheme) > rubberband {
            background-color: alpha(@accent_color, 0.15); border: 1px solid alpha(@accent_color, 0.5);
            border-radius: 0;
        }
        filegrid filecell, filegrid.theme-style filecell { border-radius: 0; }
        filegrid.theme-style filecell:hover:not(.selected) { background-color: alpha(@tokyo_dim, 0.08); }
        filegrid filecell.selected, filegrid:focus-within filecell.selected:not(.renaming) {
            background-color: alpha(@tokyo_dim, 0.18); color: @text_color;
        }
    """;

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
        Tokyo.add_rules (TOKYO_CSS);
    }

    private const string FALLBACK_COLORS = """
        @define-color base_color @view_bg_color;
        @define-color text_color @view_fg_color;
        @define-color selected_bg_color alpha(@accent_bg_color, 0.25);
        @define-color selected_fg_color @view_fg_color;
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
        filegrid.dark-scheme { background-color: #3a3a3a; }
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
        filegrid filecell.selected { background-color: color-mix(in srgb, var(--fg-color, @text_color) 15%, transparent); }
        /* A selection made with the pointer on an item stays grey until the keys or the band take over */
        filegrid:focus-within:not(.pointed) filecell.selected:not(.renaming) {
            background-color: var(--selected-bg-color, @selected_bg_color);
        }
        filecell .helper { opacity: 0; }
        filecell.selected .helper { opacity: 1; }
        filecell:hover:not(.selected) .helper,
        filecell.drop-target:not(.selected) .helper { opacity: 1; filter: grayscale(1) brightness(1.35); }
        filecell:hover .icon,
        filecell.drop-target .icon { filter: brightness(1.2); }
        /* A Granite application's light style has no accent among the named colours, only as a property */
        filegrid:not(.dark-scheme) > rubberband {
            background-color: color-mix(in srgb, var(--accent-color, @accent_color) 15%, transparent);
            border-color: color-mix(in srgb, var(--accent-color, @accent_color) 50%, transparent);
        }
        filegrid.theme-style:not(.dark-scheme) > rubberband {
            background-color: color-mix(in srgb, var(--accent-color, @accent_color) 25%, transparent);
            border-color: transparent;
        }
        filegrid.theme-style filecell { border-radius: 6px; }
        /* The theme's grids have no line at an edge there is more beyond */
        filegrid.theme-style scrolledwindow > undershoot { background: none; box-shadow: none; border: none; }
        filegrid.theme-style filecell:hover:not(.selected) {
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 10%, transparent);
        }
        filegrid.theme-style filecell.selected,
        filegrid.theme-style:focus-within filecell.selected:not(.renaming) {
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 13.7%, transparent);
        }
        filegrid.theme-style.menu filecell.selected:not(.renaming):not(:backdrop),
        filegrid.theme-style:focus-within filecell.selected:not(.renaming):not(:backdrop) {
            color: var(--selected-fg-color, @selected_fg_color);
            background-color: color-mix(in srgb, var(--selected-fg-color, @selected_fg_color) 13.7%, transparent);
        }
        filegrid.theme-style.dark-scheme.menu filecell.selected:not(.renaming):not(:backdrop),
        filegrid.theme-style.dark-scheme:focus-within filecell.selected:not(.renaming):not(:backdrop) {
            background-color: color-mix(in srgb, var(--selected-fg-color, @selected_fg_color) 14%, transparent);
        }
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

        // Before the list hears of it, so that a rename field leaves while its cell is still there
        model.items_changed.connect (on_items_leaving);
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
        stop_reveal ();
        if (scrolled != null) {
            model.items_changed.disconnect (on_items_changed);
            model.items_changed.disconnect (on_items_leaving);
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

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        follow_scheme (this);
    }

    /** The types a drop may carry. Until this is called, nothing can be dropped */
    public void set_drop_types (Type[] types) {
        drop_target.set_gtypes (types);
    }

    public FileItem[] get_selected_items () {
        FileItem[] items = {};
        foreach (var position in get_selected ()) {
            items += item_at (position);
        }
        return items;
    }

    public void select_item (FileItem item, bool only = true) {
        select (position_of (item), only);
    }

    public void reveal_item (FileItem item) {
        reveal (position_of (item));
    }

    public void rename_selected () {
        if (current < model.get_n_items () && model.is_selected (current)) {
            start_rename (current);
        }
    }

    private FileItem item_at (uint position) {
        return (FileItem) model.get_item (position);
    }

    private uint position_of (FileItem item) {
        for (uint i = 0; i < model.get_n_items (); i++) {
            if (model.get_item (i) == item) {
                return i;
            }
        }
        return uint.MAX;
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
    // A view that goes from sight gives up its rename field, before the window takes the keyboard from it
    public override void unmap () {
        finish_rename (false);
        base.unmap ();
    }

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
        if (cell == null || !renamable) {
            return;
        }
        select (position);
        finish_rename (false);
        editor = new EditableLabel (cell.item.get_display_name (), true);
        renaming = cell;
        editor.committed.connect (on_committed);
        editor.cancelled.connect (on_cancelled);
        cell.set_editor (editor);
        editor.start (is_folder (cell));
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

    /** Takes the rename field away, and gives the view the keyboard back if it had it */
    private void finish_rename (bool refocus) {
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
        // The window is not left holding a focus widget that goes
        if (had && refocus) {
            grid.grab_focus ();
        } else if (had) {
            root.set_focus (null);
        }
        cell.set_editor (null);
    }

    /** What is at a point of the grid; position is -1 for blank space */
    public FileHit hit_test (double x, double y, out int position) {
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
                return FileHit.HELPER;
            }
            if (is_folder (cell) && cell.get_name_rect ().contains_point (point)) {
                return FileHit.NAME;
            }
            return cell.get_icon_rect ().contains_point (point) ? FileHit.ICON : FileHit.CELL;
        }
        return FileHit.BLANK;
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
        configure (cell);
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
        configure (cell);
        cell.bind ((FileItem) list_item.item);
        cell.selected = list_item.selected;
        list_items[cell] = list_item;
        cells.add (cell);
        set_margins (cell, list_item.position);
    }

    private void on_unbind (Object object) {
        var cell = (FileCell) ((Gtk.ListItem) object).child;
        if (cell == renaming) {
            finish_rename (false);
        }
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
        var top = position < columns ? metrics.margin : 0;
        var bottom = position >= last_row ? metrics.margin : metrics.gap;
        if (cell.margin_top != top) {
            cell.margin_top = top;
        }
        if (cell.margin_bottom != bottom) {
            cell.margin_bottom = bottom;
        }
    }

    private void on_items_leaving () {
        if (editor != null && position_of (renaming.item) == uint.MAX) {
            finish_rename (true);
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
        minimum = metrics.cell + 2 * metrics.margin;
        natural = orientation == Gtk.Orientation.HORIZONTAL ? 808 : 600;
    }

    public override void size_allocate (int width, int height, int baseline) {
        var pitch = metrics.cell + metrics.gap;
        columns = (uint) int.max (1, (width - 2 * metrics.margin + metrics.gap) / pitch);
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
        if (filling ()) {
            pitch = int.max (pitch, (width - 2 * metrics.margin + metrics.gap) / (int) columns);
        }

        // The list shares its width among the columns, so it is made exactly as wide as they are
        var span = (int) columns * pitch;
        var x = get_direction () == Gtk.TextDirection.RTL ? width - metrics.margin - span : metrics.margin;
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
        menu_pending = false;

        // Clicks in the rename field are its own
        var cell = position >= 0 ? cell_at (position) : null;
        if (cell != null && cell.has_css_class ("renaming") && cell.get_editor_rect ().contains_point (local (cell, x, y))) {
            return;
        }
        // A press anywhere else gives the new name
        if (editor != null) {
            editor.commit ();
        }
        grab_view ();
        remove_css_class ("menu");
        if (position >= 0) {
            add_css_class ("pointed");
        } else {
            remove_css_class ("pointed");
        }

        var control = Gdk.ModifierType.CONTROL_MASK in modifiers;
        var shift = Gdk.ModifierType.SHIFT_MASK in modifiers;

        if (button == Gdk.BUTTON_SECONDARY) {
            if (position < 0) {
                if (blank_unselects) {
                    unselect_all ();
                }
            } else if (!model.is_selected (position)) {
                select (position);
            }
            if (position >= 0 && hit != FileHit.HELPER
                && Signal.has_handler_pending (this, Signal.lookup ("drag-requested", typeof (FileView)), 0, false)) {
                menu_pending = true;
            } else {
                ask_menu (position, x, y);
            }
        } else if (button == Gdk.BUTTON_MIDDLE) {
            if (hit == FileHit.NAME) {
                middle_clicked (item_at (position));
            }
        } else if (button != Gdk.BUTTON_PRIMARY) {
            return;
        } else if (position < 0) {
            start_band (x, y, control);
        } else if (hit == FileHit.HELPER || control) {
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
            if (hit != FileHit.NAME || !single_click_open) {
                activated (item_at (position), false);
            }
        } else {
            press_done = false;
            if (!model.is_selected (position) && (hit != FileHit.NAME || !single_click_open)) {
                select (position);
            }
        }
    }

    // An item's menu may take the keyboard to a popover: the item stays accented while it is up, and until the view
    // has the keyboard back or is pressed again
    private void ask_menu (int position, double x, double y) {
        if (position >= 0) {
            add_css_class ("menu");
        }
        context_menu_requested (position < 0 ? null : item_at (position), x, y);
    }

    public override void state_flags_changed (Gtk.StateFlags previous) {
        base.state_flags_changed (previous);
        if ((get_state_flags () & Gtk.StateFlags.FOCUS_WITHIN) != 0 && (previous & Gtk.StateFlags.FOCUS_WITHIN) == 0) {
            remove_css_class ("menu");
        }
    }

    /** A plain click acts on release, so that it can turn into a drag instead */
    internal void release (uint button, double x, double y) {
        if (button == Gdk.BUTTON_SECONDARY && menu_pending) {
            menu_pending = false;
            ask_menu (press_position, x, y);
            return;
        }
        if (button != Gdk.BUTTON_PRIMARY || press_done) {
            return;
        }
        press_done = true;
        int position;
        var hit = hit_test (x, y, out position);
        if (single_click_open && position == press_position && hit == FileHit.NAME && press_hit == FileHit.NAME) {
            activated (item_at (position), false);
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
        if (position >= 0 && hit != FileHit.HELPER) {
            var cell = cell_at (position);
            var bottom = cell.get_name_rect ();
            if (single_click_open && is_folder (cell) && local (cell, x, y).y < bottom.origin.y + bottom.size.height) {
                name = "pointer";
            }
        }
        set_cursor_from_name (name);
    }

    internal Gdk.ContentProvider? on_drag_prepare (Gtk.DragSource source, double x, double y) {
        int position;
        var hit = hit_test (x, y, out position);
        if (position < 0 || hit == FileHit.HELPER) {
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
            var cell = cell_at (position);
            Graphene.Rect bounds = {};
            cell.compute_bounds (this, out bounds);
            source.set_icon (new Gtk.WidgetPaintable (cell),
                             (int) (x - bounds.origin.x), (int) (y - bounds.origin.y));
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

    internal bool on_drop (Value value, double x, double y,
                           Gdk.DragAction offered = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                           Gdk.ModifierType state = 0) {
        int position;
        hit_test (x, y, out position);
        show_drop (-1);
        return dropped (position < 0 ? null : item_at (position), value, offered, x, y, state);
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
        if (!toggles && blank_unselects) {
            unselect_all ();
        }
    }

    internal void on_drag_update (Gtk.GestureDrag gesture, double dx, double dy) {
        double x, y;
        gesture.get_start_point (out x, out y);
        update_band (x + dx, y + dy);
        // A cell the band began in has a click of its own, which would select it alone on release
        if (band.visible) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        }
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
        if (user_zoom && Gdk.ModifierType.CONTROL_MASK in modifiers) {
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
        // A modifier held for the next click is not a use of the keys
        if (keyval < Gdk.Key.Shift_L || keyval > Gdk.Key.Hyper_R) {
            remove_css_class ("pointed");
        }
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
                    activated (item_at (current), false);
                }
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
            var item = item_at (current);
            activated (item, FileItemState.FOLDER in item.get_state ());
        }
    }

    private void menu_key () {
        var position = current < model.get_n_items () && model.is_selected (current) ? (int) current : -1;
        var cell = position >= 0 ? cell_at (position) : null;
        Graphene.Rect bounds = { { 0, 0 }, { 0, 0 } };
        if (cell != null) {
            cell.compute_bounds (this, out bounds);
        }
        ask_menu (position, bounds.origin.x + bounds.size.width / 2, bounds.origin.y + bounds.size.height / 2);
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
