/*
 * Copyright 2019-2026 elementary, Inc. (https://elementary.io)
 * Copyright 2012-2014 Victor Martinez <victoreduardm@gmail.com>
 * SPDX-License-Identifier: LGPL-3.0-or-later
 */

namespace Marble {

/**
 * An interface for sorting items.
 *
 * @since 0.3
 */
public interface SourceListSortable : SourceList.ExpandableItem {
    /**
     * Emitted after a user has re-ordered an item via DnD.
     *
     * @param moved The item that was moved to a different position by the user.
     * @since 0.3
     */
    public signal void user_moved_item (SourceList.Item moved);

    /**
     * Whether this item will allow users to re-arrange its children via DnD.
     *
     * This feature can co-exist with a sort algorithm (implemented
     * by {@link Marble.SourceListSortable.compare}), but
     * the actual order of the items in the list will always
     * honor that method. The sort function has to be compatible with
     * the kind of DnD reordering the item wants to allow, since the user can
     * only reorder those items for which //compare// returns 0.
     *
     * @return Whether the item's children can be re-arranged by users.
     * @since 0.3
     */
    public abstract bool allow_dnd_sorting ();

    /**
     * Should return a negative integer, zero, or a positive integer if ''a''
     * sorts //before// ''b'', ''a'' sorts //with// ''b'', or ''a'' sorts
     * //after// ''b'' respectively. If two items compare as equal, their
     * order in the sorted source list is undefined.
     *
     * In order to ensure that the source list behaves as expected, this
     * method must define a partial order on the source list tree; i.e. it
     * must be reflexive, antisymmetric and transitive. Not complying with
     * those requirements could make the program fall into an infinite loop
     * and freeze the user interface.
     *
     * Should return //0// to allow any pair of items to be sortable via DnD.
     *
     * @param a First item.
     * @param b Second item.
     * @return A //negative// integer if //a// sorts before //b//,
     *         //zero// if //a// equals //b//, or a //positive//
     *         integer if //a// sorts after //b//.
     * @since 0.3
     */
    public abstract int compare (SourceList.Item a, SourceList.Item b);
}


/**
 * A widget that can display a list of items organized in categories.
 *
 * The source list widget consists of a collection of items, some of which are also expandable (and
 * thus can contain more items). All the items displayed in the source list are children of the widget's
 * root item. Expandable items located at the root level are treated as categories, and only support text.
 *
 * Add items to {@link Marble.SourceList.root} (and to the expandable items inside it); any change
 * made afterwards to the items or their properties is ''automatically'' reflected by the widget.
 * Connect to {@link Marble.SourceList.item_selected} to know about the selection.
 *
 * The widget is a Gtk.ListView, in a Gtk.ScrolledWindow, over a flat list of the rows that are currently visible.
 */
public class SourceList : Gtk.Box {
    /**
     * A source list entry.
     *
     * Any change made to any of its properties will be ''automatically'' reflected
     * by the {@link Marble.SourceList} widget.
     *
     * @since 0.2
     */
    public class Item : Object {

        /**
         * Emitted when the user has finished editing the item's name.
         *
         * By default, if the name doesn't consist of white space, it is automatically assigned
         * to the {@link Marble.SourceList.Item.name} property. The default behavior can
         * be changed by overriding this signal.
         * @param new_name The item's new name (result of editing.)
         * @since 0.2
         */
        public virtual signal void edited (string new_name) {
            if (editable && new_name.strip () != "")
                this.name = new_name;
        }

        /**
         * The {@link Marble.SourceList.Item.activatable} icon was activated.
         *
         * @see Marble.SourceList.Item.activatable
         * @since 0.2
         */
        public virtual signal void action_activated () { }

        /**
         * Emitted when the item is double-clicked or when it is selected and one of the keys:
         * Space, Shift+Space, Return or Enter is pressed. This signal is //also// for
         * editable items.
         *
         * @since 0.2
         */
        public virtual signal void activated () { }

        /**
         * Parent {@link Marble.SourceList.ExpandableItem} of the item.
         * ''Must not'' be modified.
         *
         * @since 0.2
         */
        public ExpandableItem parent { get; internal set; }

        /**
         * The item's name. Primary and most important information.
         *
         * @since 0.2
         */
        public string name { get; set; default = ""; }

        /**
         * The item's tooltip. If set to null (default), the tooltip for the item will be the
         * contents of the {@link Marble.SourceList.Item.name} property.
         *
         * @since 5.3
         */
        public string? tooltip { get; set; default = null; }

        /**
         * Markup to be used instead of {@link Marble.SourceList.ExpandableItem.name}
         * This would mean that &, <, etc have to be escaped in the text, but basic formatting
         * can be done on the item with HTML style tags.
         *
         * Note: Only the {@link Marble.SourceList.ExpandableItem.name} property
         * is modified for editable items. So this property will be need to updated and
         * reformatted with editable items.
         *
         * @since 5.0
         */
         public string? markup { get; set; default = null; }

        /**
         * A badge shown next to the item's name.
         *
         * It can be used for displaying the number of unread messages in the "Inbox" item,
         * for instance.
         *
         * @since 0.2
         */
        public string? badge { get; set; default = ""; }

        /**
         * Whether the item starts where the category names do, keeping no room for an expander. For an item at the
         * top of the list that stands on its own, above the categories.
         */
        public bool flush { get; set; default = false; }

        /**
         * Whether the item's name can be edited from within the source list.
         *
         * When this property is set to //true//, users can edit the item by pressing
         * the F2 key, or by double-clicking its name.
         *
         * ''This property only works for selectable items''.
         *
         * @see Marble.SourceList.Item.selectable
         * @see Marble.SourceList.start_editing_item
         * @since 0.2
         */
        public bool editable { get; set; default = false; }

        /**
         * Whether the item should appear in the source list's tree or not.
         *
         * @since 0.2
         */
        public bool visible { get; set; default = true; }

        /**
         * Whether the item can be selected or not.
         *
         * Setting this property to true doesn't guarantee that the item will actually be
         * selectable, since there are other external factors to take into account, like the
         * item's {@link Marble.SourceList.Item.visible} property; whether the item is
         * a category; the parent item is collapsed, etc.
         *
         * @see Marble.SourceList.Item.visible
         * @since 0.2
         */
        public bool selectable { get; set; default = true; }

        /**
         * Primary icon.
         *
         * This property should be used to give the user an idea of what the item represents
         * (i.e. content type.)
         *
         * @since 0.2
         */
        public Icon icon { get; set; }

        /**
         * An activatable icon that works like a button.
         *
         * It can be used for e.g. showing an //"eject"// icon on a device's item.
         *
         * @see Marble.SourceList.Item.action_activated
         * @since 0.2
         */
        public Icon activatable { get; set; }

        /**
         * The tooltip for the activatable icon.
         *
         * @since 5.0
         */
        public string activatable_tooltip { get; set; default = ""; }

        /**
         * A bar under the name showing how full something is, from 0 to 1. Negative (the default) shows none.
         */
        public double usage { get; set; default = -1; }

        /**
         * Whether a spinner takes the place of the {@link Marble.SourceList.Item.activatable} icon, e.g. while a
         * volume is mounting.
         */
        public bool busy { get; set; default = false; }

        /**
         * Whether files can be dropped onto the item, see {@link Marble.SourceList.files_dropped}.
         */
        public bool drop_target { get; set; default = false; }

        /**
         * Whether the item can be dragged to another place, where its parent allows sorting at all. Turn it off for
         * one that is pinned.
         */
        public bool draggable { get; set; default = true; }

        /**
         * Whether files dropped just below the item are to be added to the list there, see
         * {@link Marble.SourceList.files_inserted}.
         */
        public bool insert_after { get; set; default = false; }

        /**
         * The item was clicked with the middle button, e.g. to open it in a new tab.
         */
        public virtual signal void middle_clicked () { }

        /**
         * Creates a new {@link Marble.SourceList.Item}.
         *
         * @param name Name of the item.
         * @return (transfer full) A new {@link Marble.SourceList.Item}.
         * @since 0.2
         */
        public Item (string name = "") {
            this.name = name;
        }

