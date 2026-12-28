/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** The sizes of one zoom level, in logical pixels */
internal struct FileMetrics {
    public int icon;
    public int cell;
    public int gap;
    public int icon_x;
    public int wrap;
    public int text_y;
    /** Space below the last line of the name */
    public int bottom;
    public int helper;
    /** Around the grid's cells */
    public int margin;
    /** From a cell's top to its icon */
    public int icon_y;

    public const int LEVELS = 6;
    public const int ICON_Y = 8;
    public const int MARGIN = 6;

    public static FileMetrics for_level (int level) {
        const int[] ICON = { 48, 64, 96, 128, 192, 256 };
        const int[] CELL = { 103, 120, 156, 178, 223, 278 };
        const int[] GAP = { 14, 17, 24, 28, 36, 40 };
        const int[] WRAP = { 79, 96, 130, 150, 193, 208 };
        const int[] TEXT_Y = { 67, 83, 116, 150, 215, 282 };
        const int[] ONE_LINE = { 103, 119, 155, 191, 259, 331 };

        var i = level.clamp (0, LEVELS - 1);
        return {
            ICON[i], CELL[i], GAP[i], (CELL[i] - ICON[i]) / 2, WRAP[i], TEXT_Y[i], ONE_LINE[i] - TEXT_Y[i] - 15,
            i == 0 ? 16 : 24, MARGIN, ICON_Y
        };
    }

    /** Cells little wider than their icons, the name close under it, as the desktop theme's grids are spaced */
    public static FileMetrics compact_for_level (int level) {
        var metrics = for_level (level);
        metrics.cell = metrics.icon + 54;
        metrics.gap = metrics.margin = 12;
        metrics.icon_x = 27;
        metrics.wrap = metrics.cell - 12;
        metrics.icon_y = 6;
        metrics.text_y = metrics.icon_y + metrics.icon + 3;
        metrics.bottom = 6;
        return metrics;
    }

    /** Compact cells stretched to share a grid's width; "cell" and "icon_x" are then what each is given */
    public static FileMetrics fill_for_level (int level) {
        var metrics = compact_for_level (level);
        metrics.wrap = metrics.cell - 10;
        metrics.text_y += 3;
        return metrics;
    }

    public int helper_x () {
        return helper == 16 ? icon_x - 4 : int.max (MARGIN, icon_x - 12);
    }

    /** A row of a list or column view, for an icon size. There "icon_x" is from the cell's start */
    public static FileMetrics for_row (int icon) {
        return { icon, 0, 0, 6, 0, 0, 0, icon >= 64 ? 24 : 16, MARGIN, ICON_Y };
    }

    public Graphene.Rect helper_rect (bool rtl) {
        var x = rtl ? cell - helper_x () - helper : helper_x ();
        return { { x, MARGIN }, { helper, helper } };
    }

    /** Where the n-th emblem from the bottom goes. Right to left is not a mirror image */
    public Graphene.Rect emblem_rect (int n, bool rtl) {
        var x = rtl ? int.max (icon_x - 12, 14) : int.min (icon_x + icon - 12, cell - 30);
        return { { x, icon_y + icon - 14 - 16 * n }, { 16, 16 } };
    }

    /** The rename field of a cell `height` high */
    public Graphene.Rect editor_rect (int height) {
        var top = icon_y + icon + 2;
        return { { 6, top }, { cell - 12, int.max (0, height - 6 - top) } };
    }
}

/** The icon box: the theme icon, or a thumbnail, with the card that pictures sit on */
private class FileIcon : Gtk.Widget {
    public const int SHADOW = 8;

    private FileItem? item;
    private int size = 64;
    public bool open;

    class construct {
        set_css_name ("fileicon");
    }

    construct {
        can_target = false;
        add_css_class ("icon");
    }

    public void show_item (FileItem? item, int size) {
        this.item = item;
        this.size = size;
        queue_draw ();
    }

