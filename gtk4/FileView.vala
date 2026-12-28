/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/** What is at a point of a {@link Marble.FileView} */
public enum FileHit {
    /** Between items, in a margin or after the last item */
    BLANK,
    /** A grid cell, but none of the parts below */
    CELL,
    ICON,
    /** The name: of a folder in the grid (which opens with one click), of any item in a row */
    NAME,
    /** The check mark that adds to and takes from the selection */
    HELPER,
    /** The part of a row beside the item itself */
    ROW,
    /** The triangle that expands a folder in a list */
    EXPANDER
}

/**
 * What the views of a folder ({@link Marble.FileGrid}, {@link Marble.FileList}, {@link Marble.FileColumns}) have in
 * common, so that an application can treat them alike. The application does whatever touches files.
 */
public interface FileView : Gtk.Widget {
    /** An item is to be opened */
    public signal void activated (FileItem item, bool new_tab);
    /** A menu is wanted at a point of the view; item is null for the folder's own menu */
    public signal void context_menu_requested (FileItem? item, double x, double y);
    public signal void middle_clicked (FileItem item);
    /** Printable text was typed: for the application's search */
    public signal void characters_typed (string text);
    /** The user gave an item a new name. The application renames the file and updates its model */
    public signal void renamed (FileItem item, string new_name);
    /**
     * The selected items are being dragged: return what they carry, or null for no drag. A drag with the right button
     * offers only {@link Gdk.DragAction.ASK}; while this has a handler, a right click on an item asks for its menu
     * when the button is let go, not when it goes down.
     */
    public signal Gdk.ContentProvider? drag_requested ();
    /**
     * What a drop here would do; item is null over blank space. offered is what the source allows as things stand,
     * (x, y) the pointer in this widget and state the keys and buttons held. Handlers may leave off the arguments they
     * do not need. Returning an action the source does not offer, when it offers {@link Gdk.DragAction.ASK}, asks.
     */
    public signal Gdk.DragAction drop_hover (FileItem? item, Gdk.DragAction offered, double x, double y,
                                             Gdk.ModifierType state);
    /** Something was dropped; the arguments are those of {@link drop_hover} */
    public signal bool dropped (FileItem? item, Value value, Gdk.DragAction offered, double x, double y,
                                Gdk.ModifierType state);

    /** Whether the hovered and selected items offer a check mark and a hovered icon brightens */
    public abstract bool hover_marks { get; set; }
    /**
     * Draws the selection, and a list's headers and a column view's separators, as the desktop theme draws its own
     * lists and grids, in place of a file manager's look
     */
    public abstract bool theme_style { get; set; }
    /** Where a name too long for its room is cut */
    public abstract Pango.EllipsizeMode name_ellipsize { get; set; }

    /** Whether resting on an item shows its whole name in a tooltip */
    public abstract bool name_tooltips { get; set; }
    /** Whether names can be edited in place (the default). When off, F2 is left to the application */
    public abstract bool renamable { get; set; }
    /** Whether Ctrl with the wheel, plus, minus or 0 changes the size (the default); zoom_level always does */
    public abstract bool user_zoom { get; set; }
    /** Whether a click or right click on blank space takes the selection away (the default) */
    public abstract bool blank_unselects { get; set; }

    /**
     * Whether one click on a folder's icon or name opens it (the default). When off, that click selects, and two open.
     */
    public abstract bool single_click_open { get; set; }

    /** From 0 (smallest) */
    public abstract int zoom_level { get; set; }

    public abstract void zoom_reset ();
    public abstract FileItem[] get_selected_items ();
    /** Selects an item, or adds it to the selection, and puts the keyboard there */
    public abstract void select_item (FileItem item, bool only = true);
    public abstract void select_all ();
    public abstract void unselect_all ();
    /** Scrolls as little as needed to show the item */
    public abstract void reveal_item (FileItem item);
    /** Renames the item the keyboard is on, in place */
    public abstract void rename_selected ();
    /** What a drag out of the view offers. With ask among them, the right button offers only that */
    public abstract Gdk.DragAction drag_actions { get; set; }

    /** The types a drop may carry. Until this is called, nothing can be dropped */
    public abstract void set_drop_types (Type[] types);

    public void zoom_in () {
        zoom_level++;
    }

    public void zoom_out () {
        zoom_level--;
    }
}

