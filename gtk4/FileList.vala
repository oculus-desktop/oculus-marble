/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** The items in a folder, or null if the item is not one. Called when a folder's row is shown */
public delegate GLib.ListModel? FileChildrenFunc (FileItem item);

/** What a column of a {@link Marble.FileList} says about an item */
public delegate string FileTextFunc (FileItem item);

/** A folder's items, or one blank one while it has none */
private class ChildModel : GLib.Object, GLib.ListModel {
    private GLib.ListModel source;
    private PlaceholderItem placeholder = new PlaceholderItem ();
    private uint count;

    public ChildModel (GLib.ListModel source) {
        this.source = source;
        count = source.get_n_items ();
        source.items_changed.connect (on_changed);
    }

    public override void dispose () {
        source.items_changed.disconnect (on_changed);
        base.dispose ();
    }

    private void on_changed (uint position, uint removed, uint added) {
        var before = count;
        count = source.get_n_items ();
        if (before == 0 || count == 0) {
            items_changed (0, uint.max (1, before), uint.max (1, count));
        } else {
            items_changed (position, removed, added);
        }
    }

    public Type get_item_type () {
        return typeof (FileItem);
    }

    public uint get_n_items () {
        return uint.max (1, source.get_n_items ());
    }

    public Object? get_item (uint position) {
        if (source.get_n_items () == 0) {
            return position == 0 ? placeholder : null;
        }
        return source.get_item (position);
    }
}

/** Makes the tree's child models. The tree holds it, so it must not hold the view */
private class Children : GLib.Object {
    private FileChildrenFunc func;

    public Children (owned FileChildrenFunc func) {
        this.func = (owned) func;
    }

    public GLib.ListModel? create (Object object) {
        var item = (FileItem) object;
        if (!(FileItemState.FOLDER in item.get_state ())) {
            return null;
        }
        var model = func (item);
        return model != null ? new ChildModel (model) : null;
    }
}

/** The cell of a text column */
private class TextCell : Gtk.Widget {
    private Gtk.Label label = new Gtk.Label (null);
    private weak ListColumn column;
    private FileItem? item;

    public TextCell (ListColumn column) {
        this.column = column;
        layout_manager = new Gtk.BinLayout ();
        label.add_css_class ("filetext");
        label.xalign = column.align_end ? 1 : 0;
        label.ellipsize = Pango.EllipsizeMode.END;
        // The column's width is set; the text does not add to it
        label.max_width_chars = 1;
        label.hexpand = true;
        label.margin_start = column.margin_start;
        label.set_parent (this);
    }

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        hint_text (label, column == null || column.hinted);
    }

    public override void system_setting_changed (Gtk.SystemSetting setting) {
        base.system_setting_changed (setting);
        hint_text (label, column == null || column.hinted);
    }

    public override void map () {
        hint_text (label, column == null || column.hinted);
        base.map ();
    }

    public override void dispose () {
        unbind ();
        if (label != null) {
            label.unparent ();
            label = null;
        }
        base.dispose ();
    }

    public void bind (FileItem item) {
        unbind ();
        this.item = item;
        item.changed.connect (on_item_changed);
        column.margin_changed.connect (on_margin);
        on_margin ();
        refresh ();
    }

    public void unbind () {
        if (item != null) {
            item.changed.disconnect (on_item_changed);
            if (column != null) {
                column.margin_changed.disconnect (on_margin);
            }
            item = null;
        }
    }

    private void on_margin () {
        label.margin_start = column.margin_start;
        label.margin_end = column.margin_end;
        hint_text (label, column.hinted);
    }

    private void on_item_changed () {
        refresh ();
        column.text_changed ();
    }

    private void refresh () {
        label.label = (item is PlaceholderItem) ? "" : column.text_of (item);
    }
}

/** A column of text beside the names */
private class ListColumn : GLib.Object {
    public Gtk.ColumnViewColumn column;
    public bool align_end;
    public int min_width;
    /** Set before {@link margin_end}, which tells of it too */
    public bool hinted = true;
    /** Set by the application: the width is then left as it, or the user, has it */
    public bool pinned = false;
    /** Set before {@link margin_end}, which tells of both */
    public int margin_start = 3;
    private int _margin_end = 15;
    public int margin_end {
        get { return _margin_end; }
        set {
            _margin_end = value;
            margin_changed ();
        }
    }
    public signal void margin_changed ();
    /** A shown item changed, so the widest text may be another */
    public signal void text_changed ();
    public int widest = 0;
    private long longest = 0;
    private FileTextFunc func;