    public override void snapshot (Gtk.Snapshot snapshot) {
        if (item == null) {
            return;
        }

        var image = FileItemState.IMAGE in item.get_state ();
        if (image) {
            snapshot_card (snapshot);
        }

        var thumbnail = item.get_thumbnail (size, scale_factor);
        if (thumbnail == null) {
            var theme = Gtk.IconTheme.get_for_display (get_display ());
            thumbnail = theme.lookup_by_gicon (open ? item.get_open_icon () : item.get_icon (), size, scale_factor, get_direction (), 0);
            thumbnail.snapshot (snapshot, size, size);
        } else {
            // Fitted to the box, never enlarged
            double w = thumbnail.get_intrinsic_width (), h = thumbnail.get_intrinsic_height ();
            if (w <= 0 || h <= 0) {
                w = h = size;
            }
            var fit = double.min (1.0, size / double.max (w, h));
            w = Math.round (w * fit);
            h = Math.round (h * fit);
            snapshot.save ();
            snapshot.translate ({ (float) Math.floor ((size - w) / 2), (float) Math.floor ((size - h) / 2) });
            thumbnail.snapshot (snapshot, w, h);
            snapshot.restore ();
        }

        if (image && dark () && !Tokyo.active) {
            Gdk.RGBA line = { 1, 1, 1, 0.07f };
            snapshot.append_color (line, { { 0, 0 }, { size, 1 } });
            snapshot.append_color (line, { { 0, size - 1 }, { size, 1 } });
        }
    }

    private bool dark () {
        // The theme's text colour is light on a dark theme
        var text = get_color ();
        return text.red + text.green + text.blue > 1.5f;
    }

    private void snapshot_card (Gtk.Snapshot snapshot) {
        var night = dark ();
        Graphene.Rect box = { { 0, 0 }, { size, size } };
        Gsk.RoundedRect outline = {};
        outline.init_from_rect ({ { -1, -1 }, { size + 2, size + 2 } }, 0);
        // A soft shadow to the sides only (its ends are under the card), and a line of shadow below
        Gsk.RoundedRect inset = {};
        inset.init_from_rect ({ { -1, SHADOW - 1 }, { size + 2, size + 2 - 2 * SHADOW } }, 0);
        if (!Tokyo.active) {
            snapshot.append_outset_shadow (inset, { 0, 0, 0, night ? 0.35f : 0.12f }, 0, 0, 0, SHADOW);
            snapshot.append_outset_shadow (outline, { 0, 0, 0, night ? 0.3f : 0.19f }, 0, 1, 0, 0);
        }

        Gdk.RGBA light = night ? Gdk.RGBA () { red = 58f / 255, green = 58f / 255, blue = 58f / 255, alpha = 1 }
                               : Gdk.RGBA () { red = 1, green = 1, blue = 1, alpha = 1 };
        var v = night ? 55f / 255 : 242f / 255;
        Gdk.RGBA other = { v, v, v, 1 };
        snapshot.append_color (light, box);
        for (int y = 0; y < size; y += 12) {
            for (int x = (y / 12 % 2 == 0) ? 12 : 0; x < size; x += 24) {
                snapshot.append_color (other, { { x, y }, { int.min (12, size - x), int.min (12, size - y) } });
            }
        }

        Gdk.RGBA top = { 0, 0, 0, night ? 0.2f : 0.12f };
        Gdk.RGBA side = { 0, 0, 0, night ? 0.25f : 0.17f };
        Gdk.RGBA bottom = { 0, 0, 0, night ? 0.4f : 0.31f };
        float[] widths = { 1, 1, 1, 1 };
        Gdk.RGBA[] colors = { top, side, bottom, side };
        if (Tokyo.active) {
            // One line all round
            var line = get_color ();
            line.alpha *= 0.25f;
            colors = { line, line, line, line };
        }
        snapshot.append_border (outline, widths, colors);
    }
}

/**
 * One item of a {@link Marble.FileView}: a cell of the grid, or the name part of a row. It is made of an icon, name, emblems and the selection check mark.
 *
 * The parts are ordinary widgets; the cell places them itself, as their positions are fixed for each zoom level and
 * overlap one another, which no stock container can say.
 */
