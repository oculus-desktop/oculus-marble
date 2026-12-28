/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** What to show beside the columns when one file is selected, or null for nothing */
public delegate Gtk.Widget? FilePreviewFunc (FileItem item);

/** One folder of a {@link Marble.FileColumns} */
internal class FileColumn : FileRows {
    public FileItem? folder;
    public int width = 276;
    private Gtk.ListView view;

    private FileItem? opened;

    /** The item whose folder the next column shows: its icon is the open one */
    public void set_opened (FileItem? item) {
        opened = item;
        for (uint i = 0; i < cells.length; i++) {
            cells[i].set_open (cells[i].item == item);
        }
    }

    public signal void open_requested (FileItem item);
    public signal void left ();
    public signal void picked ();
    public signal void selected_changed ();

    public FileColumn (FileItem? folder, GLib.ListModel items, Gtk.Sorter sorter) {
        Object ();
        this.folder = folder;
        row_notes = true;
        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (on_setup);
        factory.bind.connect (on_bind);
        factory.unbind.connect (on_unbind);
        var selection = new Gtk.MultiSelection (new Gtk.SortListModel (items, sorter));
        view = new Gtk.ListView (null, factory);
        watch_model (selection);
        view.model = selection;
        init_view (view);
        scrolled.hscrollbar_policy = Gtk.PolicyType.NEVER;
    }

    // The handler that says what is dragged is the whole view's
    internal override bool drags () {
        var view = get_ancestor (typeof (FileColumns));
        return view != null && Signal.has_handler_pending (view, Signal.lookup ("drag-requested", typeof (FileView)),
                                                          0, false);
    }

    internal override int levels () {
        return 4;
    }

    internal override void scroll_to (uint position) {
        view.scroll_to (position, Gtk.ListScrollFlags.NONE, null);
    }

    internal override void release_view () {
        view.model = null;
    }

    internal override FileItem item_at (uint position) {
        return (FileItem) model.get_item (position);
    }

    private void on_setup (Object object) {
        var list_item = (Gtk.ListItem) object;
        list_item.child = new_cell (6, 46, 46);
        list_item.selectable = false;
        list_item.activatable = false;
    }

    private void on_bind (Object object) {
        var list_item = (Gtk.ListItem) object;
        var cell = (FileCell) list_item.child;
        cell.set_open (list_item.item == opened);
        cell_bound (cell, list_item, (FileItem) list_item.item);
    }

    private void on_unbind (Object object) {
        var list_item = (Gtk.ListItem) object;
        cell_unbound ((FileCell) list_item.child, list_item);
    }

    internal override void on_selection_changed (uint position, uint n_items) {
        base.on_selection_changed (position, n_items);
        picked ();
        selected_changed ();
    }

    internal override void model_changed (uint removed, uint position, uint added) {
        picked ();
    }

    internal override bool reactivates_folder () {
        return true;
    }

    internal override void open_folder (uint position) {
        open_requested (item_at (position));
    }

    private bool cursor_folder () {
        return cursor_selected () && FileItemState.FOLDER in item_at (current).get_state ();
    }

    internal override void step (bool into) {
        if (!into) {
            left ();
        } else if (cursor_folder ()) {
            open_requested (item_at (current));
        }
    }

    internal override void activate_return () {
        if (cursor_folder ()) {
            open_requested (item_at (current));
        } else {
            base.activate_return ();
        }
    }
}

/** Puts the columns side by side, with what goes with them; the work is the view's */
private class ColumnLayout : Gtk.LayoutManager {
    private weak FileColumns view;

    public ColumnLayout (FileColumns view) {
        this.view = view;
    }

    public override Gtk.SizeRequestMode get_request_mode (Gtk.Widget widget) {
        return Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Widget widget, Gtk.Orientation orientation, int for_size, out int minimum,
                                  out int natural, out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        minimum = natural = view != null ? view.measure_strip (orientation) : 0;
    }

    public override void allocate (Gtk.Widget widget, int width, int height, int baseline) {
        if (view != null) {
            view.allocate_strip (width, height);
        }
    }
}

