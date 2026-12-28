/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

// Laid over the two sheets below under Tokyo
private const string TOKYO_TAB_CSS = """
    tabbar.marble-tabs revealer > box, tabbar.marble-tabs.marble-lined revealer > box {
        background: @tokyo_side; color: @text_color; border-color: @tokyo_line; box-shadow: none;
    }
    tabbar.marble-tabs .start-action button, tabbar.marble-tabs .end-action button { border-radius: 0; }
    tabbar.marble-tabs tab, tabbar.marble-tabs.marble-lined tab { border-radius: 0; box-shadow: none; }
    tabbar.marble-tabs tab:hover { background: alpha(@tokyo_dim, 0.08); }
    tabbar.marble-tabs tab:selected, tabbar.marble-tabs.marble-lined tab:selected {
        background: alpha(@tokyo_dim, 0.18); box-shadow: inset 0 0 0 1px alpha(@tokyo_dim, 0.4);
        border-color: transparent;
    }
    tabbar.marble-tabs widget.left, tabbar.marble-tabs widget.right { background: none; }
    tabbar.marble-tabs .end-action button:disabled, tabbar.marble-tabs .end-action button:disabled image {
        color: alpha(@text_color, 0.45);
    }
    tabbar.marble-tabs tabbox > separator { background: @tokyo_line; box-shadow: none; }
""";

// Granite and libadwaita leave a file manager's tabs unstyled: the colours are ours, the geometry does not follow
// the theme's spacing
private const string TAB_CSS = """
    tabbar.marble-tabs revealer > box {
        min-height: 34px; padding: 0; margin: 0; box-shadow: none;
        background: #f3f3f3; border-bottom: 1px solid #dbdbdb; color: #333333;
    }
    tabbar.marble-tabs .start-action, tabbar.marble-tabs .end-action { padding: 0; margin: 0; }
    tabbar.marble-tabs .start-action button, tabbar.marble-tabs .end-action button {
        min-width: 28px; min-height: 26px; margin: 4px 3px; padding: 0; border-radius: 4px; background: none;
        box-shadow: none; border: none;
    }
    tabbar.marble-tabs .start-action button, tabbar.marble-tabs .end-action button {
        color: alpha(currentColor, 0.75);
    }
    tabbar.marble-tabs .start-action button:active, tabbar.marble-tabs .end-action button:active,
    tabbar.marble-tabs .end-action button:checked { background: alpha(currentColor, 0.12); }
    /* Nothing to reopen is still to be seen */
    tabbar.marble-tabs .end-action button:disabled, tabbar.marble-tabs .end-action button:disabled image {
        color: #979797; opacity: 1; filter: none; -gtk-icon-filter: none;
    }
    tabbar.marble-tabs.dark-scheme .end-action button:disabled,
    tabbar.marble-tabs.dark-scheme .end-action button:disabled image { color: #999999; }
    tabbar.marble-tabs tabbox { min-height: 34px; padding: 0; margin: 0; background: none; }
    tabbar.marble-tabs tabbox > separator { min-width: 0; margin: 0; padding: 0; opacity: 0; }
    tabbar.marble-tabs tabbox > widget { padding: 0; margin: 0; }
    tabbar.marble-tabs tab {
        min-height: 30px; min-width: 123px; margin: 1px 1px 1px -5px; padding: 0; border-radius: 3px; box-shadow: none;
        border: 1px solid transparent; background: none; background-clip: padding-box; font-weight: normal;
        outline: none;
    }
    tabbar.marble-tabs tab label { font-weight: normal; }
    tabbar.marble-tabs tab:hover { background-color: #e6e6e6; }
    tabbar.marble-tabs tab:selected {
        background-color: #ffffff; border-color: #c9c9c9 #d3d3d3 #cfcfcf #d3d3d3;
    }
    tabbar.marble-tabs tab button.tab-close-button {
        min-width: 16px; min-height: 16px; padding: 0; margin: 0 6px;
        background: none; box-shadow: none; border: none;
    }
    /* The title's room on the side away from the close button; libadwaita gives it 4 pixels more */
    tabbar.marble-tabs.marble-close-end tab { padding-left: 6px; }
    tabbar.marble-tabs.marble-close-start tab { padding-right: 6px; }
    tabbar.marble-tabs.marble-close-end .pinned tab, tabbar.marble-tabs.marble-close-start .pinned tab { padding: 0; }
    tabbar.marble-tabs tab button.tab-close-button > image { -gtk-icon-size: 16px; }

    /* The strip's cut-off ends fade out */
    tabbar.marble-tabs tabbox + * , tabbar.marble-tabs scrolledwindow undershoot { background: none; box-shadow: none; }
    tabbar.marble-tabs widget.left, tabbar.marble-tabs widget.right {
        min-width: 38px; box-shadow: none; border: none;
    }
    tabbar.marble-tabs widget.left { background: linear-gradient(to right, #f3f3f3, alpha(#f3f3f3, 0)); }
    tabbar.marble-tabs widget.right { background: linear-gradient(to left, #f3f3f3, alpha(#f3f3f3, 0)); }

    tabbar.marble-tabs:backdrop revealer > box { background: #fafafa; border-bottom-color: #e1e1e1; }
    tabbar.marble-tabs:backdrop tab:selected { background-color: #f8f8f8; border-color: #d0d0d0; }

    tabbar.marble-tabs.dark-scheme revealer > box { background: #2c2c2c; border-bottom-color: #282828; color: #ffffff; }
    tabbar.marble-tabs.dark-scheme tab:hover { background-color: #2e2e2e; }
    tabbar.marble-tabs.dark-scheme tab:selected { background-color: #333333; border-color: #252525; }
    tabbar.marble-tabs.dark-scheme widget.left { background: linear-gradient(to right, #2c2c2c, alpha(#2c2c2c, 0)); }
    tabbar.marble-tabs.dark-scheme widget.right { background: linear-gradient(to left, #2c2c2c, alpha(#2c2c2c, 0)); }
""";