public class FileCell : Gtk.Widget {
    public FileItem? item { get; private set; }
    private bool _selected;
    public bool selected {
        get { return _selected; }
        set {
            _selected = value;
            toggle_class ("selected", value);
        }
    }

    private FileIcon icon = new FileIcon ();
    private Gtk.Label label = new Gtk.Label (null);
    private Gtk.Image helper = new Gtk.Image.from_icon_name ("selection-checked");
    private GenericArray<Gtk.Image> emblems = new GenericArray<Gtk.Image> ();
    private Gtk.Widget? editor;
    private FileMetrics metrics = FileMetrics.for_level (1);
    private Gtk.Label note = new Gtk.Label (null);
    private Gtk.Image arrow = new Gtk.Image.from_icon_name ("pan-end-symbolic");
    private bool marks = true;
    private bool tooltips = false;
    private bool hinted = true;
    /** Whether the item's note is shown */
    private bool notes = true;
    private bool arrows = false;
    private bool compact = false;
    private int level = 1;
    private int icon_margin = 6;
    private int name_spacing = -1;
    /** Between the name and the note */
    private const int NOTE_GAP = 3;
    /** A row's arrow, and what is between it, the note and the name */
    private const int ARROW = 16;
    private const int ARROW_GAP = 9;
    private const int ROW_NOTE_GAP = 8;

    class construct {
        set_css_name ("filecell");
    }

    // How a file's state looks, in every view. An unavailable file is fainter than a cut one, colourless, and its name
    // is faded too
    private const string CSS = """
        filecell.file-hidden .icon { filter: contrast(0.5604) brightness(1.0706); }
        filecell.file-hidden:hover .icon { filter: contrast(0.5604) brightness(1.0706) brightness(1.2); }
        filecell.night.file-hidden .icon { filter: contrast(0.885) brightness(0.678); }
        filecell.night.file-hidden:hover .icon { filter: contrast(0.885) brightness(0.678) brightness(1.2); }
        filecell.file-cut .icon { opacity: 0.5; }
        filecell.file-unavailable .icon, filecell.file-unavailable:hover .icon { opacity: 0.3; filter: grayscale(1); }
        filecell.file-unavailable > label { opacity: 0.55; }
        filecell.no-marks:hover:not(.drop-target) .icon { filter: none; }
        filecell.no-marks.file-hidden:hover .icon { filter: contrast(0.5604) brightness(1.0706); }
        filecell.no-marks.night.file-hidden:hover .icon { filter: contrast(0.885) brightness(0.678); }
        filecell > label.note { opacity: 0.75; }
        filecell > image.folder-arrow { -gtk-icon-size: 16px; }
    """;

