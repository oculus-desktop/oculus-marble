/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

private class Sorted : Marble.SourceList.ExpandableItem, Marble.SourceListSortable {
    public bool allow_dnd_sorting () {
        return false;
    }

    public int compare (Marble.SourceList.Item a, Marble.SourceList.Item b) {
        return strcmp (a.name, b.name);
    }
}

private void test_selection_and_order () {
    var list = new Marble.SourceList ();
    var category = new Sorted () { name = "Account", expanded = true };
    var second = new Marble.SourceList.ExpandableItem ("b");
    var first = new Marble.SourceList.Item ("a");
    var nested = new Marble.SourceList.Item ("c");
    second.add (nested);
    category.add (second);
    category.add (first);
    list.root.add (category);

    assert_true (list.get_first_child (category) == first);
    assert_true (list.get_next_item (first) == second);

    Marble.SourceList.Item? picked = null;
    list.item_selected.connect ((item) => picked = item);

    // Selecting a nested item opens what it is in
    list.selected = nested;
    assert_true (picked == nested);
    assert_true (second.expanded);
    assert_true (list.is_item_expanded (second));

    // Categories cannot be selected, and a badge may be cleared
    nested.badge = null;
    list.selected = category;
    assert_true (list.selected == nested);

    category.remove (first);
    assert_true (list.get_first_child (category) == second);
}

public int main (string[] args) {
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.init (ref args);
    Test.add_func ("/source-list/selection-and-order", test_selection_and_order);
    return Test.run ();
}