// What the lined style changes: a line under the header bar, lines between tabs, no gap before the first
private const string LINED_TAB_CSS = """
    tabbar.marble-tabs.marble-lined revealer > box {
        border-top: 1px solid #cfcfcf; border-bottom-color: #ebebeb;
        box-shadow: inset 0 1px #e7e7e7, inset 0 -1px #f2f2f2;
    }
    /* The desktop theme's tabs: the outline is a shadow around the tab, so it sits a pixel in from the 1px border's place */
    tabbar.marble-tabs.marble-lined tab { margin: 2px 1px; border: none; }
    tabbar.marble-tabs.marble-lined .pinned tab { min-width: 32px; }
    tabbar.marble-tabs.marble-lined tab .tab-indicator { margin-right: 2px; }
    tabbar.marble-tabs.marble-lined tabbox > separator {
        min-width: 1px; margin: 7px 0; border: none; background: #b0b0b0; box-shadow: 1px 0 #cfcfcf;
    }
    /* libadwaita hides the ones beside the chosen tab and the one under the pointer */
    tabbar.marble-tabs.marble-lined tabbox > separator:not(.hidden) { opacity: 1; }
    tabbar.marble-tabs.marble-lined .start-action button, tabbar.marble-tabs.marble-lined .end-action button {
        color: currentColor;
    }
    /* A theme dims buttons in an unfocused window a second time */
    tabbar.marble-tabs.marble-lined:backdrop .start-action button:backdrop,
    tabbar.marble-tabs.marble-lined:backdrop .end-action button:backdrop {
        color: #333333; filter: opacity(0.5); background-image: none;
    }
    tabbar.marble-tabs.marble-lined.dark-scheme:backdrop .start-action button:backdrop,
    tabbar.marble-tabs.marble-lined.dark-scheme:backdrop .end-action button:backdrop { color: #ffffff; }
    tabbar.marble-tabs.marble-lined tab:selected {
        background-color: #ffffff;
        box-shadow: inset 0 -1px rgba(255, 255, 255, 0.2), inset 0 1px rgba(255, 255, 255, 0.3),
                    0 0 0 1px rgba(0, 0, 0, 0.16), 0 1px 1px rgba(0, 0, 0, 0.07), 0 1px 2px rgba(0, 0, 0, 0.08);
    }

    tabbar.marble-tabs.marble-lined:backdrop revealer > box {
        border-bottom-color: #f2f2f2; box-shadow: inset 0 1px #e7e7e7, inset 0 -1px #f9f9f9;
    }
    tabbar.marble-tabs.marble-lined:backdrop tabbox > separator { background: #b5b5b5; box-shadow: 1px 0 #d5d5d5; }
    tabbar.marble-tabs.marble-lined:backdrop tab:selected {
        background-color: #f8f8f8;
    }

    tabbar.marble-tabs.marble-lined.dark-scheme revealer > box {
        border-top-color: #131313; border-bottom-color: #272727;
        box-shadow: inset 0 1px #242424, inset 0 -1px #2b2b2b;
    }
    tabbar.marble-tabs.marble-lined.dark-scheme tabbox > separator { background: #131313; box-shadow: 1px 0 #1d1d1d; }
    tabbar.marble-tabs.marble-lined.dark-scheme tab:selected {
        background-color: #333333;
        box-shadow: inset 0 -1px rgba(255, 255, 255, 0.04), inset 0 1px rgba(255, 255, 255, 0.06),
                    inset 1px 0 rgba(255, 255, 255, 0.014), inset -1px 0 rgba(255, 255, 255, 0.014),
                    0 0 0 1px rgba(0, 0, 0, 0.24), 0 1px 1px rgba(0, 0, 0, 0.07), 0 1px 2px rgba(0, 0, 0, 0.08);
    }
    tabbar.marble-tabs.marble-lined.dark-scheme:backdrop revealer > box {
        background: #323232; border-bottom-color: #2c2c2c; box-shadow: inset 0 1px #242424, inset 0 -1px #313131;
    }
    tabbar.marble-tabs.marble-lined.dark-scheme:backdrop tabbox > separator { background: #151515; box-shadow: 1px 0 #212121; }
    tabbar.marble-tabs.marble-lined.dark-scheme:backdrop tab:selected {
        background-color: #313131;
    }
""";