    static construct {
        add_fallback_colors ();
        var display = Gdk.Display.get_default ();
        if (display != null) {
            var css = new Gtk.CssProvider ();
            css.load_from_string (CSS);
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
    }

    construct {
        halign = Gtk.Align.START;
        overflow = Gtk.Overflow.VISIBLE;

        label.wrap = true;
        label.wrap_mode = Pango.WrapMode.WORD_CHAR;
        label.lines = 5;
        label.ellipsize = Pango.EllipsizeMode.END;
        label.justify = Gtk.Justification.CENTER;
        // The wrap width comes from the allocation alone
        label.max_width_chars = 1;
        label.yalign = 0;
        var attributes = new Pango.AttrList ();
        attributes.insert (Pango.attr_insert_hyphens_new (false));
        label.attributes = attributes;

        helper.add_css_class ("helper");
        helper.can_target = false;

        note.add_css_class ("note");
        note.ellipsize = Pango.EllipsizeMode.END;
        note.max_width_chars = 1;
        note.visible = false;
        arrow.add_css_class ("folder-arrow");
        arrow.pixel_size = ARROW;
        arrow.can_target = false;
        arrow.visible = false;

        icon.set_parent (this);
        label.set_parent (this);
        note.set_parent (this);
        arrow.set_parent (this);
        helper.set_parent (this);
    }

    /** Whether this is the name part of a row, not a cell of the grid */
    public bool row { get; private set; }
    /** How far short of the cell's end a row's rename field stops, and how far after the icon it starts */
    internal int editor_end = 46;
    internal int editor_start = 6;
    internal bool placeholder { get; private set; }

    public FileCell.in_row () {
        row = true;
        add_css_class ("row");
        halign = Gtk.Align.FILL;
        hexpand = true;
        metrics = FileMetrics.for_row (32);
        label.wrap = false;
        label.lines = -1;
        label.justify = Gtk.Justification.LEFT;
        label.xalign = 0;
    }

    /** Whether the row's folder is expanded */
    public void set_open (bool open) {
        icon.open = open;
        icon.queue_draw ();
    }

    internal void set_row_icon (int size) {
        metrics = FileMetrics.for_row (size);
        metrics.icon_x = icon_margin;
        helper.pixel_size = metrics.helper;
        refresh ();
    }

    public override void dispose () {
        unbind ();
        set_editor (null);
        icon.unparent ();
        label.unparent ();
        note.unparent ();
        arrow.unparent ();
        helper.unparent ();
        for (uint i = 0; i < emblems.length; i++) {
            emblems[i].unparent ();
        }
        emblems.length = 0;
        base.dispose ();
    }

    public void bind (FileItem item) {
        unbind ();
        this.item = item;
        item.changed.connect (refresh);
        refresh ();
    }

    public void unbind () {
        if (item != null) {
            item.changed.disconnect (refresh);
            item = null;
        }
        selected = false;
    }

    public void set_zoom_level (int level) {
        this.level = level;
        metrics = !compact ? FileMetrics.for_level (level)
                  : fill ? FileMetrics.fill_for_level (level) : FileMetrics.compact_for_level (level);
        helper.pixel_size = metrics.helper;
        refresh ();
    }

    /** The grid's choices */
    /** A compact cell that takes its column's width, the name further under the icon and wider */
    private bool fill = false;
    /** Whether the tooltip waits for the pointer to be over the name */
    internal bool tooltip_on_name = false;

    internal void set_grid_options (bool compact, int name_lines, bool fill = false) {
        // Asked again for every item a cell is given: only a change is worth drawing again
        if (compact == this.compact && name_lines == label.lines && fill == this.fill) {
            return;
        }
        if (fill != this.fill) {
            this.fill = fill;
            halign = fill ? Gtk.Align.FILL : Gtk.Align.START;
        }
        this.compact = compact;
        label.lines = name_lines;
        set_zoom_level (level);
    }

    /** A row's choices; name_spacing -1 is the usual one for the icon */
    internal void set_row_options (int icon_margin, int name_spacing, bool notes, bool arrows) {
        if (icon_margin == this.icon_margin && name_spacing == this.name_spacing && notes == this.notes
            && arrows == this.arrows) {
            return;
        }
        this.icon_margin = icon_margin;
        this.name_spacing = name_spacing;
        this.notes = notes;
        this.arrows = arrows;
        set_row_icon (metrics.icon);
    }

    internal void set_common_options (bool marks, Pango.EllipsizeMode ellipsize, bool tooltips, bool hinted) {
        if (marks == this.marks && ellipsize == label.ellipsize && tooltips == this.tooltips && hinted == this.hinted) {
            return;
        }
        this.tooltips = tooltips;
        this.hinted = hinted;
        hint_text (label, hinted);
        show_tooltip ();
        this.marks = marks;
        label.ellipsize = ellipsize;
        toggle_class ("no-marks", !marks);
        helper.visible = marks && !placeholder;
        queue_resize ();
    }

    /**
     * Puts a widget (a text field, for renaming) in the place of the name, or takes it away with null. It is given the
     * rename field's rectangle and does not change the cell's size.
     */
    public void set_editor (Gtk.Widget? widget) {
        if (editor != null) {
            editor.unparent ();
        }
        editor = widget;
        if (editor != null) {
            editor.set_parent (this);
        }
        label.set_child_visible (editor == null);
        note.set_child_visible (editor == null);
        toggle_class ("renaming", editor != null);
        queue_resize ();
    }

    /** The rename field's rectangle, in the cell */
    public Graphene.Rect get_editor_rect () {
        if (row) {
            var x = metrics.icon_x + metrics.icon + editor_start;
            return mirror ({ { x, 1 }, { int.max (20, get_width () - editor_end - x), get_height () - 2 } });
        }
        return metrics.editor_rect (get_height ());
    }

    /** From the icon box to the bottom of the last line of the name, in the cell */
    public Graphene.Rect get_name_rect () {
        if (row) {
            // As far as the text goes
            int width;
            label.get_layout ().get_pixel_size (out width, null);
            width = int.min (width, label.get_width ());
            var x = metrics.icon_x + metrics.icon + name_gap ();
            return mirror ({ { x, 0 }, { width, get_height () } });
        }
        var top = metrics.icon_y + metrics.icon + 2;
        var bottom = metrics.text_y + label.get_height ();
        return { { FileMetrics.MARGIN, top }, { metrics.cell - 2 * FileMetrics.MARGIN, bottom - top } };
    }

    public Graphene.Rect get_icon_rect () {
        if (row) {
            return mirror ({ { metrics.icon_x, ROW_PAD }, { metrics.icon, metrics.icon } });
        }
        return { { metrics.icon_x, metrics.icon_y }, { metrics.icon, metrics.icon } };
    }

    public Graphene.Rect get_helper_rect () {
        if (!marks) {
            return { { 0, 0 }, { 0, 0 } };
        }
        if (row) {
            var big = metrics.helper == 24;
            return mirror ({ { big ? 1 : 2, 1 }, { metrics.helper, metrics.helper } });
        }
        return metrics.helper_rect (get_direction () == Gtk.TextDirection.RTL);
    }

    private const int ROW_PAD = 3;
    /** From the icon to the name: more for the large icons */
    private int name_gap () {
        return name_spacing >= 0 ? name_spacing : metrics.icon >= 48 ? 17 : 15;
    }
    /** What a row keeps free at its end, for the two emblem places */
    private const int ROW_END = 62;

    private Graphene.Rect mirror (Graphene.Rect rect) {
        if (row && get_direction () == Gtk.TextDirection.RTL) {
            return { { get_width () - rect.origin.x - rect.size.width, rect.origin.y },
                     { rect.size.width, rect.size.height } };
        }
        return rect;
    }

    /** The room kept after a row's name; the column view keeps less than the list */
    internal int name_end = ROW_END;
    /** Whether a row without emblems keeps their places free too */
    private bool _reserve_emblems = true;
    internal bool reserve_emblems {
        get { return _reserve_emblems; }
        set {
            if (value != _reserve_emblems) {
                _reserve_emblems = value;
                queue_allocate ();
            }
        }
    }

    // GTK lays its own options back on the text when a widget is rooted or a setting changes
    public override void system_setting_changed (Gtk.SystemSetting setting) {
        base.system_setting_changed (setting);
        hint_text (label, hinted);
    }

    public override void map () {
        hint_text (label, hinted);
        base.map ();
    }

    // Dimming goes towards a different grey on a dark theme, which a style sheet cannot tell by itself
    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        hint_text (label, hinted);
        var text = get_color ();
        var night = text.red + text.green + text.blue > 1.5f;
        if (night != has_css_class ("night")) {
            toggle_class ("night", night);
        }
    }