    public ListColumn (string title, owned FileTextFunc func, Gtk.Sorter? sorter, bool align_end, int min_width) {
        this.func = (owned) func;
        this.align_end = align_end;
        this.min_width = min_width;
        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (on_setup);
        factory.bind.connect (on_bind);
        factory.unbind.connect (on_unbind);
        column = new Gtk.ColumnViewColumn (title, factory) { sorter = sorter };
    }

    /** The text without white space around it: a padded one would widen the column by what cannot be seen */
    public string text_of (FileItem item) {
        var text = func (item);
        int start = 0, end = text.length;
        unichar c;
        for (int next = 0; text.get_next_char (ref next, out c) && c.isspace ();) {
            start = next;
        }
        for (int before = end; end > start && text.get_prev_char (ref before, out c) && c.isspace ();) {
            end = before;
        }
        return text.substring (start, end - start);
    }

    public void forget () {
        widest = 0;
        longest = 0;
    }

    /** Takes an item into account. Only texts about as long as the longest so far are worth measuring */
    public void consider (FileItem item, Gtk.Widget widget) {
        var text = text_of (item);
        long length = text.char_count ();
        if (length + 2 < longest) {
            return;
        }
        longest = long.max (longest, length);
        int width;
        hint_text (widget, hinted);
        widget.create_pango_layout (text).get_pixel_size (out width, null);
        widest = int.max (widest, width);
    }

    private void on_setup (Object object) {
        ((Gtk.ListItem) object).child = new TextCell (this);
    }

    private void on_bind (Object object) {
        var list_item = (Gtk.ListItem) object;
        var row = (Gtk.TreeListRow) list_item.item;
        ((TextCell) list_item.child).bind ((FileItem) row.item);
    }

    private void on_unbind (Object object) {
        ((TextCell) ((Gtk.ListItem) object).child).unbind ();
    }
}

/** Puts folders before files while asked to */
private class FolderOrder {
    private bool _first = true;
    // Weak: the sorter holds this, for its comparison
    private weak Gtk.Sorter? sorter;

    /** The sorter, for the caller to keep; made once */
    public Gtk.Sorter make () {
        var made = new Gtk.CustomSorter (compare);
        sorter = made;
        return made;
    }

    public bool first {
        get { return _first; }
        set {
            if (_first != value) {
                _first = value;
                if (sorter != null) {
                    sorter.changed (Gtk.SorterChange.DIFFERENT);
                }
            }
        }
    }

    private int compare (void* a, void* b) {
        return _first ? (int) (FileItemState.FOLDER in ((FileItem) b).get_state ())
                        - (int) (FileItemState.FOLDER in ((FileItem) a).get_state ()) : 0;
    }
}

/**
 * The list view of a folder: rows with a name column, in which folders expand in place, and columns of text that the
 * application adds. Clicking a column's title sorts by it; folders stay before files. The application supplies the
 * items and their children, and does whatever touches files.
 */
public class FileList : FileRows {
    private const int HEADER = 25;
    private const int NAME_MIN = 180;
    private const int INDENT = 15;

    private Gtk.TreeListModel tree;
    private Gtk.ColumnView view;
    private Gtk.ColumnViewColumn name_column;
    private Gtk.MultiSorter order = new Gtk.MultiSorter ();
    private FolderOrder folder_order = new FolderOrder ();
    /** The folders whose rows are expanded */
    private HashTable<Gtk.TreeListRow, FileItem> expanded = new HashTable<Gtk.TreeListRow, FileItem> (null, null);

    /** A folder's row was expanded, or collapsed: by the user, the application, or by going away */
    public signal void expanded_changed (FileItem item, bool expanded);

    /** Whether folders come before files; otherwise all sort by the sorted column together */
    public bool folders_first {
        get { return folder_order.first; }
        set { folder_order.first = value; }
    }
    private GenericArray<ListColumn> columns = new GenericArray<ListColumn> ();
    private HashTable<Gtk.TreeListRow, Gtk.ListItem> rows = new HashTable<Gtk.TreeListRow, Gtk.ListItem> (null, null);
    private bool setting_width = false;
    /** The texts are to be measured again before the columns are next given their widths */
    private bool stale_widths = false;
    private bool sorting = false;
    private unowned Gtk.ColumnViewColumn? sorted_column = null;
    private Gtk.SortType sorted_direction = Gtk.SortType.ASCENDING;