        /**
         * Invoked when the item is secondary-clicked or when the usual menu keys are pressed.
         *
         * Note that since Granite 5.0, right clicking on an item no longer selects/activates it, so
         * any context menu items should be actioned on the item instance rather than the selected item
         * in the SourceList
         *
         * @return A {@link GLib.Menu} or //null// if nothing should be displayed.
         * @since 0.2
         */
        public virtual GLib.Menu? get_context_menu () {
            return null;
        }
    }



    /**
     * An item that can contain more items.
     *
     * It supports all the properties inherited from {@link Marble.SourceList.Item},
     * and behaves like a normal item, except when it is located at the root level; in that case,
     * the following properties are ignored by the widget:
     *
     * * {@link Marble.SourceList.Item.selectable}
     * * {@link Marble.SourceList.Item.editable}
     * * {@link Marble.SourceList.Item.icon}
     * * {@link Marble.SourceList.Item.activatable}
     * * {@link Marble.SourceList.Item.badge}
     *
     * Root-level expandable items (i.e. Main Categories) are ''not'' displayed when they contain
     * zero visible children.
     *
     * @since 0.2
     */
    public class ExpandableItem : Item {

        /**
         * Emitted when an item is added.
         *
         * @param item Item added.
         * @see Marble.SourceList.ExpandableItem.add
         * @since 0.2
         */
        public signal void child_added (Item item);

        /**
         * Emitted when an item is removed.
         *
         * @param item Item removed.
         * @see Marble.SourceList.ExpandableItem.remove
         * @since 0.2
         */
        public signal void child_removed (Item item);

        /**
         * Emitted when the item is expanded or collapsed.
         *
         * @since 0.2
         */
        public virtual signal void toggled () { }

        /**
         * Whether the item is collapsible or not.
         *
         * When set to //false//, the item is //always// expanded and the expander is
         * not shown. Please note that this will also affect the value returned by the
         * {@link Marble.SourceList.ExpandableItem.expanded} property.
         *
         * @see Marble.SourceList.ExpandableItem.expanded
         * @since 0.2
         */
        public bool collapsible { get; set; default = true; }

        /**
         * Whether the item is expanded or not.
         *
         * The source list widget will obey the value of this property when possible.
         *
         * This property has no effect when {@link Marble.SourceList.ExpandableItem.collapsible}
         * is set to //false//. Also keep in mind that, __when set to //true//__, this property
         * doesn't always represent the actual expansion state of an item. For example, it might
         * be the case that an expandable item is collapsed because it has zero visible children,
         * but its //expanded// property value is still //true//; in such case, once one of the
         * item's children becomes visible, the item will be expanded again. Same applies to items
         * hidden behind a collapsed parent item.
         *
         * If obtaining the ''actual'' expansion state of an item is important,
         * use {@link Marble.SourceList.is_item_expanded} instead.
         *
         * @see Marble.SourceList.ExpandableItem.collapsible
         * @see Marble.SourceList.is_item_expanded
         * @since 0.2
         */
        private bool _expanded = false;
        public bool expanded {
            get { return _expanded || !collapsible; } // if not collapsible, always return true
            set {
                if (value != _expanded) {
                    _expanded = value;
                    toggled ();
                }
            }
        }

        /**
         * Number of children contained by the item.
         *
         * @since 0.2
         */
        public uint n_children {
            get { return children_list.size; }
        }

        /**
         * The item's children.
         *
         * This returns a newly-created list containing the children.
         * It's safe to iterate it while removing items with
         * {@link Marble.SourceList.ExpandableItem.remove}
         *
         * @since 0.2
         */
        public Gee.Collection<Item> children {
            owned get {
                // Create a copy of the children so that it's safe to iterate it
                // (e.g. by using foreach) while removing items.
                var children_list_copy = new Gee.ArrayList<Item> ();
                children_list_copy.add_all (children_list);
                return children_list_copy;
            }
        }

        private Gee.Collection<Item> children_list = new Gee.ArrayList<Item> ();

        /**
         * Creates a new {@link Marble.SourceList.ExpandableItem}
         *
         * @param name Title of the item.
         * @return (transfer full) A new {@link Marble.SourceList.ExpandableItem}.
         * @since 0.2
         */
        public ExpandableItem (string name = "") {
            base (name);
        }

        construct {
            editable = false;
        }

        /**
         * Checks whether the item contains the specified child.
         *
         * This method only considers the item's immediate children.
         *
         * @param item Item to search.
         * @return Whether the item was found or not.
         * @since 0.2
         */
        public bool contains (Item item) {
            return item in children_list;
        }

        /**
         * Adds an item.
         *
         * {@link Marble.SourceList.ExpandableItem.child_added} is fired after the item is added.
         *
         * While adding a child item, //the item it's being added to will set itself as the parent//.
         * Please note that items are required to have their //parent// property set to //null// before
         * being added, so make sure the item is removed from its previous parent before attempting
         * to add it to another item. For instance:
         * {{{
         * if (item.parent != null)
         *     item.parent.remove (item); // this will set item's parent to null
         * new_parent.add (item);
         * }}}
         *
         * @param item The item to add. Its parent __must__ be //null//.
         * @see Marble.SourceList.ExpandableItem.child_added
         * @see Marble.SourceList.ExpandableItem.remove
         * @since 0.2
         */
        public void add (Item item) requires (item.parent == null) {
            item.parent = this;
            children_list.add (item);
            child_added (item);
        }

        /**
         * Removes an item.
         *
         * The {@link Marble.SourceList.ExpandableItem.child_removed} signal is fired
         * //after removing the item//. Finally (i.e. after all the handlers have been invoked),
         * the item's {@link Marble.SourceList.Item.parent} property is set to //null//.
         * This has the advantage of letting signal handlers know the parent from which //item//
         * is being removed.
         *
         * @param item The item to remove. This will fail if item has a different parent.
         * @see Marble.SourceList.ExpandableItem.child_removed
         * @see Marble.SourceList.ExpandableItem.clear
         * @since 0.2
         */
        public void remove (Item item) requires (item.parent == this) {
            children_list.remove (item);
            child_removed (item);
            item.parent = null;
        }

        /** Emitted by {@link Marble.SourceList.ExpandableItem.move_child}. */
        public signal void child_moved (Item item);

        /**
         * The place of a child among its siblings, in the order they were added or moved to.
         */
        public int index_of_child (Item item) {
            return ((Gee.ArrayList<Item>) children_list).index_of (item);
        }

        /**
         * Moves a child to another place among its siblings, as a user's drag does.
         *
         * @param item The child to move.
         * @param position Where it goes, counted without the item itself.
         */
        public void move_child (Item item, int position) requires (item.parent == this) {
            var list = (Gee.ArrayList<Item>) children_list;
            list.remove (item);
            list.insert (position.clamp (0, list.size), item);
            child_moved (item);
        }

        /**
         * Removes all the items contained by the item. It works similarly to
         * {@link Marble.SourceList.ExpandableItem.remove}.
         *
         * @see Marble.SourceList.ExpandableItem.remove
         * @see Marble.SourceList.ExpandableItem.child_removed
         * @since 0.2
         */
        public void clear () {
            foreach (var item in children)
                remove (item);
        }

        /**
         * Expands the item and/or its children.
         *
         * @param inclusive Whether to also expand this item (true), or only its children (false).
         * @param recursive Whether to recursively expand all the children (true), or only
         * immediate children (false).
         * @see Marble.SourceList.ExpandableItem.expanded
         * @since 0.2
         */
        public void expand_all (bool inclusive = true, bool recursive = true) {
            set_expansion (this, inclusive, recursive, true);
        }

        /**
         * Collapses the item and/or its children.
         *
         * @param inclusive Whether to also collapse this item (true), or only its children (false).
         * @param recursive Whether to recursively collapse all the children (true), or only
         * immediate children (false).
         * @see Marble.SourceList.ExpandableItem.expanded
         * @since 0.2
         */
        public void collapse_all (bool inclusive = true, bool recursive = true) {
            set_expansion (this, inclusive, recursive, false);
        }

        private static void set_expansion (ExpandableItem item, bool inclusive, bool recursive, bool expanded) {
            if (inclusive)
                item.expanded = expanded;

            foreach (var child_item in item.children) {
                var child_expandable_item = child_item as ExpandableItem;
                if (child_expandable_item != null) {
                    if (recursive)
                        set_expansion (child_expandable_item, true, true, expanded);
                    else
                        child_expandable_item.expanded = expanded;
                }
            }
        }