/** The keys that, with Ctrl, change the size */
internal bool is_zoom_key (uint keyval) {
    switch (keyval) {
        case Gdk.Key.plus:
        case Gdk.Key.equal:
        case Gdk.Key.KP_Add:
        case Gdk.Key.minus:
        case Gdk.Key.KP_Subtract:
        case Gdk.Key.@0:
        case Gdk.Key.KP_0:
            return true;
        default:
            return false;
    }
}

internal const Gdk.DragAction DRAG_ACTIONS =
    Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK | Gdk.DragAction.ASK;

/** What a drag that starts with a button offers: the right one asks what to do when it is let go */
internal Gdk.DragAction source_actions (uint button, Gdk.DragAction allowed) {
    return button == Gdk.BUTTON_SECONDARY && Gdk.DragAction.ASK in allowed ? Gdk.DragAction.ASK : allowed;
}

/** The action to answer a source with: one it does not offer becomes asking, where it offers that */
internal Gdk.DragAction asked (Gdk.DragAction action, Gdk.DragAction offered) {
    return action != 0 && (action & offered) == 0 && (offered & Gdk.DragAction.ASK) != 0 ? Gdk.DragAction.ASK : action;
}

/**
 * The colours the views' style sheets name, for a theme that lacks them. Granite's names are made from libadwaita's,
 * and libadwaita's from GTK's own, since a plain GTK theme has neither and text in an undefined colour is white.
 * A theme's own definitions win over these
 */
private const string FALLBACK_COLORS = """
    @define-color view_bg_color @theme_base_color;
    @define-color view_fg_color @theme_text_color;
    @define-color accent_bg_color @theme_selected_bg_color;
    @define-color accent_color @theme_selected_bg_color;
    @define-color base_color @view_bg_color;
    @define-color text_color @view_fg_color;
    @define-color selected_bg_color alpha(@accent_bg_color, 0.25);
    @define-color selected_fg_color @view_fg_color;
""";

private bool fallback_colors_added = false;

/** Every view and cell calls this, as any of them may be the first an application makes */
internal void add_fallback_colors () {
    var display = Gdk.Display.get_default ();
    if (display != null && !fallback_colors_added) {
        fallback_colors_added = true;
        var names = new Gtk.CssProvider ();
        names.load_from_string (FALLBACK_COLORS);
        Gtk.StyleContext.add_provider_for_display (display, names, Gtk.STYLE_PROVIDER_PRIORITY_FALLBACK);
    }
}

/** Marks a view "dark-scheme" while its text is light, whichever way the application asked for a dark style */
internal void follow_scheme (Gtk.Widget widget) {
    var color = widget.get_color ();
    bool dark = color.red + color.green + color.blue > 1.5f;
    if (dark != widget.has_css_class ("dark-scheme")) {
        if (dark) {
            widget.add_css_class ("dark-scheme");
        } else {
            widget.remove_css_class ("dark-scheme");
        }
    }
}

/**
 * Lays the text of a widget out on whole pixels, with hinted metrics, whatever the application's font rendering: the
 * sizes of the views are measured in such text, and unhinted text is a little wider and lower. With hinted off, as
 * for the views in the desktop theme's style, the widget is given back the application's rendering
 */
internal void hint_text (Gtk.Widget widget, bool hinted = true) {
    var context = widget.get_pango_context ();
    if (!hinted) {
        // Back to what the application has; nothing to do for text never hinted
        var fresh = widget.create_pango_context ();
        unowned Cairo.FontOptions? wanted = Pango.cairo_context_get_font_options (fresh);
        unowned Cairo.FontOptions? options = Pango.cairo_context_get_font_options (context);
        if (context.get_round_glyph_positions () == fresh.get_round_glyph_positions ()
            && (options == null ? wanted == null : wanted != null && options.equal (wanted))) {
            return;
        }
        Pango.cairo_context_set_font_options (context, wanted);
        context.set_round_glyph_positions (fresh.get_round_glyph_positions ());
        context.changed ();
        widget.queue_resize ();
        return;
    }
    unowned Cairo.FontOptions? current = Pango.cairo_context_get_font_options (context);
    if (current != null && current.get_hint_metrics () == Cairo.HintMetrics.ON && context.get_round_glyph_positions ()) {
        return;
    }
    var options = new Cairo.FontOptions ();
    if (current != null) {
        options.merge (current);
    }
    options.set_hint_metrics (Cairo.HintMetrics.ON);
    Pango.cairo_context_set_font_options (context, options);
    context.set_round_glyph_positions (true);
    context.changed ();
    widget.queue_resize ();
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

}