    /** A click on a title changed the sorting; column is null for the names', as in {@link sort_by} */
    public signal void sort_changed (Gtk.ColumnViewColumn? column, Gtk.SortType direction);
    /** The name column's width once the user has set it */
    internal int name_width = 0;

    /**
     * @param root the folder's items
     * @param name_sorter how names compare, or null for a comparison without regard to case
     */
    public FileList (GLib.ListModel root, owned FileChildrenFunc children, Gtk.Sorter? name_sorter = null,
                     string name_title = "Filename") {
        Object ();
        var nodes = new Children ((owned) children);
        tree = new Gtk.TreeListModel (root, false, false, nodes.create);

        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (on_setup);
        factory.bind.connect (on_bind);
        factory.unbind.connect (on_unbind);

        var row_factory = new Gtk.SignalListItemFactory ();
        row_factory.setup.connect (on_row_setup);

        view = new Gtk.ColumnView (null) { reorderable = false, row_factory = row_factory };
        name_column = new Gtk.ColumnViewColumn (name_title, factory) {
            sorter = name_sorter ?? by_name (),
            resizable = true,
            fixed_width = NAME_MIN
        };
        view.append_column (name_column);
        name_column.notify["fixed-width"].connect (on_name_width);

        order.append (folder_order.make ());
        order.append (view.sorter);
        var sorted = new Gtk.SortListModel (tree, new Gtk.TreeListRowSorter (order));
        var selection = new Gtk.MultiSelection (sorted);
        watch_model (selection);
        view.model = selection;
        view.sort_by_column (name_column, Gtk.SortType.ASCENDING);
        sorted_column = name_column;
        view.sorter.changed.connect (on_sorter_changed);

        init_view (view);
        spread_titles (view.get_first_child ());
        tree.items_changed.connect (on_tree_changed);
        tree.items_changed.connect (on_rows_changed);
        on_tree_changed (0, 0, tree.get_n_items ());
    }

