/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/* The flat window: no bar of its own, so a page and its header bar read as one surface, often beside a sidebar.
 *
 * Under Watson these widgets look like the boxes they are. A theme that can make a window see-through (Stained Glass)
 * turns each into one pane of glass, with what stands on it blended in, and needs nothing more from the app. The
 * contract with a theme is three style classes: "glass" on the window, "background glass-pane" on a page and "sidebar
 * glass-pane" on a sidebar. An app never writes them itself.
 *
 * Use FlatPage, FlatSidebar and FlatLayout, or mark a layout of your own with the functions in Marble.Flat.
 */
namespace Marble.Flat {
    private const string PANE = "glass-pane";

    // Marks `widget`, which holds its own header bar, as a flat page
    public void page (Gtk.Widget widget) {
        widget.add_css_class (Granite.STYLE_CLASS_BACKGROUND);
        widget.add_css_class (PANE);
        follow (widget);
    }

    // Marks `widget`, which holds its own header bar, as the sidebar beside a flat page
    public void sidebar (Gtk.Widget widget) {
        widget.add_css_class (Granite.STYLE_CLASS_SIDEBAR);
        widget.add_css_class (PANE);
        follow (widget);
    }

    /* Lets the window be see-through once every part of it is painted by something. A window with an unmarked part,
     * say a bar of its own across the top, is left alone, since that part would show the desktop through it.
     */
    private void follow (Gtk.Widget widget) {
        widget.map.connect (mark_window);
        if (widget.get_mapped ()) {
            mark_window (widget);
        }
    }

    private void mark_window (Gtk.Widget widget) {
        var child = widget;
        for (var parent = child.get_parent (); parent != null; parent = child.get_parent ()) {
            if (parent is Gtk.Window) {
                parent.add_css_class ("glass");
                return;
            }
            if (!fills (parent, child)) {
                return;
            }
            child = parent;
        }
    }

    // Whether what `parent` shows besides `child` is painted too
    private bool fills (Gtk.Widget parent, Gtk.Widget child) {
        var paned = parent as Gtk.Paned;
        if (paned != null) {
            var other = paned.start_child == child ? paned.end_child : paned.start_child;
            return other == null || painted (other);
        }

        // A Stack, Overlay, toast overlay or navigation view shows one child, or lays others over it
        if (!(parent is Gtk.Box) && !(parent is Gtk.Grid) && !(parent is Gtk.CenterBox)) {
            return true;
        }

        for (var sibling = parent.get_first_child (); sibling != null; sibling = sibling.get_next_sibling ()) {
            if (sibling != child && sibling.visible && !painted (sibling)) {
                return false;
            }
        }
        return true;
    }

    private bool painted (Gtk.Widget widget) {
        if (!widget.visible || widget is Gtk.Separator || widget.has_css_class (PANE)
            || widget.has_css_class (Granite.STYLE_CLASS_BACKGROUND)) {
            return true;
        }

        var paned = widget as Gtk.Paned;
        return paned != null && paned.start_child != null && paned.end_child != null
            && painted (paned.start_child) && painted (paned.end_child);
    }
}

// A flat page: append its header bar first, then what it shows
public class Marble.FlatPage : Gtk.Box {
    construct {
        orientation = VERTICAL;
        Flat.page (this);
    }
}

// The sidebar beside a flat page: append its header bar first, then the list
public class Marble.FlatSidebar : Gtk.Box {
    construct {
        orientation = VERTICAL;
        Flat.sidebar (this);
    }
}

// A sidebar beside a page, resizable, filling its window
public class Marble.FlatLayout : Gtk.Box {
    public Gtk.Paned paned { get; private set; }
    public FlatSidebar sidebar { get; private set; }
    public FlatPage page { get; private set; }

    construct {
        sidebar = new FlatSidebar ();
        page = new FlatPage () { hexpand = true };
        paned = new Gtk.Paned (HORIZONTAL) {
            start_child = sidebar, end_child = page, hexpand = true, vexpand = true,
            resize_start_child = false, shrink_start_child = false, shrink_end_child = false,
            position = 200
        };
        append (paned);
    }
}