    private void show_tooltip () {
        tooltip_text = tooltips && item != null && !placeholder ? item.get_tooltip () ?? item.get_display_name () : null;
    }

    private void toggle_class (string name, bool on) {
        if (on) {
            add_css_class (name);
        } else {
            remove_css_class (name);
        }
    }

    private void refresh () {
        var state = item != null ? item.get_state () : FileItemState.NONE;
        toggle_class ("file-hidden", FileItemState.HIDDEN in state);
        toggle_class ("file-cut", FileItemState.CUT in state);
        toggle_class ("file-unavailable", FileItemState.UNAVAILABLE in state);
        toggle_class ("drop-target", FileItemState.DROP_TARGET in state);
        placeholder = item is PlaceholderItem;
        helper.visible = marks && !placeholder;
        var second = notes && item != null ? item.get_note () : null;
        note.label = second ?? "";
        note.visible = second != null && second != "";
        arrow.visible = row && arrows && !placeholder && FileItemState.FOLDER in state;
        icon.visible = !placeholder;
        label.label = item != null ? item.get_display_name () : "";
        icon.show_item (item, metrics.icon);
        show_tooltip ();

        string[] names = item != null ? item.get_emblems () : new string[0];
        while (emblems.length > names.length) {
            emblems[emblems.length - 1].unparent ();
            emblems.remove_index (emblems.length - 1);
        }
        for (int i = 0; i < names.length; i++) {
            if (i == emblems.length) {
                var image = new Gtk.Image ();
                image.pixel_size = 16;
                image.can_target = false;
                image.add_css_class ("emblem");
                image.insert_before (this, helper);
                emblems.add (image);
            }
            // Rows have the plain symbolic ones
            emblems[i].icon_name = !row || names[i].has_suffix ("-symbolic") ? names[i] : names[i] + "-symbolic";
        }
        queue_resize ();
    }