    static construct {
        add_fallback_colors ();
        var display = Gdk.Display.get_default ();
        if (display != null) {
            var css = new Gtk.CssProvider ();
            css.load_from_string (HEADER_CSS);
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 2);
            Tokyo.add_rules (TOKYO_HEADER_CSS);
        }
    }

    private const string TOKYO_HEADER_CSS = """
        .filerows columnview > header, .filerows columnview > header > button {
            background: @tokyo_page; box-shadow: none; border-color: @tokyo_line; color: @tokyo_dim;
        }
        .filerows columnview > header > button:hover { background: alpha(@tokyo_dim, 0.08); }
        .filerows columnview > header > button sort-indicator { color: @tokyo_dim; }
    """;

    // Granite says nothing about column views, so their headers get its colours here
    private const string HEADER_CSS = """
        .filerows:not(.theme-style) columnview > header {
            margin: 0; padding: 0; border: none; border-radius: 0;
            background: var(--bg-level-2, @theme_bg_color);
            box-shadow: 0 1px 3px alpha(black, 0.09);
        }
        .filerows:not(.theme-style) columnview > header > button {
            margin: 0; padding: 4px 7px 4px 7px; min-height: 15px; min-width: 0;
            border: none; border-radius: 0; box-shadow: none; outline: none; transition: none;
            border-left: none; border-bottom: 1px solid var(--border-color, @borders);
            border-right: 1px solid var(--border-color, @borders);
            background: none; color: color-mix(in srgb, var(--fg-color, @text_color) 80%, transparent);
            font-weight: bold; line-height: normal; letter-spacing: 0;
        }
        .filerows:not(.theme-style) columnview > header > button:hover, .filerows:not(.theme-style) columnview > header > button:active {
            background: none;
        }
        .filerows.dark-scheme:not(.theme-style) columnview > header { background: #444444; }
        .filerows.dark-scheme:not(.theme-style) columnview > header > button {
            color: #dadada; background-image: linear-gradient(#474747, #414141);
            border-bottom-color: #242424; border-right-color: #232323; border-left-color: #232323;
            box-shadow: inset 0 1px #525252, inset 0 -1px #474747;
        }
        .filerows:not(.theme-style) columnview > header > button > box, .filerows:not(.theme-style) columnview > header > button:hover > box,
        .filerows:not(.theme-style) columnview > header > button:active > box {
            color: inherit; font-size: inherit; font-weight: bold; border-spacing: 0; box-shadow: none;
        }
        .filerows:not(.theme-style) columnview > header > button:dir(rtl) { border-right: none; border-left: 1px solid var(--border-color, @borders); }
        .filerows:not(.theme-style) columnview > header > button:last-child { border-right: none; border-left: none; }
        .filerows:not(.theme-style) columnview > header > button > box > label {
            margin: 0; padding: 0; border: none; min-width: 0; min-height: 0;
        }
        .filerows:not(.theme-style) columnview > header > button > box { margin: 0; padding: 0; border: none; min-height: 0; }
        .filerows:not(.theme-style) columnview > header > button sort-indicator {
            min-width: 10px; min-height: 10px; margin: 0; padding: 0; -gtk-icon-size: 16px;
        }
        .filerows:not(.theme-style) columnview > header > button sort-indicator.ascending {
            -gtk-icon-source: -gtk-icontheme("pan-down-symbolic");
        }
        .filerows:not(.theme-style) columnview > header > button sort-indicator.descending {
            -gtk-icon-source: -gtk-icontheme("pan-up-symbolic");
        }

        /* The desktop's plain column headers: a light gradient, semibold titles, the sort arrow after its title */
        .filerows.theme-style columnview > header {
            margin: 0; padding: 0; border: none; border-radius: 0; box-shadow: none; background: none;
        }
        .filerows.theme-style columnview > header > button {
            margin: 0; padding: 3px 8px 3px 9px; min-height: 15px; min-width: 0; border-radius: 0; outline: none;
            border: none; border-bottom: 1px solid #d2d2d2; border-right: 1px solid #dcdcdc; transition: none;
            background: linear-gradient(to bottom, rgb(249.75,249.75,249.75),
                rgb(247,247,247) 34%, rgb(246,246,246) 36%, rgb(243.55,243.55,243.55) 61%,
                rgb(243.65,243.65,243.65) 66%, rgb(242.95,242.95,242.95) 70%, rgb(239.75,239.75,239.75));
            box-shadow: none;
            color: var(--fg-color, @text_color); line-height: normal; letter-spacing: 0;
        }
        .filerows.theme-style columnview > header > button:dir(rtl) { border-right: none; border-left: 1px solid #dcdcdc; }
        .filerows.theme-style columnview > header > button:last-child { border-right: none; border-left: none; }
        .filerows.theme-style columnview > header > button > box,
        .filerows.theme-style columnview > header > button > box > label {
            margin: 0; padding: 0; border: none; min-width: 0; min-height: 0; border-spacing: 3px;
            color: inherit; font-weight: 600; opacity: 1;
        }
        .filerows.theme-style columnview > header > button sort-indicator { opacity: 0; min-height: 0; }
        .filerows.theme-style.dark-scheme columnview > header > button {
            padding-top: 2px; padding-bottom: 3px; color: #dadada;
            border-top: 1px solid #4c4c4c; border-bottom-color: #616161; border-right-color: #575757;
            background: linear-gradient(to bottom, rgb(64.5,64.5,64.5), rgb(67,67,67) 30%,
                rgb(73.3,73.3,73.3));
            box-shadow: inset 0 -1px #505050;
        }
        .filerows.theme-style.dark-scheme columnview > header > button:dir(rtl) { border-left-color: #575757; }
        /* The header's own edges are a little lit */
        .filerows.theme-style.dark-scheme columnview > header > button:first-child {
            box-shadow: inset 0 -1px #505050, inset 1px 0 rgba(255,255,255,0.01);
        }
        .filerows.theme-style.dark-scheme columnview > header > button:last-child {
            box-shadow: inset 0 -1px #505050, inset -1px 0 rgba(255,255,255,0.01);
        }
        .filerows.theme-style.dark-scheme columnview > header > button sort-indicator {
            opacity: 1; min-height: 10px; color: #ffffff;
        }
    """;

    internal static Gtk.Sorter by_name () {
        return new Gtk.CustomSorter ((a, b) => {
            var first = ((FileItem) a).get_display_name ();
            var second = ((FileItem) b).get_display_name ();
            return strcmp (first.casefold (), second.casefold ());
        });
    }

    /**
     * Adds a column of text after the ones there are. It is as wide as its widest text, the last one with more room.
     * A sorter compares two {@link Marble.FileItem}s; its ascending order is the one a first click gives.
     */
    public Gtk.ColumnViewColumn add_column (string title, owned FileTextFunc text, Gtk.Sorter? sorter = null,
                                            bool align_end = false, int min_width = 0) {
        var column = new ListColumn (title, (owned) text, sorter, align_end, min_width);
        columns.add (column);
        set_margins ();
        column.column.notify["visible"].connect (on_column_visible);
        column.text_changed.connect (remeasure);
        view.append_column (column.column);
        spread_titles (view.get_first_child ());
        on_tree_changed (0, 1, tree.get_n_items ());
        return column.column;
    }

    // The last column there to be seen keeps its text further from the edge
    private void set_margins () {
        var last = true;
        for (int i = (int) columns.length - 1; i >= 0; i--) {
            var visible = columns[i].column.visible;
            columns[i].hinted = !theme_style;
            columns[i].margin_start = theme_style ? 9 + 2 * room () : 3;
            columns[i].margin_end = theme_style ? 9 - 2 * room () : visible && last ? 15 : 3;
            last = last && !visible;
        }
    }

    private void on_column_visible () {
        set_margins ();
        queue_resize ();
    }

    private bool _show_expanders = true;
    /** Whether folders have an expander; without, rows keep no room for one */
    public bool show_expanders {
        get { return _show_expanders; }
        set {
            _show_expanders = value;
            for (uint i = 0; i < cells.length; i++) {
                set_expander ((Gtk.TreeExpander) cells[i].get_parent ());
            }
            queue_resize ();
        }
    }

    /** From the start of a row, after any expander, to its icon */
    public int icon_margin {
        get { return _icon_margin; }
        set {
            _icon_margin = int.max (0, value);
            restyle ();
        }
    }

    /** From a row's icon to its name; -1 for what goes with the icon's size */
    public int name_spacing {
        get { return _name_spacing; }
        set {
            _name_spacing = value;
            restyle ();
        }
    }

    private void set_expander (Gtk.TreeExpander expander) {
        expander.hide_expander = !_show_expanders;
        expander.indent_for_icon = _show_expanders;
        expander.indent_for_depth = _show_expanders;
        expander.margin_start = 2 * room ();
        expander.margin_top = expander.margin_bottom = room ();
    }

    /**
     * Gives a column made by {@link add_column} a width, which the user can then change by dragging its edge. The
     * names take what the columns leave.
     */
    public void set_column_width (Gtk.ColumnViewColumn column, int width) {
        for (uint i = 0; i < columns.length; i++) {
            if (columns[i].column != column) {
                continue;
            }
            column.fixed_width = width;
            column.resizable = true;
            if (!columns[i].pinned) {
                columns[i].pinned = true;
                column.notify["fixed-width"].connect (on_column_width);
            }
            queue_resize ();
        }
    }

    private void on_column_width () {
        if (!setting_width) {
            queue_resize ();
        }
    }

    // The theme's dark style has room about what is in its rows, which the light one has not. The headers keep their
    // places, so the room is the cells', not the rows'
    private int room () {
        return theme_style && has_css_class ("dark-scheme") ? 3 : 0;
    }

    internal override int row_height () {
        return base.row_height () + 2 * room ();
    }

    private void set_room () {
        set_margins ();
        for (uint i = 0; i < cells.length; i++) {
            set_expander ((Gtk.TreeExpander) cells[i].get_parent ());
        }
    }

    internal override void styled () {
        set_room ();
        spread_titles (view.get_first_child ());
        remeasure ();
    }

    // The sort arrow belongs at a column's far end, which takes a title that fills the room before it
    private void spread_titles (Gtk.Widget widget) {
        var label = widget as Gtk.Label;
        if (label != null) {
            label.hexpand = !theme_style;
            label.xalign = 0;
            return;
        }
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            spread_titles (child);
        }
    }

    /** Sorts by a column, as a click on its title does; null is the name column */
    public void sort_by (Gtk.ColumnViewColumn? column, Gtk.SortType direction = Gtk.SortType.ASCENDING) {
        sorting = true;
        view.sort_by_column (column ?? name_column, direction);
        sorting = false;
        sorted_column = column ?? name_column;
        sorted_direction = direction;
    }

    private void on_sorter_changed (Gtk.SorterChange change) {
        var sorter = (Gtk.ColumnViewSorter) view.sorter;
        unowned var column = sorter.primary_sort_column;
        var direction = sorter.primary_sort_order;
        if (sorting || column == null || (column == sorted_column && direction == sorted_direction)) {
            return;
        }
        sorted_column = column;
        sorted_direction = direction;
        sort_changed (column == name_column ? null : column, direction);
    }

    /** Sorts again, after items have changed in ways that move them */
    public void resort () {
        order.changed (Gtk.SorterChange.DIFFERENT);
        remeasure ();
    }

    // A text may have become shorter, or the font another: the widths are not to stay at the widest there ever was
    private void remeasure () {
        stale_widths = true;
        queue_resize ();
    }

    public override void map () {
        base.map ();
        remeasure ();
    }

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        // The colour scheme may be another
        set_room ();
        hint_text (this, !theme_style);
        remeasure ();
    }

    public void set_expanded (FileItem item, bool expanded) {
        var position = position_of (item);
        if (position != uint.MAX) {
            row_at (position).expanded = expanded;
        }
    }

    // A folder's rows come and go right after its own, an empty one's blank row too
    private void on_rows_changed (uint position, uint removed, uint added) {
        if (position > 0) {
            var row = tree.get_row (position - 1);
            if (row.expanded && !expanded.contains (row)) {
                var item = (FileItem) row.item;
                expanded[row] = item;
                expanded_changed (item, true);
            }
        }
        if (removed == 0) {
            return;
        }
        Gtk.TreeListRow[] gone = {};
        expanded.foreach ((row, item) => {
            // A row that has left the tree has no item
            if (row.item == null || !row.expanded) {
                gone += row;
            }
        });
        foreach (var row in gone) {
            var item = expanded[row];
            expanded.remove (row);
            expanded_changed (item, false);
        }
    }

    private void on_tree_changed (uint position, uint removed, uint added) {
        var n = tree.get_n_items ();
        // What goes away may have been the widest; finding the next widest is not worth it in a large folder
        if (removed > 0 && n < 5000) {
            position = 0;
            added = n;
            for (uint c = 0; c < columns.length; c++) {
                columns[c].forget ();
            }
        }
        consider_rows (position, uint.min (position + added, n));
        queue_resize ();
    }

    private void consider_rows (uint from, uint to) {
        for (uint i = from; i < to && columns.length > 0; i++) {
            var item = (FileItem) tree.get_row (i).item;
            if (item is PlaceholderItem) {
                continue;
            }
            for (uint c = 0; c < columns.length; c++) {
                columns[c].consider (item, this);
            }
        }
    }

    private void on_name_width () {
        if (!setting_width) {
            name_width = int.max (NAME_MIN, name_column.fixed_width);
            queue_resize ();
        }
    }

    public override void size_allocate (int width, int height, int baseline) {
        // In a very large folder the widths only grow: measuring it all again is not worth it
        if (stale_widths && tree.get_n_items () < 5000) {
            for (uint c = 0; c < columns.length; c++) {
                columns[c].forget ();
            }
            consider_rows (0, tree.get_n_items ());
        }
        stale_widths = false;
        var widths = new int[columns.length];
        var others = 0;
        // Hidden columns take no room
        var last = -1;
        for (int i = 0; i < widths.length; i++) {
            if (columns[i].column.visible) {
                last = i;
            }
        }
        for (int i = 0; i < widths.length; i++) {
            var column = columns[i];
            if (!column.column.visible) {
                continue;
            }
            widths[i] = column.pinned ? column.column.fixed_width
                                      : int.max (column.min_width, column.widest + (theme_style ? 17 : i == last ? 30 : 6));
            others += widths[i];
        }
        var name = name_width > 0 ? name_width : int.max (NAME_MIN, width - others);
        if (last >= 0 && !columns[last].pinned) {
            widths[last] += int.max (0, width - others - name);
        } else if (last < 0) {
            name = int.max (name, width);
        }
        setting_width = true;
        if (name_column.fixed_width != name) {
            name_column.fixed_width = name;
        }
        for (int i = 0; i < widths.length; i++) {
            if (columns[i].column.visible && columns[i].column.fixed_width != widths[i]) {
                columns[i].column.fixed_width = widths[i];
            }
        }
        setting_width = false;
        base.size_allocate (width, height, baseline);
    }

    internal override int header_height () {
        // 25 with a line of 15; a larger font makes it taller
        var height = view.get_first_child ().get_height ();
        return height > 0 ? height : HEADER;
    }

    internal override int levels () {
        return 5;
    }

    internal override void scroll_to (uint position) {
        view.scroll_to (position, null, Gtk.ListScrollFlags.NONE, null);
    }

    internal override void release_view () {
        tree.items_changed.disconnect (on_tree_changed);
        name_column.notify["fixed-width"].disconnect (on_name_width);
        view.model = null;
        // The application's functions, which may well hold something that holds the view
        for (uint i = 0; i < columns.length; i++) {
            columns[i].column.notify["visible"].disconnect (on_column_visible);
            if (columns[i].pinned) {
                columns[i].column.notify["fixed-width"].disconnect (on_column_width);
            }
            columns[i].text_changed.disconnect (remeasure);
            view.remove_column (columns[i].column);
        }
        columns.length = 0;
    }

    private Gtk.TreeListRow row_at (uint position) {
        return (Gtk.TreeListRow) model.get_item (position);
    }

    internal override FileItem item_at (uint position) {
        return (FileItem) row_at (position).item;
    }

    private void on_row_setup (Object object) {
        var row = (Gtk.ColumnViewRow) object;
        row.selectable = false;
        row.activatable = false;
    }

    private void on_setup (Object object) {
        var expander = new Gtk.TreeExpander () { child = new_cell (6, 46, 56), focusable = false };
        set_expander (expander);
        ((Gtk.ListItem) object).child = expander;
    }

    private void on_bind (Object object) {
        var list_item = (Gtk.ListItem) object;
        var expander = (Gtk.TreeExpander) list_item.child;
        var row = (Gtk.TreeListRow) list_item.item;
        var item = (FileItem) row.item;
        var cell = (FileCell) expander.child;
        expander.list_row = row;
        set_expander (expander);
        cell.set_open (row.expanded);
        cell_bound (cell, list_item, item);
        rows[row] = list_item;
        row.notify["expanded"].connect (on_expanded);
    }

    private void on_unbind (Object object) {
        var list_item = (Gtk.ListItem) object;
        var expander = (Gtk.TreeExpander) list_item.child;
        var row = expander.list_row;
        if (row != null) {
            row.notify["expanded"].disconnect (on_expanded);
            rows.remove (row);
        }
        cell_unbound ((FileCell) expander.child, list_item);
        expander.list_row = null;
    }

    private void on_expanded (Object object, ParamSpec property) {
        var row = (Gtk.TreeListRow) object;
        var list_item = rows[row];
        var cell = list_item != null ? cell_of (list_item) : null;
        if (cell != null) {
            cell.set_open (row.expanded);
        }
    }

    internal override bool is_expander (FileCell cell, Graphene.Point point) {
        var expander = (Gtk.TreeExpander) cell.get_parent ();
        if (!_show_expanders || expander.list_row == null || !expander.list_row.expandable) {
            return false;
        }
        var before = get_direction () == Gtk.TextDirection.RTL ? point.x - cell.get_width () : -point.x;
        return before > 0 && before <= INDENT + 1;
    }

    internal override void toggle_expanded (uint position) {
        var row = row_at (position);
        row.expanded = !row.expanded;
    }

    internal override void step (bool into) {
        if (model.get_n_items () == 0) {
            return;
        }
        if (model.get_selection ().is_empty ()) {
            // The first folder
            if (into && row_at (0).expandable) {
                select (0);
                row_at (0).expanded = true;
            }
            return;
        }
        var row = row_at (current);
        if (into) {
            if (row.expandable) {
                row.expanded = true;
            }
        } else if (row.expanded) {
            row.expanded = false;
        } else {
            var parent = row.get_parent ();
            if (parent != null) {
                for (uint i = 0; i < model.get_n_items (); i++) {
                    if (model.get_item (i) == parent) {
                        move_cursor ((int) i, false);
                        parent.expanded = false;
                        break;
                    }
                }
            }
        }
    }
}

}