/**
 * The column view of a folder: a column for each folder from the root to the deepest one opened, side by side and
 * scrolling sideways, and beside them whatever the application shows for one selected file.
 */
public class FileColumns : Gtk.Widget, FileView {
    private const int MIN_WIDTH = 110;
    /** How near a separator the pointer takes hold of it */
    private const int GRAB = 3;

    /** The deepest open folder changed; null is the root */
    public signal void folder_opened (FileItem? folder);

    /** The selection of a column changed; folder is that column's, null for the root's */
    public signal void selection_changed (FileItem? folder);

    private bool _hover_marks = true;
    public bool hover_marks {
        get { return _hover_marks; }
        set {
            _hover_marks = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].hover_marks = value;
            }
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
            for (uint i = 0; i < columns.length; i++) {
                columns[i].theme_style = value;
            }
        }
    }

    private bool _name_tooltips = false;
    public bool name_tooltips {
        get { return _name_tooltips; }
        set {
            _name_tooltips = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].name_tooltips = value;
            }
        }
    }

    private bool _renamable = true;
    public bool renamable {
        get { return _renamable; }
        set {
            _renamable = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].renamable = value;
            }
        }
    }

    private bool _user_zoom = true;
    public bool user_zoom {
        get { return _user_zoom; }
        set {
            _user_zoom = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].user_zoom = value;
            }
        }
    }

    private Gdk.DragAction _drag_actions = DRAG_ACTIONS;
    public Gdk.DragAction drag_actions {
        get { return _drag_actions; }
        set {
            _drag_actions = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].drag_actions = value;
            }
        }
    }

    private bool _blank_unselects = true;
    public bool blank_unselects {
        get { return _blank_unselects; }
        set {
            _blank_unselects = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].blank_unselects = value;
            }
        }
    }

    private bool _row_is_item = false;
    /** Whether a right click anywhere on a row is one on its item, beside the name too */
    public bool row_is_item {
        get { return _row_is_item; }
        set {
            _row_is_item = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].row_is_item = value;
            }
        }
    }

    private Pango.EllipsizeMode _name_ellipsize = Pango.EllipsizeMode.END;
    public Pango.EllipsizeMode name_ellipsize {
        get { return _name_ellipsize; }
        set {
            _name_ellipsize = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].name_ellipsize = value;
            }
        }
    }

    private int _column_width = 276;
    /** How wide a column is made; the user may drag one wider or narrower */
    public int column_width {
        get { return _column_width; }
        set {
            _column_width = int.max (MIN_WIDTH, value);
            for (uint i = 0; i < columns.length; i++) {
                columns[i].width = _column_width;
            }
            strip.queue_resize ();
        }
    }

    private bool _folder_arrows = false;
    /** An arrow at the end of each folder's row */
    public bool folder_arrows {
        get { return _folder_arrows; }
        set {
            _folder_arrows = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i]._folder_arrows = value;
                columns[i].restyle ();
            }
        }
    }

    private int _icon_margin = 6;
    /** From the start of a row to its icon */
    public int icon_margin {
        get { return _icon_margin; }
        set {
            _icon_margin = int.max (0, value);
            for (uint i = 0; i < columns.length; i++) {
                columns[i]._icon_margin = _icon_margin;
                columns[i].restyle ();
            }
        }
    }

    private int _name_spacing = -1;
    /** From a row's icon to its name; -1 for what goes with the icon's size */
    public int name_spacing {
        get { return _name_spacing; }
        set {
            _name_spacing = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i]._name_spacing = value;
                columns[i].restyle ();
            }
        }
    }

    private bool _single_click_open = true;
    public bool single_click_open {
        get { return _single_click_open; }
        set {
            _single_click_open = value;
            for (uint i = 0; i < columns.length; i++) {
                columns[i].single_click_open = value;
            }
        }
    }

    /**
     * Shown in place of the column of a folder that has nothing in it, over all the room that is left; "" leaves such a
     * folder an ordinary column with nothing in it
     */
    public string empty_text { get; set; default = "This folder is empty"; }

    private FileChildrenFunc children;
    private Gtk.Sorter order;
    private FolderOrder folder_order = new FolderOrder ();
    private FilePreviewFunc? preview;
    private Type[] drop_types = {};
    internal GenericArray<FileColumn> columns = new GenericArray<FileColumn> ();
    private GenericArray<Gtk.Separator> separators = new GenericArray<Gtk.Separator> ();
    internal Gtk.ScrolledWindow scrolled;
    private Gtk.Box strip;
    private Gtk.Label empty = new Gtk.Label (null);
    internal Gtk.Widget? pane;
    private FileItem? pane_item;
    private Gtk.Separator pane_separator = new Gtk.Separator (Gtk.Orientation.VERTICAL);
    private int pane_width = 0;
    private int active = 0;
    private int dragged = -1;
    private int drag_width = 0;
    private uint follow_tick = 0;
    private int follow_frames = 0;

    /** Whether folders come before files; otherwise all sort by name together */
    public bool folders_first {
        get { return folder_order.first; }
        set { folder_order.first = value; }
    }

    private int _zoom_level = 2;
    public int zoom_level {
        get { return _zoom_level; }
        set {
            _zoom_level = value.clamp (0, 3);
            for (uint i = 0; i < columns.length; i++) {
                columns[i].zoom_level = _zoom_level;
            }
        }
    }

    class construct {
        set_css_name ("filecolumns");
    }

    private const string CSS = """
        filecolumns, filecolumns scrolledwindow, filecolumns viewport {
            margin: 0; padding: 0; border: none; box-shadow: none; border-radius: 0;
        }
        filecolumns { background-color: var(--bg-level-2, @theme_bg_color); }
        filecolumns viewport { background: none; }
        filecolumns:not(.theme-style) separator {
            min-width: 1px; margin: 0; padding: 0;
            background: color-mix(in srgb, black 29%, var(--bg-level-1, @base_color));
        }
        filecolumns label.empty {
            background-color: var(--bg-level-1, @base_color); font-size: 16pt; font-weight: 300;
        }
        filecolumns.dark-scheme { background-color: #333333; }
        filecolumns.dark-scheme:not(.theme-style) separator { background: #151515; }
        filecolumns.theme-style.dark-scheme { background-color: #3a3a3a; }
        filecolumns.dark-scheme label.empty { background-color: #3a3a3a; }
        /* The sideways indicator is a thin line over what is shown, thicker under the pointer to be taken hold of */
        filecolumns > scrolledwindow > scrollbar.horizontal,
        filecolumns > scrolledwindow > scrollbar.horizontal > range,
        filecolumns > scrolledwindow > scrollbar.horizontal > range > trough {
            margin: 0; padding: 0; border: none; outline: none; box-shadow: none; background: none;
            min-width: 0; min-height: 0;
        }
        filecolumns > scrolledwindow > scrollbar.horizontal > range { padding: 0 6px 2px; }
        filecolumns > scrolledwindow > scrollbar.horizontal > range > trough > slider {
            margin: 0; padding: 0; border: none; outline: none; box-shadow: none; border-radius: 99px;
            min-width: 40px; min-height: 4px;
            background-color: color-mix(in srgb, var(--fg-color, @text_color) 60%, transparent);
        }
        filecolumns > scrolledwindow > scrollbar.horizontal.hovering > range > trough > slider,
        filecolumns > scrolledwindow > scrollbar.horizontal.dragging > range > trough > slider { min-height: 8px; }
    """;

    private const string TOKYO_CSS = """
        filecolumns, filecolumns.dark-scheme { background-color: @tokyo_page; }
        filecolumns separator, filecolumns:not(.theme-style) separator { background: @tokyo_line; }
        filecolumns label.empty { background-color: @tokyo_page; color: @tokyo_dim; }
        filecolumns > scrolledwindow > scrollbar.horizontal > range > trough > slider { border-radius: 0; }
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
    }

    public FileColumns (GLib.ListModel root, owned FileChildrenFunc children, Gtk.Sorter? name_sorter = null) {
        Object ();
        this.children = (owned) children;
        var sorter = new Gtk.MultiSorter ();
        sorter.append (folder_order.make ());
        sorter.append (name_sorter ?? FileList.by_name ());
        order = sorter;
        push (null, root);
    }

    construct {
        overflow = Gtk.Overflow.HIDDEN;
        hexpand = vexpand = true;
        strip = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        strip.layout_manager = new ColumnLayout (this);
        var viewport = new Gtk.Viewport (null, null) {
            child = strip, scroll_to_focus = false, hscroll_policy = Gtk.ScrollablePolicy.NATURAL
        };
        scrolled = new Gtk.ScrolledWindow () { vscrollbar_policy = Gtk.PolicyType.NEVER, child = viewport };
        scrolled.set_parent (this);

        empty.add_css_class ("empty");
        empty.can_target = false;
        empty.wrap = true;
        empty.justify = Gtk.Justification.CENTER;
        bind_property ("empty-text", empty, "label", BindingFlags.SYNC_CREATE);
        strip.append (empty);
        strip.append (pane_separator);
        empty.set_child_visible (false);
        pane_separator.set_child_visible (false);

        var drag = new Gtk.GestureDrag () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        drag.drag_begin.connect (on_drag_begin);
        drag.drag_update.connect (on_drag_update);
        strip.add_controller (drag);
        var motion = new Gtk.EventControllerMotion () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        motion.motion.connect (on_motion);
        strip.add_controller (motion);
    }

    public override void dispose () {
        stop_following ();
        if (scrolled != null) {
            set_pane (null, null);
            truncate (0);
            empty.unparent ();
            pane_separator.unparent ();
            scrolled.unparent ();
            scrolled = null;
        }
        base.dispose ();
    }

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        follow_scheme (this);
    }

    public override void unrealize () {
        stop_following ();
        base.unrealize ();
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        minimum = 1;
        natural = orientation == Gtk.Orientation.HORIZONTAL ? 808 : 600;
    }

    public override void size_allocate (int width, int height, int baseline) {
        scrolled.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
        scrolled.allocate_size ({ 0, 0, width, height }, -1);
    }

    /** Shows another folder, in a single column */
    public void set_root (GLib.ListModel root) {
        set_pane (null, null);
        truncate (0);
        push (null, root);
        folder_opened (null);
    }

    /** What to show for one selected file, at the far side of the view */
    public void set_preview (owned FilePreviewFunc? preview) {
        this.preview = (owned) preview;
        pane_item = null;
        update_pane ();
    }

    /** The folder of the column the keyboard is in; null is the root */
    public FileItem? folder {
        get { return active_column ().folder; }
    }

    internal FileColumn active_column () {
        var root = get_root ();
        var focus = root != null ? root.get_focus () : null;
        for (uint i = 0; i < columns.length; i++) {
            if (focus != null && (focus == columns[i] || focus.is_ancestor (columns[i]))) {
                active = (int) i;
            }
        }
        active = active.clamp (0, (int) columns.length - 1);
        return columns[active];
    }

    private void push (FileItem? folder, GLib.ListModel items) {
        var column = new FileColumn (folder, items, order);
        column.zoom_level = _zoom_level;
        column.width = _column_width;
        column.hover_marks = _hover_marks;
        column.theme_style = _theme_style;
        column.name_ellipsize = _name_ellipsize;
        column.name_tooltips = _name_tooltips;
        column.renamable = _renamable;
        column.user_zoom = _user_zoom;
        column.blank_unselects = _blank_unselects;
        column.drag_actions = _drag_actions;
        column.row_is_item = _row_is_item;
        column._icon_margin = _icon_margin;
        column._name_spacing = _name_spacing;
        column._folder_arrows = _folder_arrows;
        column.single_click_open = _single_click_open;
        column.set_drop_types (drop_types);
        column.activated.connect (on_activated);
        column.context_menu_requested.connect (on_menu);
        column.middle_clicked.connect (on_middle);
        column.characters_typed.connect (on_typed);
        column.renamed.connect (on_renamed);
        column.drag_requested.connect (on_drag_requested);
        column.drop_hover.connect (on_drop_hover);
        column.dropped.connect (on_dropped);
        column.open_requested.connect (on_open);
        column.left.connect (on_left);
        column.picked.connect (on_picked);
        column.selected_changed.connect (on_column_selection);
        var separator = new Gtk.Separator (Gtk.Orientation.VERTICAL);
        // Under the message for an empty folder
        column.insert_before (strip, empty);
        separator.insert_before (strip, empty);
        if (columns.length > 0) {
            columns[columns.length - 1].set_opened (folder);
        }
        columns.add (column);
        separators.add (separator);
        relayout ();
    }

    /** Takes away the columns from the n-th on */
    private void truncate (uint n) {
        while (columns.length > n) {
            var column = columns[columns.length - 1];
            var separator = separators[separators.length - 1];
            column.picked.disconnect (on_picked);
            column.selected_changed.disconnect (on_column_selection);
            column.open_requested.disconnect (on_open);
            column.left.disconnect (on_left);
            columns.remove_index (columns.length - 1);
            separators.remove_index (separators.length - 1);
            var root = get_root ();
            var focus = root != null ? root.get_focus () : null;
            var had = focus != null && (focus == column || focus.is_ancestor (column));
            column.unparent ();
            separator.unparent ();
            if (columns.length > 0) {
                columns[columns.length - 1].set_opened (null);
            }
            if (had && n > 0) {
                columns[n - 1].focus_view ();
                active = (int) n - 1;
            }
        }
        if (scrolled != null && strip.get_parent () != null) {
            strip.queue_resize ();
        }
    }

    private int index_of (FileColumn column) {
        for (uint i = 0; i < columns.length; i++) {
            if (columns[i] == column) {
                return (int) i;
            }
        }
        return -1;
    }

    private void on_open (FileColumn column, FileItem item) {
        var index = index_of (column);
        var items = children (item);
        if (index < 0 || items == null) {
            return;
        }
        set_pane (null, null);
        column.select_item (item);
        truncate (index + 1);
        push (item, items);
        keep_keyed (column, columns[index + 1]);
        columns[index + 1].focus_view ();
        active = index + 1;
        folder_opened (item);
    }

    private void on_left (FileColumn column) {
        var index = index_of (column);
        if (index <= 0) {
            return;
        }
        // The keyboard goes to the parent at once
        keep_keyed (column, columns[index - 1]);
        columns[index - 1].focus_view ();
        active = index - 1;
        truncate (index);
        update_pane ();
        folder_opened (columns[index - 1].folder);
    }

    // The keys carry the look of their row from column to column
    private static void keep_keyed (FileColumn from, FileColumn to) {
        if (from.has_css_class ("keyed")) {
            to.add_css_class ("keyed");
        }
    }

    private void on_column_selection (FileColumn column) {
        selection_changed (column.folder);
    }

    /**
     * Opens the column of a folder that is shown in one of the columns, closing any deeper ones, and puts the keyboard
     * there. False when no column shows the item or it has no children.
     */
    public bool open_folder (FileItem item) {
        if (!(FileItemState.FOLDER in item.get_state ())) {
            return false;
        }
        for (int i = (int) columns.length - 1; i >= 0; i--) {
            var model = columns[i].model;
            for (uint j = 0; j < model.get_n_items (); j++) {
                if (model.get_item (j) != item) {
                    continue;
                }
                if (i + 1 < columns.length && columns[i + 1].folder == item) {
                    columns[i + 1].focus_view ();
                    active = i + 1;
                } else {
                    on_open (columns[i], item);
                }
                return i + 1 < columns.length && columns[i + 1].folder == item;
            }
        }
        return false;
    }

    /** Closes the column the keyboard is in and any deeper, as Left does. False in the first column */
    public bool go_to_parent () {
        var column = active_column ();
        if (index_of (column) <= 0) {
            return false;
        }
        on_left (column);
        return true;
    }

    /** A column's selection changed: what was opened from it may no longer go with it */
    private void on_picked (FileColumn column) {
        var index = index_of (column);
        if (index < 0) {
            return;
        }
        if (index + 1 < columns.length) {
            var selected = column.get_selected_items ();
            if (selected.length != 1 || selected[0] != columns[index + 1].folder) {
                truncate (index + 1);
                folder_opened (column.folder);
            }
        }
        update_pane ();
        relayout ();
    }

    private void update_pane () {
        FileItem? item = null;
        if (columns.length > 0) {
            var selected = columns[columns.length - 1].get_selected_items ();
            if (selected.length == 1 && !(FileItemState.FOLDER in selected[0].get_state ())) {
                item = selected[0];
            }
        }
        if (item != pane_item) {
            set_pane (item, item != null && preview != null ? preview (item) : null);
        }
    }

    private void set_pane (FileItem? item, Gtk.Widget? widget) {
        if (pane != null) {
            pane.unparent ();
        }
        pane = widget;
        pane_item = item;
        pane_width = 0;
        pane_separator.set_child_visible (widget != null);
        if (widget != null) {
            widget.insert_before (strip, pane_separator);
            relayout ();
        }
        strip.queue_resize ();
    }

    // Layout

    private bool is_empty (uint index) {
        return empty_text != "" && index + 1 == columns.length && columns[index].model.get_n_items () == 0;
    }

    // One pixel in the file manager's look; the theme's own may take more
    private int line_width (Gtk.Widget separator) {
        if (!_theme_style) {
            return 1;
        }
        int natural;
        separator.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
        return int.max (1, natural);
    }

    private int pane_size () {
        int natural;
        pane.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
        return int.max (natural, pane_width);
    }

    internal int measure_strip (Gtk.Orientation orientation) {
        if (orientation == Gtk.Orientation.VERTICAL) {
            return 1;
        }
        var total = 0;
        for (uint i = 0; i < columns.length; i++) {
            total += is_empty (i) ? columns[i].width : columns[i].width + line_width (separators[i]);
        }
        return pane != null ? total + pane_size () : total;
    }

    private void put (Gtk.Widget child, int x, int width, int total, int height) {
        child.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
        var at = get_direction () == Gtk.TextDirection.RTL ? total - x - width : x;
        child.allocate_size ({ at, 0, width, height }, -1);
    }

    internal void allocate_strip (int width, int height) {
        var x = 0;
        var nothing = false;
        for (uint i = 0; i < columns.length; i++) {
            var alone = is_empty (i);
            var size = alone ? int.max (columns[i].width, width - x) : columns[i].width;
            put (columns[i], x, size, width, height);
            separators[i].set_child_visible (!alone);
            if (alone) {
                nothing = true;
                put (empty, x, size, width, height);
            } else {
                put (separators[i], x + size, line_width (separators[i]), width, height);
            }
            x += size + (alone ? 0 : line_width (separators[i]));
        }
        empty.set_child_visible (nothing);
        if (pane != null) {
            var size = pane_size ();
            var at = int.max (x, width - size);
            // Right after the last column, that column's line is the pane's too
            pane_separator.set_child_visible (at > x);
            if (at > x) {
                put (pane_separator, at - 1, 1, width, height);
            }
            put (pane, at, size, width, height);
        }
    }

    /** Lays the columns out again and, over the next frames, scrolls to the newest */
    private void relayout () {
        strip.queue_resize ();
        if (follow_tick == 0 && get_realized ()) {
            follow_tick = add_tick_callback (follow_end);
        }
        follow_frames = 0;
    }

    private bool follow_end () {
        var adjustment = scrolled.hadjustment;
        adjustment.value = get_direction () == Gtk.TextDirection.RTL ? 0 : adjustment.upper - adjustment.page_size;
        if (++follow_frames < 3) {
            return Source.CONTINUE;
        }
        follow_tick = 0;
        return Source.REMOVE;
    }

    private void stop_following () {
        if (follow_tick != 0) {
            remove_tick_callback (follow_tick);
            follow_tick = 0;
        }
    }

    // Separators

    /** The column whose separator is at x of the strip; the number of columns for the pane's; -1 for none */
    internal int separator_at (double x) {
        for (uint i = 0; i < separators.length; i++) {
            Graphene.Rect bounds = {};
            if (separators[i].get_child_visible () && separators[i].compute_bounds (strip, out bounds)
                && x >= bounds.origin.x - GRAB && x <= bounds.origin.x + 1 + GRAB) {
                return (int) i;
            }
        }
        Graphene.Rect edge = {};
        if (pane != null && pane_separator.compute_bounds (strip, out edge)
            && x >= edge.origin.x - GRAB && x <= edge.origin.x + 1 + GRAB) {
            return (int) columns.length;
        }
        return -1;
    }

    private void on_drag_begin (Gtk.GestureDrag gesture, double x, double y) {
        if (begin_resize (x)) {
            gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        } else {
            gesture.set_state (Gtk.EventSequenceState.DENIED);
        }
    }

    internal bool begin_resize (double x) {
        dragged = separator_at (x);
        if (dragged < 0) {
            return false;
        }
        drag_width = dragged < columns.length ? columns[dragged].width : pane.get_width ();
        return true;
    }

    private void on_drag_update (Gtk.GestureDrag gesture, double dx, double dy) {
        // The strip does not move while its separators are dragged, so the offset is the pointer's
        resize (dx);
    }

    internal void resize (double dx) {
        if (dragged < 0) {
            return;
        }
        var delta = get_direction () == Gtk.TextDirection.RTL ? -dx : dx;
        if (dragged < columns.length) {
            columns[dragged].width = int.max (MIN_WIDTH, drag_width + (int) delta);
        } else if (pane != null) {
            pane_width = drag_width - (int) delta;
        }
        strip.queue_resize ();
    }

    private void on_motion (double x, double y) {
        strip.set_cursor_from_name (separator_at (x) >= 0 ? "col-resize" : null);
    }

    // What the columns report

    private void on_activated (FileView column, FileItem item, bool new_tab) {
        activated (item, new_tab);
    }

    private void on_menu (FileView column, FileItem? item, double x, double y) {
        Graphene.Point point = {};
        column.compute_point (this, { (float) x, (float) y }, out point);
        active = index_of ((FileColumn) column);
        context_menu_requested (item, point.x, point.y);
    }

    private void on_middle (FileView column, FileItem item) {
        middle_clicked (item);
    }

    private void on_typed (FileView column, string text) {
        characters_typed (text);
    }

    private void on_renamed (FileView column, FileItem item, string name) {
        renamed (item, name);
    }

    private Gdk.ContentProvider? on_drag_requested (FileView column) {
        return drag_requested ();
    }

    private Gdk.DragAction on_drop_hover (FileView column, FileItem? item, Gdk.DragAction offered, double x, double y,
                                          Gdk.ModifierType state) {
        Graphene.Point point = {};
        column.compute_point (this, { (float) x, (float) y }, out point);
        return drop_hover (item, offered, point.x, point.y, state);
    }

    private bool on_dropped (FileView column, FileItem? item, Value value, Gdk.DragAction offered, double x, double y,
                             Gdk.ModifierType state) {
        Graphene.Point point = {};
        column.compute_point (this, { (float) x, (float) y }, out point);
        return dropped (item, value, offered, point.x, point.y, state);
    }

    // The surface every view has, which is the focused column's

    public void zoom_reset () {
        zoom_level = 2;
    }

    public FileItem[] get_selected_items () {
        return active_column ().get_selected_items ();
    }

    public void select_item (FileItem item, bool only = true) {
        active_column ().select_item (item, only);
    }

    public void select_all () {
        active_column ().select_all ();
    }

    public void unselect_all () {
        active_column ().unselect_all ();
    }

    public void reveal_item (FileItem item) {
        active_column ().reveal_item (item);
    }

    public void rename_selected () {
        active_column ().rename_selected ();
    }

    public void set_drop_types (Type[] types) {
        drop_types = types;
        for (uint i = 0; i < columns.length; i++) {
            columns[i].set_drop_types (types);
        }
    }

    /** Sorts every column again, after items have changed in ways that move them */
    public void resort () {
        order.changed (Gtk.SorterChange.DIFFERENT);
    }

    /** Gives the keyboard to the column that had it */
    public void focus_view () {
        active_column ().focus_view ();
    }
}

}