        /**
         * Recursively expands the item along with its parent(s).
         *
         * @see Marble.SourceList.ExpandableItem.expanded
         * @since 0.2
         */
        public void expand_with_parents () {
            // Update parent items first due to GtkTreeView's working internals:
            // Expanding children before their parents would not always work, because
            // they could be obscured behind a collapsed row by the time the treeview
            // tries to expand them, obviously failing.
            if (parent != null)
                parent.expand_with_parents ();
            expanded = true;
        }

        /**
         * Recursively collapses the item along with its parent(s).
         *
         * @see Marble.SourceList.ExpandableItem.expanded
         * @since 0.2
         */
        public void collapse_with_parents () {
            if (parent != null)
                parent.collapse_with_parents ();
            expanded = false;
        }
    }




    /**
     * One visible line of the list: an item and its depth (0 for categories, which are
     * the expandable children of the root item).
     */
    private class Row : Object {
        public Item item { get; construct; }
        public int depth { get; construct; }

        public bool is_category {
            get { return depth == 0 && item is ExpandableItem; }
        }

        public Row (Item item, int depth) {
            Object (item: item, depth: depth);
        }
    }

    /**
     * The widget that displays a {@link Row}. It follows the properties of its item while bound.
     */
    private class RowWidget : Gtk.Box {
        private const int INDENTATION = 12;
        private const int EXPANDER_SIZE = 16;
        private const int GAP = 13;

        private unowned SourceList list;
        private Row? row = null;

        private Gtk.Box indent;
        private Gtk.Image primary_expander;
        private Gtk.Image icon;
        private Gtk.Stack text_stack;
        private Gtk.Label label;
        private Gtk.Entry entry;
        private Gtk.Label badge;
        private Gtk.Button action_button;
        private Gtk.Image action_image;
        private Gtk.Image secondary_expander;
        private bool is_editing = false;
        private Gtk.Box text_column;
        private Gtk.LevelBar usage;
        private Gtk.Spinner spinner;
        private bool _gap = false;
        private double grab_x;
        private double grab_y;

        /** The line's room under the row, while something dragged would go there */
        public bool gap {
            get { return _gap; }
            set {
                if (_gap != value) {
                    _gap = value;
                    margin_bottom = value ? GAP : 0;
                    queue_draw ();
                }
            }
        }

        public Item? bound_item {
            get { return row != null ? row.item : null; }
        }

        public bool editing {
            get { return is_editing; }
        }

        public RowWidget (SourceList list) {
            this.list = list;
        }

        construct {
            orientation = Gtk.Orientation.HORIZONTAL;
            spacing = 4;

            indent = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);

            primary_expander = new Gtk.Image () {
                pixel_size = EXPANDER_SIZE,
                width_request = EXPANDER_SIZE
            };

            icon = new Gtk.Image ();

            label = new Gtk.Label ("") {
                xalign = 0,
                hexpand = true,
                halign = Gtk.Align.FILL
            };

            entry = new Gtk.Entry () {
                hexpand = true
            };

            text_stack = new Gtk.Stack () {
                hexpand = true,
                hhomogeneous = false,
                vhomogeneous = false,
                transition_type = Gtk.StackTransitionType.NONE
            };
            text_stack.add_named (label, "label");
            text_stack.add_named (entry, "entry");
            text_stack.visible_child = label;

            badge = new Gtk.Label ("") {
                valign = Gtk.Align.CENTER,
                visible = false
            };
            badge.add_css_class ("badge");

            usage = new Gtk.LevelBar () { visible = false };
            usage.remove_offset_value (Gtk.LEVEL_BAR_OFFSET_LOW);
            usage.remove_offset_value (Gtk.LEVEL_BAR_OFFSET_HIGH);
            usage.remove_offset_value (Gtk.LEVEL_BAR_OFFSET_FULL);
            usage.add_css_class ("usage");

            text_column = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
                hexpand = true
            };
            text_stack.vexpand = true;
            text_column.append (text_stack);
            text_column.append (usage);

            spinner = new Gtk.Spinner () {
                valign = Gtk.Align.CENTER,
                visible = false
            };

            action_image = new Gtk.Image ();
            action_button = new Gtk.Button () {
                child = action_image,
                has_frame = false,
                valign = Gtk.Align.CENTER,
                visible = false
            };
            action_button.add_css_class ("flat");
            action_button.clicked.connect (on_action_clicked);

            secondary_expander = new Gtk.Image () {
                pixel_size = EXPANDER_SIZE,
                visible = false
            };
            secondary_expander.add_css_class ("category-expander");
            add_css_class ("source-row");

            append (indent);
            append (primary_expander);
            append (icon);
            append (text_column);
            append (spinner);
            append (badge);
            append (action_button);
            append (secondary_expander);

            var click = new Gtk.GestureClick () {
                button = 0,
                propagation_phase = Gtk.PropagationPhase.CAPTURE
            };
            click.pressed.connect (on_pressed);
            click.released.connect (on_released);
            add_controller (click);

            entry.activate.connect (commit_editing);

            var focus = new Gtk.EventControllerFocus ();
            focus.leave.connect (on_focus_left);
            entry.add_controller (focus);

            var key = new Gtk.EventControllerKey ();
            key.key_pressed.connect (on_entry_key);
            entry.add_controller (key);

            var drag = new Gtk.DragSource () {
                actions = Gdk.DragAction.MOVE | Gdk.DragAction.ASK,
                propagation_phase = Gtk.PropagationPhase.CAPTURE
            };
            drag.prepare.connect (on_drag_prepare);
            drag.drag_begin.connect (on_drag_begin);
            add_controller (drag);
            // So that claiming a click does not stop a drag of the same row
            drag.group (click);
        }

        private void on_action_clicked () {
            if (row != null) {
                row.item.action_activated ();
            }
        }

        private void on_focus_left () {
            finish_editing (list.commit_on_focus_leave);
        }

        private void commit_editing () {
            finish_editing (true);
        }

        private bool on_entry_key (uint keyval, uint keycode, Gdk.ModifierType state) {
            if (keyval == Gdk.Key.Escape) {
                finish_editing (false);
                return true;
            }

            return false;
        }

        public Gdk.ContentProvider? on_drag_prepare (double x, double y) {
            if (row == null || is_editing || !list.can_reorder (row.item)) {
                return null;
            }

            grab_x = x;
            grab_y = y;
            var value = GLib.Value (typeof (DraggedItem));
            value.set_object (new DraggedItem (row.item));
            return new Gdk.ContentProvider.for_value (value);
        }

        private void on_drag_begin (Gtk.DragSource source, Gdk.Drag drag) {
            // A see-through copy of the whole row, held where it was grabbed
            var copy = new Gtk.Snapshot ();
            copy.push_opacity (0.7);
            new Gtk.WidgetPaintable (this).snapshot (copy, get_width (), get_height ());
            copy.pop ();
            source.set_icon (copy.to_paintable (null), (int) grab_x, (int) grab_y);
        }

        public override void snapshot (Gtk.Snapshot snapshot) {
            base.snapshot (snapshot);
            if (_gap) {
                var color = get_color ();
                color.alpha = 0.3f;
                var line = Graphene.Rect ();
                line.init (12, get_height () + 6, get_width () - 24, 1);
                snapshot.append_color (color, line);
            }
        }

        public void bind (Row new_row) {
            row = new_row;
            var item = row.item;
            item.notify.connect (on_item_changed);

            var expandable = item as ExpandableItem;
            if (expandable != null) {
                expandable.toggled.connect (refresh);
                expandable.child_added.connect (on_children_changed);
                expandable.child_removed.connect (on_children_changed);
            }

            list.register_widget (item, this);
            gap = false;
            remove_css_class ("drop-into");
            refresh ();
        }

        public void unbind () {
            if (row == null) {
                return;
            }

            if (is_editing) {
                finish_editing (false);
            }

            var item = row.item;
            item.notify.disconnect (on_item_changed);

            var expandable = item as ExpandableItem;
            if (expandable != null) {
                expandable.toggled.disconnect (refresh);
                expandable.child_added.disconnect (on_children_changed);
                expandable.child_removed.disconnect (on_children_changed);
            }

            list.unregister_widget (item, this);
            row = null;
        }

