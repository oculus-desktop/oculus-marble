// Marble.SettingsView: tabs, search over preference rows, result activation, toasts, and that it is freed.
// It needs a display: ask-legacy-test.sh runs it under a headless compositor, or skips.
int failures = 0;
bool finalized = false;

void check (bool ok, string what) {
    if (!ok) {
        failures++;
        print ("FAIL: %s\n", what);
    }
}

void spin (uint milliseconds) {
    var loop = new MainLoop ();
    Timeout.add (milliseconds, () => {
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
}

void find_all (Gtk.Widget widget, Type type, GenericArray<unowned Gtk.Widget> found) {
    if (widget.get_type ().is_a (type)) {
        found.add (widget);
    }
    for (unowned var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        find_all (child, type, found);
    }
}

unowned Gtk.Widget find_one (Gtk.Widget root, Type type) {
    var found = new GenericArray<unowned Gtk.Widget> ();
    find_all (root, type, found);
    return found[0];
}

// The titles in the results list, "title|where"
string search (Marble.SettingsView view, string query) {
    var bar = (Gtk.SearchBar) find_one (view, typeof (Gtk.SearchBar));
    var entry = (Gtk.SearchEntry) find_one (view, typeof (Gtk.SearchEntry));
    bar.search_mode_enabled = true;
    entry.text = query;
    spin (400);

    var lists = new GenericArray<unowned Gtk.Widget> ();
    find_all (view, typeof (Gtk.ListBox), lists);
    foreach (unowned var list in lists) {
        if (((Gtk.ListBox) list).has_css_class ("boxed-list") && list.get_ancestor (typeof (Adw.PreferencesGroup)) == null) {
            var text = new StringBuilder ();
            for (unowned var row = list.get_first_child (); row != null; row = row.get_next_sibling ()) {
                var result = row as Adw.ActionRow;
                if (result != null) {
                    text.append ("%s|%s;".printf (result.title, result.subtitle));
                }
            }
            return text.str;
        }
    }
    return "(no list)";
}

int main () {
    Gtk.init ();
    Adw.init ();
    Granite.init ();
    typeof (Marble.SettingsView).ensure ();

    var first = new Adw.PreferencesPage ();
    var group = new Adw.PreferencesGroup () { title = "Tracking" };
    group.add (new Adw.SwitchRow () { title = "_Remember Passwords", use_underline = true });
    group.add (new Adw.ActionRow () { title = "Cookies", subtitle = "Kept by websites" });
    group.add (new Adw.ActionRow () { title = "Hidden cookies", visible = false });
    first.add (group);

    var second = new Adw.PreferencesPage ();
    var fonts = new Adw.PreferencesGroup () { title = "Fonts" };
    var expander = new Adw.ExpanderRow () { title = "Custom Fonts" };
    var serif = new Adw.ActionRow () { title = "Serif Font", activatable = true };
    expander.add_row (serif);
    fonts.add (expander);
    second.add (fonts);

    var view = new Marble.SettingsView ();
    view.add_page (first, "first", "Privacy");
    view.add_page (second, "second", "Appearance");
    var window = new Gtk.Window () { child = view, default_width = 640, default_height = 500 };
    window.present ();
    spin (300);

    check (view.visible_page_name == "first", "the first page shows");
    check (search (view, "password") == "Remember Passwords|Privacy › Tracking;", "a title is found without its mnemonic");
    check (search (view, "WEBSITES") == "Cookies|Privacy › Tracking;", "a subtitle is found whatever the case");
    check (search (view, "cookies") == "Cookies|Privacy › Tracking;", "a hidden row is not offered");
    check (search (view, "custom") == "Custom Fonts|Appearance › Fonts;", "an expander row is offered once");
    check (search (view, "nothing like it") == "", "no match, no rows");
    check (search (view, "serif") == "Serif Font|Appearance › Fonts;", "a row inside an expander is found");

    ((Gtk.SearchEntry) find_one (view, typeof (Gtk.SearchEntry))).activate ();
    spin (800);
    check (view.visible_page_name == "second", "a result switches to its page");
    check (expander.expanded, "a result opens its expander");
    var focus = window.focus_widget;
    check (focus != null && (focus == serif || focus.is_ancestor (serif)), "a result focuses its row");
    check (!((Gtk.SearchBar) find_one (view, typeof (Gtk.SearchBar))).search_mode_enabled, "a result closes the search");

    view.remove_page (second);
    check (search (view, "serif") == "", "a removed page is not searched");

    var one = new Granite.Toast ("One");
    var two = new Granite.Toast ("Two");
    view.add_toast (one);
    view.add_toast (two);
    check (one.parent == null && two.parent != null, "one toast at a time");

    view.narrow = true;
    spin (100);
    check (((Adw.ToolbarView) find_one (view, typeof (Adw.ToolbarView))).reveal_bottom_bars, "narrow shows the bottom tabs");

    view.weak_ref (() => { finalized = true; });
    window.destroy ();
    window = null;
    view = null;
    spin (500);
    check (finalized, "the view is freed with its window");

    // Inside someone else's navigation view: no second one, and subpages go on the outer
    var outer = new Adw.NavigationView ();
    var embedded = new Marble.SettingsView.for_navigation (true) { searchable = false };
    embedded.stack.add_titled (new Gtk.Label ("a"), "a", "A");
    outer.add (new Adw.NavigationPage (embedded, "Plug"));
    var host = new Gtk.Window () { child = outer };
    host.present ();
    spin (200);
    var inner = new GenericArray<unowned Gtk.Widget> ();
    find_all (embedded, typeof (Adw.NavigationView), inner);
    check (inner.length == 0, "an embedded view has no navigation view of its own");
    var sub = new Adw.NavigationPage (new Gtk.Label ("sub"), "Sub");
    embedded.push_subpage (sub);
    spin (400);
    check (outer.visible_page == sub, "its subpages are pushed onto the outer one");
    host.destroy ();

    var built = new Gtk.Builder.from_string ("""<interface><object class="MarbleSettingsView" id="v"><child>
        <object class="AdwPreferencesPage"><property name="name">one</property><property name="title">One</property></object>
        </child></object></interface>""", -1);
    check (((Marble.SettingsView) built.get_object ("v")).visible_page_name == "one", "pages can be children in a .ui file");

    print (failures == 0 ? "PASS\n" : "%d failures\n".printf (failures));
    return failures == 0 ? 0 : 1;
}