    public override Gtk.SizeRequestMode get_request_mode () {
        return Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        if (row) {
            // The column says how wide a row is
            minimum = natural = orientation == Gtk.Orientation.HORIZONTAL ? 1 : metrics.icon + 2 * ROW_PAD;
            return;
        }
        if (orientation == Gtk.Orientation.HORIZONTAL) {
            // Not the width it was last given, which would keep the view from narrowing
            minimum = natural = fill ? metrics.icon + 54 : metrics.cell;
            return;
        }

        int label_min, label_natural;
        label.measure (Gtk.Orientation.VERTICAL, metrics.wrap, out label_min, out label_natural, null, null);
        minimum = natural = metrics.text_y + label_natural + metrics.bottom;
        if (note.visible) {
            int note_min, note_natural;
            note.measure (Gtk.Orientation.VERTICAL, -1, out note_min, out note_natural, null, null);
            minimum = natural += NOTE_GAP + note_natural;
        }
    }

    private void allocate_row (int width, int height) {
        place (icon, get_icon_rect ());
        int label_min, label_natural;
        label.measure (Gtk.Orientation.VERTICAL, -1, out label_min, out label_natural, null, null);
        var x = metrics.icon_x + metrics.icon + name_gap ();
        var text_y = (height - label_natural) / 2;
        // Narrow columns give up the emblem places before the name
        var kept = !reserve_emblems && emblems.length == 0 ? 0 : name_end;
        var space = int.max (int.min (width - x - kept, width - x), int.min (68, width - x));
        if (arrows || note.visible) {
            // The arrow's place is kept in every row, so that the notes line up
            var end = width - (arrows ? ARROW + ARROW_GAP : ARROW_GAP);
            if (note.visible) {
                int note_min, note_natural;
                note.measure (Gtk.Orientation.HORIZONTAL, -1, out note_min, out note_natural, null, null);
                note.create_pango_layout (note.label).get_pixel_size (out note_natural, null);
                var taken = int.min (note_natural, int.max (0, end - x - 40));
                int low, high;
                note.measure (Gtk.Orientation.VERTICAL, -1, out low, out high, null, null);
                place (note, mirror ({ { end - taken, (height - high) / 2 }, { taken, high } }));
                end -= taken + ROW_NOTE_GAP;
            }
            space = int.max (1, end - x);
            if (arrow.visible) {
                place (arrow, mirror ({ { width - ARROW, (height - ARROW) / 2 }, { ARROW, ARROW } }));
            }
        }
        place (label, mirror ({ { x, text_y }, { int.max (1, space), label_natural } }));
        place (helper, get_helper_rect ());
        for (int i = 0; i < emblems.length; i++) {
            place (emblems[i], mirror ({ { width - 29 - 16 * i, text_y }, { 16, 16 } }));
        }
        if (editor != null) {
            place (editor, get_editor_rect ());
        }
    }

