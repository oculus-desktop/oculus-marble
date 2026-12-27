/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/**
 * How an item looks in a {@link Marble.FileView}.
 */
[Flags]
public enum FileItemState {
    NONE = 0,
    /** A dot file or backup: the icon is dimmed */
    HIDDEN,
    /** Cut to the clipboard: the icon is half transparent */
    CUT,
    /** Cannot be reached at the moment (not mounted, offline): colourless and fainter than a cut file, name and all */
    UNAVAILABLE,
    /** Something is being dragged over it: looks hovered */
    DROP_TARGET,
    /** A picture: drawn on a card with a checkerboard behind it */
    IMAGE,
    /** A folder: its name opens it with a single click */
    FOLDER
}

/**
 * One file or folder, as a {@link Marble.FileView} shows it. The application's model holds these; Marble does nothing with
 * the file system itself. Emit {@link changed} when anything the item returns is different.
 */
public interface FileItem : GLib.Object {
    public signal void changed ();

    /** The name, with its extension */
    public abstract string get_display_name ();

    /** The theme icon for the folder or file type */
    public abstract GLib.Icon get_icon ();

    /** The icon of a folder that is expanded in a list */
    public virtual GLib.Icon get_open_icon () {
        return get_icon ();
    }

    /** A thumbnail for an icon box of `size` logical pixels, or null to show the icon */
    public virtual Gdk.Paintable? get_thumbnail (int size, int scale) {
        return null;
    }

    /** Emblem icon names, the lowest first */
    public virtual string[] get_emblems () {
        return {};
    }

    public virtual FileItemState get_state () {
        return FileItemState.NONE;
    }

    /** A colour to draw behind the name */
    public virtual bool get_color_tag (out Gdk.RGBA color) {
        color = {};
        return false;
    }

    /** What hovering the item says, where name tooltips are on; its name when null */
    public virtual string? get_tooltip () {
        return null;
    }

    /** A second, dimmer text: under the name in a grid, at the end of a row in columns. Null for none */
    public virtual string? get_note () {
        return null;
    }
}

}