        private void on_item_changed (ParamSpec pspec) {
            refresh ();
        }

        private void on_children_changed (Item item) {
            refresh ();
        }

        public void set_ellipsize (Pango.EllipsizeMode mode) {
            label.ellipsize = mode;
        }

        public void refresh () {
            if (row == null) {
                return;
            }

            var item = row.item;
            var expandable = item as ExpandableItem;
            bool category = row.is_category;

            bool places = list.places_style;
            indent.width_request = category ? 0 : int.max (row.depth - 1, 0) * INDENTATION;

            string expander_icon = expandable != null && expandable.expanded
                ? "pan-down-symbolic"
                : "pan-end-symbolic";

            bool can_expand = expandable != null && expandable.collapsible && expandable.n_children > 0;
            // The places style has no column for expanders unless there is something to expand
            primary_expander.visible = !category && !item.flush && (!places || can_expand);
            primary_expander.icon_name = expander_icon;
            primary_expander.opacity = can_expand ? 1.0 : 0.0;

            secondary_expander.visible = category && expandable.collapsible;
            if (secondary_expander.visible && expandable.expanded) {
                secondary_expander.add_css_class ("expanded");
            } else {
                secondary_expander.remove_css_class ("expanded");
            }
            secondary_expander.icon_name = expander_icon;

            icon.visible = !category && item.icon != null;
            icon.gicon = item.icon;
            // Where the expander is kept, it gives an icon its room; without it the name would touch
            icon.margin_end = item.flush ? 4 : 0;

            if (item.markup != null) {
                label.use_markup = true;
                label.label = item.markup;
            } else {
                label.use_markup = false;
                label.label = item.name;
            }

            label.ellipsize = list.ellipsize_mode;
            if (category) {
                label.add_css_class ("heading");
                label.add_css_class ("category-name");
            } else {
                label.remove_css_class ("heading");
                label.remove_css_class ("category-name");
            }

            bool show_badge = !category && item.badge != null && item.badge.strip () != "";
            badge.visible = show_badge;
            badge.label = show_badge ? item.badge : "";

            usage.visible = !category && item.usage >= 0;
            usage.value = item.usage.clamp (0, 1);
            spinner.visible = !category && item.busy;
            spinner.spinning = spinner.visible;
            action_button.visible = !category && !item.busy && item.activatable != null;
            action_image.gicon = item.activatable;
            action_button.tooltip_markup = item.activatable_tooltip != "" ? item.activatable_tooltip : null;

            apply_style (places, category);

            if (item.tooltip == null) {
                tooltip_text = item.name != "" ? item.name : null;
            } else if (item.tooltip != "") {
                tooltip_markup = item.tooltip;
            } else {
                tooltip_text = null;
            }
        }

        private void apply_style (bool places, bool category) {
            spacing = places ? 0 : 4;
            if (category) {
                add_css_class ("category-row");
            } else {
                remove_css_class ("category-row");
            }

            height_request = !places ? -1 : category ? 27 : usage.visible ? 30 : 28;
            icon.margin_start = places ? 12 : 0;
            icon.margin_end = places ? 6 : 0;
            icon.pixel_size = places ? 16 : -1;
            text_column.margin_start = places && category ? 6 : places && !icon.visible ? 34 : 0;
            // The bar stops where the eject button begins, whether or not there is one
            bool trailing = action_button.visible || spinner.visible;
            usage.margin_end = places && !trailing ? 34 : places ? 6 : 0;
            usage.margin_top = 0;
            text_column.valign = !places ? Gtk.Align.FILL : usage.visible ? Gtk.Align.START : Gtk.Align.CENTER;
            text_column.margin_top = places && usage.visible ? 6 : 0;
            action_button.margin_end = places ? 12 : 0;
            spinner.margin_end = places ? 12 : 0;
            secondary_expander.margin_end = places ? 6 : 0;
        }

        public void begin_editing () {
            if (row == null || is_editing) {
                return;
            }

            is_editing = true;
            entry.text = row.item.name;
            text_stack.visible_child = entry;
            entry.grab_focus ();
            entry.select_region (0, -1);
        }

        public void finish_editing (bool commit) {
            if (!is_editing || row == null) {
                return;
            }

            is_editing = false;
            var item = row.item;
            var text = entry.text;
            text_stack.visible_child = label;
            list.editing_finished (item);

            if (commit && item.editable) {
                item.edited (text);
            }
        }

        private bool is_over (Gtk.Widget? target, double x, double y) {
            var picked = pick (x, y, Gtk.PickFlags.DEFAULT);
            return picked != null && target != null && (picked == target || picked.is_ancestor (target));
        }

        // The places style opens a row at a click; GtkListView's own single click would also select on hover
        private void on_released (Gtk.GestureClick gesture, int n_press, double x, double y) {
            if (row == null || is_editing || row.is_category || n_press != 1 || !list.places_style
                || gesture.get_current_button () != Gdk.BUTTON_PRIMARY
                || is_over (action_button, x, y) || !contains (x, y)) {
                return;
            }

            list.click_item (row.item);
        }