/** Which application's tabs a bar gets */
public enum TabStyle {
    /** A file manager's */
    PLAIN,
    /** A browser's: lines under the header bar and between tabs, and narrow pinned tabs */
    LINED
}

/** Does for a tab bar what CSS cannot */
private class TabBarFollower : Object {
    private WeakRef bar;
    private WeakRef view;
    private uint idle_id = 0;

    public TabBarFollower (Adw.TabBar bar) {
        this.bar = WeakRef (bar);
        // Methods, so that the connections end with this object
        Adw.StyleManager.get_default ().notify["dark"].connect (on_dark_changed);
        bar.get_settings ().notify["gtk-decoration-layout"].connect (on_layout_changed);
        bar.notify["view"].connect (on_view_changed);
        update_scheme ();
        update_close_side ();
        watch_view ();
    }

    ~TabBarFollower () {
        if (idle_id != 0) {
            Source.remove (idle_id);
        }
    }

    private void on_dark_changed (ParamSpec pspec) {
        update_scheme ();
    }

    private void on_layout_changed (Object object, ParamSpec pspec) {
        update_close_side ();
    }

    private void on_view_changed (Object object, ParamSpec pspec) {
        watch_view ();
    }

    private void update_scheme () {
        var widget = (Gtk.Widget?) bar.get ();
        if (widget == null) {
            return;
        }

        if (Adw.StyleManager.get_default ().dark) {
            widget.add_css_class ("dark-scheme");
        } else {
            widget.remove_css_class ("dark-scheme");
        }
    }

    // An inverted bar has the close button at each tab's start. It goes to the end when the window's close button is
    // on the right. CSS cannot see which, so a class says it.
    private void update_close_side () {
        var widget = (Adw.TabBar?) bar.get ();
        if (widget == null) {
            return;
        }

        var layout = widget.get_settings ().gtk_decoration_layout ?? "";
        var colon = layout.index_of_char (':');
        var at_end = colon >= 0 && "close" in layout.substring (colon + 1);
        widget.inverted = !at_end;
        widget.remove_css_class (at_end ? "marble-close-start" : "marble-close-end");
        widget.add_css_class (at_end ? "marble-close-end" : "marble-close-start");
    }

    private void watch_view () {
        var old = (Adw.TabView?) view.get ();
        if (old != null) {
            old.page_attached.disconnect (on_page_attached);
        }

        var widget = (Adw.TabBar?) bar.get ();
        var next = widget != null ? widget.view : null;
        view = WeakRef (next);
        if (next != null) {
            next.page_attached.connect (on_page_attached);
            queue_unclip ();
        }
    }

    private void on_page_attached (Adw.TabPage page, int position) {
        queue_unclip ();
    }

    // The new tab's widget exists once the bar has heard of the page too
    private void queue_unclip () {
        if (idle_id == 0) {
            idle_id = Idle.add (on_idle);
        }
    }

    private bool on_idle () {
        idle_id = 0;
        var widget = (Gtk.Widget?) bar.get ();
        if (widget != null) {
            unclip (widget);
        }

        return Source.REMOVE;
    }

    /**
     * libadwaita puts 5 pixels between tabs and clips each to its room; the style draws them 4 pixels wider, so
     * the holders must not clip.
     */
    private static void unclip (Gtk.Widget widget) {
        var first = widget.get_first_child ();
        if (first != null && first.get_css_name () == "tab") {
            widget.overflow = Gtk.Overflow.VISIBLE;
            return;
        }

        for (var child = first; child != null; child = child.get_next_sibling ()) {
            unclip (child);
        }
    }
}

private static bool tab_css_added = false;

/**
 * Gives an Adw.TabBar a file manager's tabs: a 34 pixel bar, tabs of one width (at most 220) packed at the start,
 * the close button on the side of the window's own, faded ends when they overflow. Adds the ''marble-tabs'' style
 * class.
 *
 * The application supplies the buttons beside the tabs through the bar's ''start_action_widget'' (New Tab) and
 * ''end_action_widget'' (Closed Tabs), 16 pixel icons in plain buttons, and its own tooltips and context menu.
 */
public void style_tab_bar (Adw.TabBar bar, TabStyle style = TabStyle.PLAIN) {
    var display = Gdk.Display.get_default ();
    if (!tab_css_added && display != null) {
        var css = new Gtk.CssProvider ();
        css.load_from_string (TAB_CSS + LINED_TAB_CSS);
        Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
        Marble.Tokyo.add_rules (TOKYO_TAB_CSS);
        tab_css_added = true;
    }

    bar.autohide = false;
    bar.expand_tabs = false;
    bar.add_css_class ("marble-tabs");
    if (style == TabStyle.LINED) {
        bar.add_css_class ("marble-lined");
    } else {
        bar.remove_css_class ("marble-lined");
    }
    bar.set_data<TabBarFollower> ("marble-tab-follower", new TabBarFollower (bar));
}

}