    public override void size_allocate (int width, int height, int baseline) {
        if (row) {
            allocate_row (width, height);
            return;
        }
        var rtl = get_direction () == Gtk.TextDirection.RTL;
        if (fill) {
            metrics.cell = width;
            metrics.icon_x = (width - metrics.icon) / 2;
        }
        place (icon, get_icon_rect ());

        int label_min, label_natural;
        label.measure (Gtk.Orientation.VERTICAL, metrics.wrap, out label_min, out label_natural, null, null);
        var x = (metrics.cell - metrics.wrap) / 2;
        // Where the widest line cannot be centred exactly, the name goes to the right of centre
        var layout = label.create_pango_layout (label.label);
        layout.set_width (metrics.wrap * Pango.SCALE);
        layout.set_wrap (Pango.WrapMode.WORD_CHAR);
        int text_width;
        layout.get_pixel_size (out text_width, null);
        if (!compact && (metrics.wrap - text_width) % 2 == 1) {
            x++;
        }
        place (label, { { x, metrics.text_y }, { metrics.wrap, label_natural } });
        if (note.visible) {
            int note_min, note_natural;
            note.measure (Gtk.Orientation.VERTICAL, -1, out note_min, out note_natural, null, null);
            place (note, { { (metrics.cell - metrics.wrap) / 2, metrics.text_y + label_natural + NOTE_GAP },
                           { metrics.wrap, note_natural } });
        }
        place (helper, metrics.helper_rect (rtl));
        for (int i = 0; i < emblems.length; i++) {
            place (emblems[i], metrics.emblem_rect (i, rtl));
        }
        if (editor != null) {
            place (editor, metrics.editor_rect (height));
        }
    }

    private void place (Gtk.Widget child, Graphene.Rect rect) {
        // A widget has to be measured before it is allocated
        child.measure (Gtk.Orientation.HORIZONTAL, -1, null, null, null, null);
        Gtk.Allocation allocation = { (int) rect.origin.x, (int) rect.origin.y,
                                      (int) rect.size.width, (int) rect.size.height };
        child.allocate_size (allocation, -1);
    }

    public override bool query_tooltip (int x, int y, bool keyboard, Gtk.Tooltip tooltip) {
        if (tooltip_on_name && !keyboard && !over_name (x, y)) {
            return false;
        }
        return base.query_tooltip (x, y, keyboard, tooltip);
    }

    /** Whether a point of the cell is on the name's text, not merely in the room for it */
    internal bool over_name (double x, double y) {
        var layout = label.get_layout ();
        Pango.Rectangle logical;
        layout.get_pixel_extents (null, out logical);
        Graphene.Rect bounds;
        if (!label.compute_bounds (this, out bounds)) {
            return false;
        }
        int offset_x, offset_y;
        label.get_layout_offsets (out offset_x, out offset_y);
        return x >= bounds.origin.x + offset_x + logical.x && x < bounds.origin.x + offset_x + logical.x + logical.width
            && y >= bounds.origin.y && y < bounds.origin.y + logical.height;
    }

    public override void snapshot (Gtk.Snapshot snapshot) {
        Gdk.RGBA tag = {};
        if (item != null && editor == null && item.get_color_tag (out tag)) {
            var layout = label.get_layout ();
            Pango.Rectangle logical;
            layout.get_pixel_extents (null, out logical);
            Graphene.Rect rect = { { (metrics.cell - logical.width) / 2 - 3, metrics.text_y },
                                   { logical.width + 6, logical.height } };
            if (row) {
                var name = get_name_rect ();
                rect = { { name.origin.x - 3, (get_height () - logical.height) / 2 },
                         { name.size.width + 6, logical.height } };
            }
            Gsk.RoundedRect rounded = {};
            rounded.init_from_rect (rect, Tokyo.active ? 0 : 3);
            snapshot.push_rounded_clip (rounded);
            snapshot.append_color (tag, rect);
            snapshot.pop ();
        }
        base.snapshot (snapshot);
    }
}

}