        private void on_pressed (Gtk.GestureClick gesture, int n_press, double x, double y) {
            if (row == null || is_editing) {
                return;
            }

            var item = row.item;
            var expandable = item as ExpandableItem;
            uint button = gesture.get_current_button ();

            if (button == Gdk.BUTTON_SECONDARY) {
                if (list.select_on_secondary_click) {
                    list.select_by_user (item);
                }
                list.popup_context_menu (item, this, x, y);
                gesture.set_state (Gtk.EventSequenceState.CLAIMED);
                return;
            }

            if (button == Gdk.BUTTON_MIDDLE && !row.is_category) {
                item.middle_clicked ();
                gesture.set_state (Gtk.EventSequenceState.CLAIMED);
                return;
            }

            if (button != Gdk.BUTTON_PRIMARY) {
                return;
            }

            // The action button deals with its own clicks
            if (is_over (action_button, x, y)) {
                return;
            }

            list.stop_editing ();

            if (expandable != null) {
                bool unselectable = row.is_category || !item.selectable;
                bool on_expander = !row.is_category && is_over (primary_expander, x, y)
                    && primary_expander.opacity > 0;

                if (n_press == 1 && (unselectable || on_expander)) {
                    if (expandable.collapsible) {
                        expandable.expanded = !expandable.expanded;
                    }

                    gesture.set_state (Gtk.EventSequenceState.CLAIMED);
                    return;
                }
            }

            // Claimed, or the list takes the release for itself and it never gets here
            if (list.places_style && list.single_click && !row.is_category) {
                gesture.set_state (Gtk.EventSequenceState.CLAIMED);
                return;
            }

            if (n_press == 2 && !row.is_category && item.editable && item.selectable && is_over (label, x, y)) {
                // Start editing after the native handlers have finished
                Idle.add (() => {
                    if (list.has_item (item)) {
                        list.start_editing_item (item);
                    }

                    return Source.REMOVE;
                });
            }
        }
    }

    /** What a dragged row carries */
    private class DraggedItem : Object {
        public Item item { get; construct; }

        public DraggedItem (Item item) {
            Object (item: item);
        }
    }

    /** Where a drop would go: onto an item, or into a parent's list at a place */
    private struct DropSpot {
        public unowned Item? into;
        public unowned ExpandableItem? parent;
        public int index;
        public unowned RowWidget? gap_row;
        public unowned RowWidget? lit_row;
    }

    // Styling shared by every source list (the badge, mostly)
    private const string DEFAULT_STYLESHEET = """
        .source-list .category-name {
            font-weight: bold;
        }

        .source-list .badge {
            border-radius: 10px;
            padding: 1px 6px;
            font-size: smaller;
            font-weight: bold;
            background: alpha(currentColor, 0.15);
        }

    """;

    // What only this library's additions use: above the theme, whose list rules would win otherwise
    private const string PLACES_STYLESHEET = """
        .source-list .drop-into {
            background: color-mix(in srgb, currentColor 9%, transparent);
        }

        .source-list levelbar.usage trough { padding: 0; border: none; box-shadow: none; min-height: 3px; }
        .source-list levelbar.usage block { min-height: 3px; border: none; }

        /* The places style: a file manager's sidebar. Its geometry does not follow the theme's spacing, and Granite
           styles no such list, so the colours are ours. */
        .source-list-places, .source-list-places listview { background-color: #f1f1f1; }
        .source-list-places listview row {
            margin: 0; padding: 0; min-height: 0; border-radius: 0; background: none; box-shadow: none;
            outline: none; border: none;
        }
        .source-list-places listview row:hover > .source-row:not(.category-row) { background-color: #fbfbfb; }
        .source-list-places listview row:selected > .source-row:not(.category-row),
        .source-list-places listview row > .source-row.drop-into { background-color: #dfdfdf; }
        .source-list-places .category-name { opacity: 0.75; }
        .source-list-places row:not(:hover) .category-expander.expanded { opacity: 0; }
        .source-list-places .source-row button {
            padding: 0; margin-top: 0; margin-bottom: 0; min-width: 16px; min-height: 16px;
        }
        .source-list-places spinner { min-width: 16px; min-height: 16px; }
        .source-list-places entry {
            min-height: 26px; padding-top: 0; padding-bottom: 0; padding-left: 4px; padding-right: 4px;
            margin: 6px 2px 6px -1px;
        }
        .source-list-places .places-footer { border-top: 1px solid #c5c5c5; background-color: #e8e8e8; }
        .source-list-places .places-footer button, .source-list-places .places-footer button label {
            min-height: 29px; padding: 0; margin: 0; border-radius: 0; font-weight: 500; color: #333333;
        }
        .source-list-places.dark-scheme, .source-list-places.dark-scheme listview { background-color: #313131; }
        .source-list-places.dark-scheme listview row:hover > .source-row:not(.category-row) {
            background-color: #3b3b3b;
        }
        .source-list-places.dark-scheme listview row:selected > .source-row:not(.category-row),
        .source-list-places.dark-scheme listview row > .source-row.drop-into { background-color: #252525; }
        .source-list-places.dark-scheme .places-footer { border-top-color: #1c1c1c; background-color: #2b2b2b; }
        .source-list-places.dark-scheme .places-footer button,
        .source-list-places.dark-scheme .places-footer button label { color: #ffffff; }
        .source-list-places levelbar.usage block { background-image: none; box-shadow: none; }
        .source-list-places levelbar.usage block.filled { background-color: #6f6f6f; }
        .source-list-places levelbar.usage block.empty { background-color: #cbcbcb; }
        .source-list-places.dark-scheme levelbar.usage block.filled { background-color: #bdbdbd; }
        .source-list-places.dark-scheme levelbar.usage block.empty { background-color: #5a5a5a; }
    """;

    private const string TOKYO_STYLESHEET = """
        .source-list .badge { border-radius: 0; }
        .source-list levelbar.usage trough, .source-list levelbar.usage block { border-radius: 0; box-shadow: none; }
        .source-list-places, .source-list-places listview,
        .source-list-places.dark-scheme, .source-list-places.dark-scheme listview { background-color: @tokyo_side; }
        .source-list-places listview row:hover > .source-row:not(.category-row) {
            background-color: alpha(@tokyo_dim, 0.08);
        }
        .source-list-places listview row:selected > .source-row:not(.category-row),
        .source-list-places listview row > .source-row.drop-into { background-color: alpha(@tokyo_dim, 0.18); }
        .source-list-places .places-footer { border-top: 1px solid @tokyo_line; background-color: @tokyo_side; }
        .source-list-places .places-footer button, .source-list-places .places-footer button label {
            color: @text_color; box-shadow: none; border-radius: 0;
        }
        .source-list-places levelbar.usage block.filled { background-color: @tokyo_dim; }
        .source-list-places levelbar.usage block.empty { background-color: alpha(@tokyo_dim, 0.18); }
    """;

    private static bool stylesheet_added = false;

    public virtual signal void item_selected (Item? item) { }

    /**
     * Files were dropped onto an item whose {@link Marble.SourceList.Item.drop_target} is set. The application decides
     * what to do with them and which of the offered actions to take; {@link Gdk.DragAction.ASK} alone means the user
     * is to be asked. (x, y) is the pointer in this widget and state the keys held. Handlers may leave off the
     * arguments they do not need.
     */
    public signal void files_dropped (Item item, File[] files, Gdk.DragAction actions, double x, double y,
                                      Gdk.ModifierType state);

    /**
     * What dropping files here would do, asked while they hover: onto ''item'' when ''index'' is -1, otherwise into
     * ''item'' (an {@link Marble.SourceList.ExpandableItem}) as its child number ''index''. files may still be empty.
     * Return 0 to refuse: nothing is then highlighted. An action the source does not offer becomes
     * {@link Gdk.DragAction.ASK} where it offers that. With no handler, the first offered of copy, move, link and ask.
     */
    public signal Gdk.DragAction files_hover (Item item, int index, File[] files, Gdk.DragAction offered, double x,
                                              double y, Gdk.ModifierType state);

    /**
     * Files were dropped below an item whose {@link Marble.SourceList.Item.insert_after} is set, to be added to
     * ''parent'' as its child number ''index'', e.g. as bookmarks.
     */
    public signal void files_inserted (ExpandableItem parent, int index, File[] files, Gdk.DragAction actions,
                                       double x, double y, Gdk.ModifierType state);

    private bool _places_style = false;

    /**
     * The look and metrics of a file manager's sidebar: 28 pixel rows that reach both edges, a 16 pixel icon, a bar
     * for {@link Marble.SourceList.Item.usage}. Off by default.
     */
    public bool places_style {
        get { return _places_style; }
        set {
            _places_style = value;
            if (value) {
                add_css_class ("source-list-places");
                list_view.remove_css_class ("navigation-sidebar");
                width_request = 133;
            } else {
                remove_css_class ("source-list-places");
                list_view.add_css_class ("navigation-sidebar");
                width_request = -1;
            }

            list_view.single_click_activate = single_click && !value;
            foreach (var widget in widgets.values) {
                widget.refresh ();
            }
        }
    }

    /**
     * Whether rows can be dragged to a new place (inside a {@link Marble.SourceListSortable} that allows it) and
     * files can be dropped onto the list. Off by default.
     */
    public bool drag_and_drop { get; set; default = false; }

    private DropSpot spot;
    private Gtk.Box? footer = null;

    public delegate bool VisibleFunc (Item item);

    private ExpandableItem _root;
    public new ExpandableItem root {
        get { return _root; }
        set {
            if (_root != null) {
                detach_children (_root);
            }

            _root = value;
            _selected = null;
            attach_children (_root);
            mark_dirty ();
        }
    }

    /**
     * Whether opening an item's context menu with the secondary button also selects it. Turn it off where selecting
     * loads something, so a menu can be used on one item while another stays open.
     */
    public bool select_on_secondary_click { get; set; default = true; }

    private Item? _selected = null;
    public Item? selected {
        get { return _selected; }
        set {
            if (expand_on_select && value != null && value.parent != null) {
                value.parent.expand_with_parents ();
            }

            flush ();
            apply_selection (value, true);
        }
    }

    /**
     * Whether moving the focus away from a name being edited keeps what was typed. When off, leaving cancels, and only
     * Enter keeps it. {@link stop_editing} cancels at any time.
     */
    public bool commit_on_focus_leave { get; set; default = true; }

    /**
     * Whether setting {@link selected} opens the collapsed sections and folders around the item. When off the item is
     * selected where it is, out of sight until they are opened.
     */
    public bool expand_on_select { get; set; default = true; }

    private Pango.EllipsizeMode _ellipsize_mode = Pango.EllipsizeMode.END;
    public Pango.EllipsizeMode ellipsize_mode {
        get { return _ellipsize_mode; }
        set {
            _ellipsize_mode = value;
            foreach (var widget in widgets.values) {
                widget.set_ellipsize (value);
            }
        }
    }

    public bool editing {
        get { return edited != null; }
    }

    private bool single_click = false;
    public bool activate_on_single_click {
        set {
            single_click = value;
            list_view.single_click_activate = value && !places_style;
        }
    }

    private GLib.ListStore store;
    private Gtk.SingleSelection selection;
    private Gtk.ListView list_view;
    private Gtk.ScrolledWindow scrolled_window;
    private Gee.HashMap<Item, RowWidget> widgets = new Gee.HashMap<Item, RowWidget> ();
    private Gee.HashSet<Item> known = new Gee.HashSet<Item> ();
    private unowned VisibleFunc? filter_func = null;
    private bool dirty = false;
    private uint idle_id = 0;
    private bool syncing_selection = false;
    private Item? edited = null;
    private Item? pending_edit = null;

    public SourceList (ExpandableItem root = new ExpandableItem ()) {
        this.root = root;
    }

    construct {
        if (!stylesheet_added) {
            var display = Gdk.Display.get_default ();
            if (display != null) {
                var provider = new Gtk.CssProvider ();
                provider.load_from_string (DEFAULT_STYLESHEET);
                Gtk.StyleContext.add_provider_for_display (
                    display,
                    provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_FALLBACK
                );
                var places = new Gtk.CssProvider ();
                places.load_from_string (PLACES_STYLESHEET);
                Gtk.StyleContext.add_provider_for_display (display, places, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
                Tokyo.add_rules (TOKYO_STYLESHEET);
                stylesheet_added = true;
            }
        }

        store = new GLib.ListStore (typeof (Row));
        selection = new Gtk.SingleSelection (store) {
            autoselect = false,
            can_unselect = true
        };
        selection.notify["selected"].connect (on_selection_changed);

        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (on_row_setup);
        factory.bind.connect (on_row_bind);
        factory.unbind.connect (on_row_unbind);

        list_view = new Gtk.ListView (selection, factory) {
            hexpand = true,
            vexpand = true
        };
        list_view.add_css_class ("navigation-sidebar");
        list_view.add_css_class ("source-list");
        list_view.activate.connect (on_activate);

        var key_controller = new Gtk.EventControllerKey ();
        key_controller.key_pressed.connect (on_key_pressed);
        list_view.add_controller (key_controller);

        // Gtk.ScrolledWindow cannot be subclassed in GTK4
        orientation = Gtk.Orientation.VERTICAL;
        scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            vscrollbar_policy = Gtk.PolicyType.AUTOMATIC,
            hexpand = true,
            vexpand = true,
            child = list_view
        };
        append (scrolled_window);

        var drop = new Gtk.DropTarget (Type.INVALID, Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK
                                                     | Gdk.DragAction.ASK);
        drop.set_gtypes ({ typeof (DraggedItem), typeof (Gdk.FileList) });
        drop.preload = true;
        drop.enter.connect (on_drag_motion);
        drop.motion.connect (on_drag_motion);
        drop.leave.connect (clear_drop);
        drop.drop.connect (on_drop);
        list_view.add_controller (drop);
    }

    private void on_row_setup (Object obj) {
        ((Gtk.ListItem) obj).child = new RowWidget (this);
    }

    private void on_row_bind (Object obj) {
        var list_item = (Gtk.ListItem) obj;
        ((RowWidget) list_item.child).bind ((Row) list_item.item);
    }

    private void on_row_unbind (Object obj) {
        ((RowWidget) ((Gtk.ListItem) obj).child).unbind ();
    }

    /**
     * Pins an action under the list, such as "Connect Server…". Connect to the returned button.
     */
    public Gtk.Button add_footer_action (string label, string icon_name) {
        if (footer == null) {
            footer = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
            footer.add_css_class ("places-footer");
            append (footer);
        }

        var content = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { margin_start = 13 };
        content.append (new Gtk.Image.from_icon_name (icon_name) { pixel_size = 16 });
        content.append (new Gtk.Label (label) { ellipsize = Pango.EllipsizeMode.END, xalign = 0 });
        var button = new Gtk.Button () { child = content };
        button.add_css_class ("flat");
        footer.append (button);
        return button;
    }

    // Dragging rows about, and files onto them

    private bool can_reorder (Item item) {
        var sortable = item.parent as SourceListSortable;
        return item.draggable && drag_and_drop && sortable != null && sortable.allow_dnd_sorting ();
    }

    /** The row under a point of the list, the room for a drop line under it included */
    private RowWidget? row_at (double x, double y) {
        var widget = list_view.pick (x, y, Gtk.PickFlags.DEFAULT);
        while (widget != null && widget != list_view) {
            if (widget is RowWidget) {
                return (RowWidget) widget;
            }

            if (widget.get_first_child () is RowWidget) {
                return (RowWidget) widget.get_first_child ();
            }

            widget = widget.get_parent ();
        }

        return null;
    }

    private void show_spot (DropSpot next) {
        if (spot.gap_row != null && spot.gap_row != next.gap_row) {
            spot.gap_row.gap = false;
        }

        if (spot.lit_row != null) {
            spot.lit_row.remove_css_class ("drop-into");
        }

        spot = next;
        if (spot.gap_row != null) {
            spot.gap_row.gap = true;
        }

        if (spot.lit_row != null) {
            spot.lit_row.add_css_class ("drop-into");
        }
    }

    private void clear_drop () {
        show_spot (DropSpot ());
    }

    /**
     * Where something dragged would go at a height ''y'' of a row. Files go into the upper 16 pixels of a row and
     * below it from there on; a dragged row goes before or after the one under the pointer.
     */
    private DropSpot find_spot (RowWidget widget, double y, Item? dragged) {
        var found = DropSpot ();
        var item = widget.bound_item;
        if (item == null) {
            return found;
        }

        if (dragged != null) {
            var parent = dragged.parent;
            var sortable = parent as SourceListSortable;
            if (item == dragged || item.parent != parent || sortable == null || sortable.compare (dragged, item) != 0) {
                return found;
            }

            bool below = y >= widget.get_height () / 2.0;
            int index = parent.index_of_child (item) + (below ? 1 : 0);
            unowned RowWidget? line = widget;
            if (!below) {
                var previous = get_previous_item (item);
                line = previous != null ? widgets[previous] : null;
            }

            if (parent.index_of_child (dragged) < index) {
                index--;
            }

            found.parent = parent;
            found.index = index;
            found.gap_row = line;
        } else if (item.insert_after && y >= 16) {
            found.parent = item.parent;
            found.index = item.parent.index_of_child (item) + 1;
            found.gap_row = widget;
        } else if (item.drop_target) {
            found.into = item;
            found.lit_row = widget;
        }

        return found;
    }

    /** What a drag over a row, at a height of it, would do; 0 for nothing */
    private Gdk.DragAction drag_over (RowWidget? widget, double y, Item? dragged, Gdk.DragAction offered,
                                      File[] files = {}, double list_x = 0, double list_y = 0,
                                      Gdk.ModifierType state = 0) {
        if (widget == null) {
            clear_drop ();
        } else if (widget != spot.gap_row || y < widget.get_height ()) {
            // Over the line's own room the spot stays as it is
            show_spot (find_spot (widget, y, dragged));
        }

        if (spot.into == null && spot.parent == null) {
            return 0;
        }

        if (dragged != null) {
            // A source that only lets the user be asked
            return (offered & Gdk.DragAction.MOVE) == 0 && (offered & Gdk.DragAction.ASK) != 0
                ? Gdk.DragAction.ASK
                : Gdk.DragAction.MOVE;
        }

        var action = files_action (files, offered, list_x, list_y, state);
        if (action == 0) {
            clear_drop ();
        }

        return action;
    }

    // What dropping files on the spot shown would do, which the application may say
    private Gdk.DragAction files_action (File[] files, Gdk.DragAction offered, double x, double y,
                                         Gdk.ModifierType state) {
        if (!Signal.has_handler_pending (this, Signal.lookup ("files-hover", typeof (SourceList)), 0, false)) {
            Gdk.DragAction[] preferred = {
                Gdk.DragAction.COPY, Gdk.DragAction.MOVE, Gdk.DragAction.LINK, Gdk.DragAction.ASK
            };
            foreach (var choice in preferred) {
                if ((offered & choice) != 0) {
                    return choice;
                }
            }

            return 0;
        }

        Graphene.Point point = {};
        list_view.compute_point (this, { (float) x, (float) y }, out point);
        var action = files_hover (spot.into ?? spot.parent, spot.into != null ? -1 : spot.index, files, offered,
                                  point.x, point.y, state);
        if (action != 0 && (action & offered) == 0) {
            action = (offered & Gdk.DragAction.ASK) != 0 ? Gdk.DragAction.ASK : 0;
        }

        return action;
    }

    private Gdk.DragAction on_drag_motion (Gtk.DropTarget target, double x, double y) {
        if (!drag_and_drop) {
            return 0;
        }

        var widget = row_at (x, y);
        Graphene.Point from = { (float) x, (float) y };
        Graphene.Point point = { 0, 0 };
        if (widget != null && !list_view.compute_point (widget, from, out point)) {
            return 0;
        }

        unowned Value? value = target.get_value ();
        Item? dragged = null;
        if (value != null && value.holds (typeof (DraggedItem))) {
            dragged = ((DraggedItem) value.get_object ()).item;
        }

        File[] files = {};
        if (value != null && value.holds (typeof (Gdk.FileList))) {
            var list = (Gdk.FileList*) value.get_boxed ();
            foreach (var file in list->get_files ()) {
                files += file;
            }
        }

        var drop = target.get_current_drop ();
        return drag_over (widget, point.y, dragged,
                          drop != null ? drop.actions : Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                          files, x, y, target.get_current_event_state ());
    }

    private bool on_drop (Gtk.DropTarget target, Value value, double x, double y) {
        var drop = target.get_current_drop ();
        Graphene.Point point = {};
        list_view.compute_point (this, { (float) x, (float) y }, out point);
        return finish_drop (value, drop != null ? drop.actions : Gdk.DragAction.COPY, point.x, point.y,
                            target.get_current_event_state ());
    }

    // What a drag over an item's row, at a height of it, would do; for the tests, as a drag cannot be made there
    internal Gdk.DragAction drag_at (Item item, double y, Item? dragged,
                                     Gdk.DragAction offered = Gdk.DragAction.COPY | Gdk.DragAction.MOVE | Gdk.DragAction.LINK,
                                     File[] files = {}) {
        flush ();
        return drag_over (widgets[item], y, dragged, offered, files);
    }

    internal bool finish_drop (Value value, Gdk.DragAction actions, double x = 0, double y = 0,
                               Gdk.ModifierType state = 0) {
        var into = spot.into;
        var parent = spot.parent;
        int index = spot.index;
        clear_drop ();
        if (value.holds (typeof (DraggedItem))) {
            var item = ((DraggedItem) value.get_object ()).item;
            if (parent == null || item.parent != parent) {
                return false;
            }

            parent.move_child (item, index);
            ((SourceListSortable) parent).user_moved_item (item);
            return true;
        }

        var list = (Gdk.FileList*) value.get_boxed ();
        File[] files = {};
        foreach (var file in list->get_files ()) {
            files += file;
        }

        if (into != null) {
            files_dropped (into, files, actions, x, y, state);
        } else if (parent != null) {
            files_inserted (parent, index, files, actions, x, y, state);
        } else {
            return false;
        }

        return true;
    }

    ~SourceList () {
        if (idle_id != 0) {
            Source.remove (idle_id);
            idle_id = 0;
        }
    }

    // Item monitoring

    private void attach_children (ExpandableItem item) {
        item.child_added.connect_after (on_child_added);
        item.child_removed.connect_after (on_child_removed);
        item.child_moved.connect (on_child_moved);
        foreach (var child_item in item.children) {
            attach (child_item);
        }
    }

    private void detach_children (ExpandableItem item) {
        item.child_added.disconnect (on_child_added);
        item.child_removed.disconnect (on_child_removed);
        item.child_moved.disconnect (on_child_moved);
        foreach (var child_item in item.children) {
            detach (child_item);
        }
    }

    private void attach (Item item) {
        if (item in known) {
            return;
        }

        known.add (item);
        item.notify.connect (on_item_notify);

        var expandable = item as ExpandableItem;
        if (expandable != null) {
            expandable.toggled.connect (mark_dirty);
            attach_children (expandable);
        }
    }

    private void detach (Item item) {
        if (!(item in known)) {
            return;
        }

        known.remove (item);
        item.notify.disconnect (on_item_notify);

        var expandable = item as ExpandableItem;
        if (expandable != null) {
            expandable.toggled.disconnect (mark_dirty);
            detach_children (expandable);
        }

        if (item == _selected) {
            _selected = null;
        }

        if (item == edited) {
            edited = null;
        }
    }

    private void on_child_added (Item item) {
        attach (item);
        mark_dirty ();
    }

    private void on_child_removed (Item item) {
        detach (item);
        mark_dirty ();
    }

    private void on_child_moved (Item item) {
        mark_dirty ();
    }

    private void on_item_notify (ParamSpec pspec) {
        switch (pspec.name) {
            case "visible":
            case "collapsible":
            case "name":
                mark_dirty ();
                break;
            default:
                break;
        }
    }

    // Keeping the flat list of rows up to date

    private void mark_dirty () {
        dirty = true;
        if (idle_id == 0) {
            idle_id = Idle.add_full (Priority.HIGH_IDLE, () => {
                idle_id = 0;
                flush ();
                return Source.REMOVE;
            });
        }
    }

    private void flush () {
        if (!dirty) {
            return;
        }

        dirty = false;
        if (idle_id != 0) {
            Source.remove (idle_id);
            idle_id = 0;
        }

        var rows = new Gee.ArrayList<Row> ();
        flatten (_root, 0, rows);

        // Only replace the part that changed, so the widgets (and scroll position) of the rest stay
        uint old_n = store.get_n_items ();
        uint new_n = rows.size;
        uint prefix = 0;
        while (prefix < old_n && prefix < new_n) {
            var old_row = (Row) store.get_item (prefix);
            var new_row = rows[(int) prefix];
            if (old_row.item != new_row.item || old_row.depth != new_row.depth) {
                break;
            }

            prefix++;
        }

        uint suffix = 0;
        while (suffix < old_n - prefix && suffix < new_n - prefix) {
            var old_row = (Row) store.get_item (old_n - 1 - suffix);
            var new_row = rows[(int) (new_n - 1 - suffix)];
            if (old_row.item != new_row.item || old_row.depth != new_row.depth) {
                break;
            }

            suffix++;
        }

        Object[] additions = {};
        for (uint i = prefix; i < new_n - suffix; i++) {
            additions += rows[(int) i];
        }

        syncing_selection = true;
        store.splice (prefix, old_n - prefix - suffix, additions);
        syncing_selection = false;

        // The selected item keeps being the selected one while it is out of sight, e.g. in a collapsed
        // category, and is silently selected again when it comes back.
        sync_selection ();
    }

    private void flatten (ExpandableItem parent, int depth, Gee.List<Row> rows) {
        foreach (var child_item in visible_children (parent, depth)) {
            rows.add (new Row (child_item, depth));
            var expandable = child_item as ExpandableItem;
            if (expandable != null && expandable.expanded) {
                flatten (expandable, depth + 1, rows);
            }
        }
    }

    private Gee.List<Item> visible_children (ExpandableItem parent, int depth) {
        var result = new Gee.ArrayList<Item> ();
        foreach (var child_item in parent.children) {
            if (is_item_visible (child_item, depth)) {
                result.add (child_item);
            }
        }

        var sortable = parent as SourceListSortable;
        if (sortable != null) {
            result.sort ((a, b) => sortable.compare (a, b));
        }

        return result;
    }

    private bool is_item_visible (Item item, int depth) {
        bool item_visible = item.visible;

        // Empty categories are not displayed
        var expandable = item as ExpandableItem;
        if (item_visible && expandable != null && depth == 0) {
            uint n_visible_children = 0;
            foreach (var child_item in expandable.children) {
                if (child_item.visible) {
                    n_visible_children++;
                }
            }

            item_visible = n_visible_children > 0;
        }

        if (item_visible && filter_func != null) {
            item_visible = filter_func (item);
        }

        return item_visible;
    }

    private int depth_of (Item item) {
        int depth = 0;
        var ancestor = item.parent;
        while (ancestor != null && ancestor != _root) {
            depth++;
            ancestor = ancestor.parent;
        }

        return depth;
    }

    private int index_of (Item item) {
        uint n = store.get_n_items ();
        for (uint i = 0; i < n; i++) {
            if (((Row) store.get_item (i)).item == item) {
                return (int) i;
            }
        }

        return -1;
    }

    // Selection

    private void sync_selection () {
        int position = _selected != null ? index_of (_selected) : -1;
        syncing_selection = true;
        selection.selected = position >= 0 ? (uint) position : Gtk.INVALID_LIST_POSITION;
        syncing_selection = false;
    }

    private void on_selection_changed () {
        if (syncing_selection) {
            return;
        }

        uint position = selection.selected;
        if (position == Gtk.INVALID_LIST_POSITION) {
            return;
        }

        var row = (Row) store.get_item (position);
        if (row.is_category || !row.item.selectable) {
            // Not selectable: put the selection back where it was
            sync_selection ();
            return;
        }

        if (row.item != _selected) {
            _selected = row.item;
            item_selected (row.item);
        }
    }

    private void apply_selection (Item? item, bool scroll) {
        if (item == null) {
            syncing_selection = true;
            selection.selected = Gtk.INVALID_LIST_POSITION;
            syncing_selection = false;
            _selected = null;
            item_selected (null);
        } else if (item.selectable && !(item is ExpandableItem && depth_of (item) == 0)) {
            int position = index_of (item);
            if (position < 0 && expand_on_select) {
                return;
            }

            if (scroll && position >= 0) {
                list_view.scroll_to (position, Gtk.ListScrollFlags.NONE, null);
            }

            if (item != _selected) {
                _selected = item;
                sync_selection ();
                item_selected (item);
            } else {
                sync_selection ();
            }
        }
    }

    private void select_by_user (Item item) {
        if (item.selectable && !(item is ExpandableItem && depth_of (item) == 0)) {
            apply_selection (item, false);
        }
    }

    private void on_activate (uint position) {
        var row = store.get_item (position) as Row;
        if (row != null) {
            row.item.activated ();
        }
    }

    private bool on_key_pressed (uint keyval, uint keycode, Gdk.ModifierType state) {
        var modifiers = state & Gtk.accelerator_get_default_mod_mask ();
        var item = _selected;

        if (edited != null) {
            return false;
        }

        switch (keyval) {
            case Gdk.Key.F2:
                if (item != null && modifiers == 0 && item.editable) {
                    return start_editing_item (item);
                }

                break;
            case Gdk.Key.Menu:
            case Gdk.Key.F10:
                if (item != null && (keyval == Gdk.Key.Menu || modifiers == Gdk.ModifierType.SHIFT_MASK)) {
                    var widget = widgets[item];
                    if (widget != null) {
                        popup_context_menu (item, widget, widget.get_width () / 2.0, widget.get_height () / 2.0);
                        return true;
                    }
                }

                break;
            case Gdk.Key.Right:
            case Gdk.Key.Left:
                var expandable = item as ExpandableItem;
                if (expandable != null && modifiers == 0 && expandable.collapsible) {
                    bool expand = keyval == Gdk.Key.Right;
                    if (expandable.expanded != expand) {
                        expandable.expanded = expand;
                        return true;
                    }
                }

                break;
            default:
                break;
        }

        return false;
    }

    private void popup_context_menu (Item item, Gtk.Widget parent, double x, double y) {
        var menu_model = item.get_context_menu ();
        if (menu_model == null) {
            return;
        }

        var popover = new Gtk.PopoverMenu.from_model (menu_model) {
            has_arrow = false,
            halign = Gtk.Align.START
        };
        popover.set_parent (parent);
        popover.pointing_to = Gdk.Rectangle () { x = (int) x, y = (int) y, width = 1, height = 1 };
        popover.closed.connect (on_menu_closed);
        popover.popup ();
    }

    private void on_menu_closed (Gtk.Popover popover) {
        // Later, so that the chosen action still finds its way up from the popover
        Idle.add (() => {
            popover.unparent ();
            return Source.REMOVE;
        });
    }

    // What a released click on an item's row does in the places style
    internal void click_item (Item item) {
        if (single_click) {
            select_by_user (item);
            item.activated ();
        }
    }

    // What a drag starting on an item's row would carry
    internal Gdk.ContentProvider? drag_content_of (Item item) {
        flush ();
        var widget = widgets[item];
        return widget != null ? widget.on_drag_prepare (0, 0) : null;
    }

    // Row widgets, to reach them for editing

    private void register_widget (Item item, RowWidget widget) {
        widgets[item] = widget;
        if (item == pending_edit) {
            pending_edit = null;
            Idle.add (() => {
                if (widgets[item] == widget && widget.bound_item == item) {
                    widget.begin_editing ();
                }

                return Source.REMOVE;
            });
        }
    }

    private void unregister_widget (Item item, RowWidget widget) {
        if (widgets.has_key (item) && widgets[item] == widget) {
            widgets.unset (item);
        }
    }

    private void editing_finished (Item item) {
        if (edited == item) {
            edited = null;
        }

        list_view.grab_focus ();
    }

    // Public API

    public bool has_item (Item item) {
        if (item == _root) {
            return false;
        }

        var ancestor = item.parent;
        while (ancestor != null) {
            if (ancestor == _root) {
                return true;
            }

            ancestor = ancestor.parent;
        }

        return false;
    }

    public void set_filter_func (VisibleFunc? visible_func, bool refilter) {
        filter_func = visible_func;
        if (refilter) {
            this.refilter ();
        }
    }

    public void refilter () {
        mark_dirty ();
        flush ();
    }

    public bool is_item_expanded (Item item) requires (has_item (item)) {
        flush ();
        var expandable = item as ExpandableItem;
        return expandable != null && expandable.expanded && index_of (item) >= 0;
    }

    public bool start_editing_item (Item item) requires (has_item (item)) requires (item.editable)
    requires (item.selectable) {
        flush ();
        if (edited == item) {
            return false;
        }

        if (index_of (item) < 0) {
            warning ("Could not edit \"%s\": item not displayed", item.name);
            return false;
        }

        stop_editing ();
        edited = item;
        var widget = widgets[item];
        if (widget != null) {
            widget.begin_editing ();
        } else {
            // Not on screen: bring it in, and edit once its widget exists
            pending_edit = item;
            list_view.scroll_to (index_of (item), Gtk.ListScrollFlags.NONE, null);
        }

        return true;
    }

    public void stop_editing () {
        if (edited == null) {
            return;
        }

        var widget = widgets[edited];
        pending_edit = null;
        if (widget != null) {
            widget.finish_editing (false);
        }

        edited = null;
    }

    public bool scroll_to_item (
        Item item,
        bool expand_parents = true,
        bool use_align = false,
        float row_align = 0
    ) requires (has_item (item)) {
        if (expand_parents && item.parent != null) {
            item.parent.expand_with_parents ();
        }

        flush ();
        int position = index_of (item);
        if (position < 0) {
            return false;
        }

        list_view.scroll_to (position, Gtk.ListScrollFlags.NONE, null);
        return true;
    }

    public Item? get_previous_item (Item reference) requires (has_item (reference)) {
        flush ();
        var siblings = visible_children (reference.parent, depth_of (reference));
        int index = siblings.index_of (reference);
        return index > 0 ? siblings[index - 1] : null;
    }

    public Item? get_next_item (Item reference) requires (has_item (reference)) {
        flush ();
        var siblings = visible_children (reference.parent, depth_of (reference));
        int index = siblings.index_of (reference);
        return index >= 0 && index < siblings.size - 1 ? siblings[index + 1] : null;
    }

    public new Item? get_first_child (ExpandableItem parent) {
        return get_nth_child (parent, 0);
    }

    public new Item? get_last_child (ExpandableItem parent) {
        return get_nth_child (parent, (int) get_n_visible_children (parent) - 1);
    }

    public uint get_n_visible_children (ExpandableItem parent) {
        flush ();
        return visible_children (parent, parent == _root ? 0 : depth_of (parent) + 1).size;
    }

    private Item? get_nth_child (ExpandableItem parent, int index) {
        if (index < 0) {
            return null;
        }

        flush ();
        var children = visible_children (parent, parent == _root ? 0 : depth_of (parent) + 1);
        return index < children.size ? children[index] : null;
    }

    /** The vertical adjustment of the scrolled list. */
    public Gtk.Adjustment vadjustment {
        get { return scrolled_window.vadjustment; }
    }

    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        // Light text means a dark style, whichever way the application asked for it
        var color = get_color ();
        bool dark = color.red + color.green + color.blue > 1.5f;
        if (dark != has_css_class ("dark-scheme")) {
            if (dark) {
                add_css_class ("dark-scheme");
            } else {
                remove_css_class ("dark-scheme");
            }
        }
    }

    public new void grab_focus () {
        list_view.grab_focus ();
    }
}
}
