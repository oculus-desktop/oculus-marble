/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

namespace Marble {

/**
 * The address or path bar of a header bar: a button, a field and a refresh button, linked and bevelled. At rest the field shows
 * the application's own widget ({@link content}); while edited it is an entry that takes the whole bar. What the text
 * means, what is suggested for it and what the buttons do is the application's.
 */
public class NavigationBar : Gtk.Widget {
    public const int HEIGHT = 27;
    public const int FLAT_HEIGHT = 32;
    private const int HEADER_HEIGHT = 40;
    public const int MINIMUM_WIDTH = 254;
    /** Up to here the bar is as wide as the room it has */
    public const int TIGHTENING_WIDTH = 560;
    public const int MAXIMUM_WIDTH = 860;
    /** The room in which the bar reaches its maximum */
    private const int FULL_ROOM = TIGHTENING_WIDTH + 3 * (MAXIMUM_WIDTH - TIGHTENING_WIDTH);
    /** The width a field with little in it asks for */
    private const int FIELD_WIDTH = 432;
    /** What is kept free beside a bar off the header's centre: in the centre, and filling the room between the buttons */
    private const int CENTRE_SPACING = 11;
    private const int FILL_SPACING = 12;
    /** More than any header: asked for by a bar that is to have all the room */
    private const int ALL_ROOM = 8192;
    /** The loading overlay: a pill this far in from the bar's ends, its trough as far in again */
    private const int OSD_INSET = 6;
    private const int OSD_HEIGHT = 21;
    private const int TROUGH_Y = 6;
    private const int TROUGH_HEIGHT = 9;
    private const int POPOVER_GAP = 7;
    private const int FLAT_POPOVER_GAP = 6;
    private const int LINE_HEIGHT = 2;

    /**
     * Return was pressed in the field, with these modifiers, and editing has not ended yet. A handler that returns
     * true has dealt with it: {@link accepted} is not emitted and editing goes on
     */
    public signal bool return_pressed (Gdk.ModifierType modifiers);
    /** The left button was clicked, and it has no {@link left_popover} */
    public signal void left_activated ();
    public signal void refresh ();
    public signal void stop ();
    /** Editing began: the field holds the starting text */
    public signal void edit_started ();
    public signal void edit_ended ();
    /** Return, or the go button */
    public signal void accepted (string text);
    /** The person changed the text: the moment to suggest or to complete */
    public signal void text_edited (string text);
    /** Up (-1) or down (1) while suggestions are shown */
    public signal void suggestion_move (int delta);

    /** What editing starts from: the full address or path */
    public string address { get; set; default = ""; }
    /** Whether a click in the field selects the whole text, or puts the caret where it was clicked */
    public bool select_all_on_click { get; set; default = true; }
    /** Keeps the buttons while editing, the right one becoming a go button, instead of the field taking the whole bar */
    public bool keep_buttons_while_editing { get; set; default = false; }
    /**
     * Fills all the room it is given, such as what a header bar's buttons leave, as a file manager's path bar does,
     * instead of being centred and no wider than {@link MAXIMUM_WIDTH}. The gaps beside it are the header's
     */
    public bool fill_header { get; set; default = false; }
    /**
     * The look and size of a browser's address bar: evenly coloured parts without the path bar's shading, 32 pixels
     * tall, all the room there is about the header's centre, and suggestions that stay when the field is cleared
     */
    public bool flat { get; set; default = false; }
    /** Shows {@link progress} as a thin line along the bottom of the bar instead of a trough over its top */
    public bool progress_line { get; set; default = false; }
    /** A click on the header bar the bar is in, outside the field, leaves editing on */
    public bool keep_editing_on_header_click { get; set; default = false; }
    /**
     * The height of the header bar the bar is put in, with the bar centred in it; a header with taller things in it is
     * as tall as they make it. 40 is the shared design's. 0 leaves the header as its theme has it
     */
    public int header_height { get; set; default = HEADER_HEIGHT; }
    /** Whether there is a button at the start, the bar's own or {@link left_widget} */
    public bool show_left_button { get; set; default = true; }
    /** Whether there is a button at the end. Without either, the field alone is the bar */
    public bool show_right_button { get; set; default = true; }
    /** Whether a click beside the content, or Ctrl+L, starts editing; {@link start_editing} does in any case */
    public bool editable { get; set; default = true; }
    public string placeholder { get; set; default = ""; }
    public string search_placeholder { get; set; default = ""; }
    public bool editing { get; private set; default = false; }
    public bool searching { get; private set; default = false; }

    private string _left_icon_name = "view-more-symbolic";
    public string left_icon_name {
        get { return _left_icon_name; }
        set {
            _left_icon_name = value;
            left_button.icon_name = value;
        }
    }

    public string? left_tooltip {
        get { return left_button.tooltip_text; }
        set { left_button.tooltip_text = value; }
    }

    private Gtk.Popover? _left_popover = null;
    /** A menu the left button opens */
    public Gtk.Popover? left_popover {
        get { return _left_popover; }
        set {
            if (_left_popover != null) {
                _left_popover.unparent ();
            }
            _left_popover = value;
            if (value != null) {
                value.set_parent (left_button);
            }
        }
    }

    private Gtk.Widget? _left_widget = null;
    /**
     * The application's own widget in the left button's place, shown and hidden as that button is; a button or menu
     * button takes its look. The left icon, tooltip, popover and {@link left_activated} belong to the bar's own button
     */
    public Gtk.Widget? left_widget {
        get { return _left_widget; }
        set {
            var old = _left_widget;
            if (old != null) {
                old.remove_css_class ("nav-part");
                old.remove_css_class ("nav-start");
                bar.remove (old);
            }
            _left_widget = value;
            if (value != null) {
                value.add_css_class ("nav-part");
                value.add_css_class ("nav-start");
                bar.prepend (value);
            }
            update ();
        }
    }

    /**
     * The right button, to tie to an action or to watch for other clicks. While it has an action name the action
     * decides its sensitivity, and {@link refresh} and {@link stop} are not emitted
     */
    public Gtk.Button action_button {
        get { return right_button; }
    }

    /**
     * The text field being edited: a {@link Gtk.Editable} whose insertions and deletions can be watched, with input
     * hints, an extra menu, the selection, the caret and the keyboard focus
     */
    public Gtk.Text text_field {
        get { return entry_text; }
    }

    /** Whether an input method is composing text in the field */
    public bool composing { get; private set; default = false; }

    private Gtk.Widget? _content = null;
    /** What the field shows at rest: crumbs, or a centred address. Without one, the placeholder */
    public Gtk.Widget? content {
        get { return _content; }
        set {
            if (_content != null) {
                holder.remove (_content);
            }
            _content = value;
            if (value != null) {
                value.hexpand = true;
                holder.append (value);
            }
            update ();
        }
    }

    private bool _loading = false;
    /** While loading the right button stops it */
    public bool loading {
        get { return _loading; }
        set {
            _loading = value;
            update ();
        }
    }

    private bool _can_refresh = true;
    public bool can_refresh {
        get { return _can_refresh; }
        set {
            _can_refresh = value;
            update ();
        }
    }

    private double _progress = 0;
    /** The part of the progress bar, drawn over the top of the bar, that is filled: 0 (no progress bar) to 1 */
    public double progress {
        get { return _progress; }
        set {
            _progress = value.clamp (0, 1);
            show_progress ();
        }
    }

    /** The text being edited */
    public string text {
        get { return entry.text; }
        set {
            quiet = true;
            entry.text = value;
            entry.set_position (-1);
            quiet = false;
            bring_back_clear_icon (value);
        }
    }

    /** An icon at the start of the entry, such as the magnifier of a search */
    public string? entry_icon_name {
        owned get { return entry.primary_icon_name; }
        set { entry.primary_icon_name = value; }
    }

    /** The popover under the bar, as wide as it, for suggestions or search results */
    public Gtk.Popover suggestions { get; private set; }

    private Gtk.Box bar;
    private Gtk.Box field;
    private Gtk.Box holder;
    private Gtk.Label empty;
    private Gtk.Button left_button;
    private Gtk.Button right_button;
    private Gtk.Entry entry;
    private Gtk.Box osd;
    private Gtk.Box trough;
    private Gtk.Box fill;
    private Gtk.Label ghost;
    private Gtk.Text entry_text;
    private string start_text = "";
    /** What the last edit left, and where its caret and selection were */
    private string? left_text = null;
    private int left_bound = 0;
    private int left_caret = 0;
    private bool left_modified = false;
    private bool quiet = false;
    private bool modified = false;
    private int bar_x = 0;
    private int bar_width = 0;
    /** The width the content asks for, kept while editing */
    private int needed = FIELD_WIDTH;
    private uint fit_idle = 0;
    private WeakRef previous_focus;
    /* Unowned: a window that is destroyed lets go of us only once nothing holds it */
    private unowned Gtk.Root? watched_root = null;
    private string? header_style = null;
    private Gtk.GestureClick? outside = null;

    class construct {
        set_css_name ("navigationbar");
    }

    static construct {
        var css = new Gtk.CssProvider ();
        css.load_from_string (CSS);
        var display = Gdk.Display.get_default ();
        if (display != null) {
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
        Tokyo.add_rules (TOKYO_CSS);
    }

    // Laid over the sheet below under Tokyo; one rule here covers every state the sheet below tells apart
    private const string TOKYO_CSS = """
        navigationbar, navigationbar.nav-flat { --nav-accent: @accent_color; --nav-ring: alpha(@tokyo_dim, 0.25); }
        navigationbar .nav-part {
            background: alpha(@tokyo_dim, 0.04); background-clip: padding-box; border-color: alpha(@tokyo_dim, 0.4);
            border-radius: 0; box-shadow: none; -gtk-icon-shadow: none; color: @text_color;
        }
        navigationbar:backdrop .nav-part { color: alpha(@text_color, 0.6); }
        navigationbar button.nav-part:hover, navigationbar menubutton.nav-part:hover {
            background: alpha(@tokyo_dim, 0.08);
        }
        navigationbar button.nav-part:checked, navigationbar menubutton.nav-part > button:checked {
            background: alpha(@tokyo_dim, 0.18); box-shadow: none;
        }
        navigationbar button.nav-part:active { background: alpha(@tokyo_dim, 0.22); box-shadow: none; }
        navigationbar button.nav-part:disabled { color: alpha(@tokyo_dim, 0.4); box-shadow: none; }
        navigationbar button.nav-part:focus-visible { outline: var(--focus-outline, 1px solid @tokyo_dim); }
        navigationbar .nav-field { color: @tokyo_dim; }
        navigationbar .nav-field breadcrumbs, navigationbar .nav-field button, navigationbar .nav-completion {
            border-radius: 0; color: @text_color;
        }
        navigationbar:backdrop .nav-field button, navigationbar:backdrop .nav-field button:backdrop,
        navigationbar:backdrop .nav-field breadcrumbs { color: alpha(@text_color, 0.6); filter: none; }
        navigationbar .nav-field button:focus-visible { outline: var(--focus-outline, 1px solid @tokyo_dim); }
        navigationbar .nav-dim, navigationbar entry.nav-entry > text > placeholder,
        navigationbar entry.nav-entry > image, navigationbar entry.nav-entry > image:hover { color: @tokyo_dim; }
        navigationbar .nav-field.editing {
            background: alpha(@tokyo_dim, 0.08); color: @text_color; border: 1px solid alpha(@tokyo_dim, 0.25);
            border-radius: 0; box-shadow: none;
        }
        navigationbar .nav-field.whole { border-radius: 0; }
        navigationbar entry.nav-entry > text > selection {
            background-color: @selected_bg_color; color: @selected_fg_color;
        }
        navigationbar .nav-osd {
            background: @tokyo_card; border: 1px solid @tokyo_line; border-radius: 0; box-shadow: none;
        }
        navigationbar .nav-trough { background: alpha(@tokyo_dim, 0.18); border-color: @tokyo_line; border-radius: 0; }
        navigationbar .nav-fill { background: @accent_color; border-color: @accent_color; border-radius: 0; }
        navigationbar .nav-line, navigationbar.nav-flat .nav-line { background: @accent_color; }
        navigationbar .nav-track, navigationbar.nav-flat .nav-track { background: alpha(@tokyo_dim, 0.1); }
        navigationbar popover.nav-popover > contents {
            background: @tokyo_card; color: @text_color; border: 1px solid @tokyo_line; border-radius: 0;
            box-shadow: none;
        }
        navigationbar popover.nav-popover list > row:hover, navigationbar popover.nav-popover listview > row:hover,
        navigationbar popover.nav-popover gridview > child:hover {
            background: alpha(@tokyo_dim, 0.08); box-shadow: none;
        }
        navigationbar popover.nav-popover list > row:selected,
        navigationbar popover.nav-popover listview > row:selected,
        navigationbar popover.nav-popover gridview > child:selected {
            background: alpha(@tokyo_dim, 0.18); box-shadow: none;
        }
    """;

    // The look is the desktop theme's (elementary's), drawn here because applications run another theme. The greys are
    // fixed, light and dark ("night"); everything coloured is made from the system's accent, which Granite gives as
    // --accent-color. Spacing is set to nothing first, so that no theme's padding moves anything
    private const string CSS = """
        navigationbar, navigationbar > box, navigationbar .nav-part, navigationbar .nav-field > box,
        navigationbar .nav-part > image, navigationbar entry.nav-entry {
            margin: 0; padding: 0; border: none; border-spacing: 0; min-width: 0; min-height: 0; box-shadow: none;
        }
        navigationbar {
            font-weight: normal;
            --nav-accent: var(--accent-color, @accent_color);
            /* The accent at one lightness, whichever it is, and no stronger than shows at that lightness */
            --nav-ring: oklab(from var(--nav-accent) 0.73 calc(a * 0.905 - 0.0124) max(b, -0.127));
        }
        navigationbar .nav-part {
            background: #fbfbfb; background-clip: padding-box; border-radius: 0; outline-offset: -3px;
            transition: none; text-shadow: none; font-weight: normal; opacity: 1; filter: none;
            -gtk-icon-shadow: none; color: #333333; transform: none;
            background-image: linear-gradient(to bottom, #fbfbfb 13px, #fafafa 13px, #fafafa 24px, #fbfbfb 24px);
            background-origin: padding-box;
            border-top: 1px solid #c8c8c8; border-bottom: 1px solid #c8c8c8;
            box-shadow: inset 0 1px #fcfcfc, 0 1px rgba(0, 0, 0, 0.14);
        }
        /* A menu button as the left part: it is the frame, and the button in it is bare */
        navigationbar menubutton.nav-part > button {
            margin: 0; padding: 0; min-width: 24px; min-height: 0; border: none; background: none; box-shadow: none;
            color: inherit;
        }
        navigationbar button.nav-part, navigationbar menubutton.nav-part {
            min-width: 24px; min-height: 25px; -gtk-icon-size: 16px;
            border-left: 1px solid #c8c8c8; border-right: 1px solid #c8c8c8;
        }
        navigationbar .nav-field { color: #969696; }
        navigationbar .nav-field breadcrumbs { color: #333333; }
        /* A button as the resting content is plain text that the keyboard can reach */
        navigationbar .nav-field button {
            margin: 0; padding: 0; min-width: 0; min-height: 0; border: none; border-radius: 3px; background: none;
            box-shadow: none; transition: none; text-shadow: none; font-weight: normal; color: #333333;
            outline-offset: -3px; transform: none;
        }
        navigationbar .nav-start:dir(ltr), navigationbar .nav-end:dir(rtl) { border-radius: 3px 0 0 3px; }
        navigationbar .nav-end:dir(ltr), navigationbar .nav-start:dir(rtl) { border-radius: 0 3px 3px 0; }
        navigationbar .nav-field.nav-start:dir(ltr), navigationbar .nav-field.nav-end:dir(rtl) {
            border-left: 1px solid #c8c8c8;
        }
        navigationbar .nav-field.nav-end:dir(ltr), navigationbar .nav-field.nav-start:dir(rtl) {
            border-right: 1px solid #c8c8c8;
        }
        navigationbar .nav-field.nav-start.nav-end { border-radius: 3px; }
        navigationbar button.nav-part:disabled { color: #c9c9c9; }
        navigationbar button.nav-part:disabled > image { opacity: 1; filter: none; }
        navigationbar button.nav-part:active, navigationbar button.nav-part:checked {
            margin: 0; transform: none; outline: none; background: #eeeeee; background-clip: padding-box; border-color: #bebebe;
            box-shadow: inset 0 1px #d8d8d8, inset 0 -1px #e3e3e3, inset 1px 0 #e3e3e3, inset -1px 0 #e3e3e3,
                        0 1px #fbfbfb;
        }
        /* The separators keep their colour */
        navigationbar button.nav-start:active:dir(ltr), navigationbar button.nav-end:active:dir(rtl) {
            border-right-color: #c8c8c8;
        }
        navigationbar button.nav-end:active:dir(ltr), navigationbar button.nav-start:active:dir(rtl) {
            border-left-color: #c8c8c8;
        }
        navigationbar .nav-field.editing {
            background: #ffffff; background-clip: padding-box; color: #333333;
            border: 1px solid var(--nav-ring);
            box-shadow: inset 0 1px #e8e8e8, inset 0 -1px #f3f3f3, 0 1px rgba(255, 255, 255, 0.3),
                        0 0 0 2px color-mix(in srgb, var(--nav-ring) 30%, transparent);
        }
        /* One entry in place of the three, a pixel inside their outline, and lower by one with the clear icon */
        navigationbar .nav-field.whole { border-radius: 3px; margin: 1px; }
        navigationbar .nav-field.whole.cleared { margin-bottom: 0; }
        navigationbar .nav-dim { color: #969696; }
        navigationbar entry.nav-entry {
            background: none; outline: none; color: inherit; border-radius: 0; padding: 0 4px 0 5px;
        }
        navigationbar entry.nav-entry > text > placeholder { color: #757575; opacity: 1; }
        navigationbar entry.nav-entry > text > selection {
            background-color: color-mix(in srgb, var(--nav-ring) 25%, transparent);
            color: oklab(from var(--nav-accent) 0.44 calc(a * 0.5) calc(b * 0.5));
        }
        navigationbar entry.nav-entry > image { margin: 0; -gtk-icon-size: 16px; color: #666666; opacity: 1; }
        navigationbar entry.nav-entry > image.left { margin-right: 6px; }
        navigationbar .nav-completion { opacity: 0.5; color: #333333; }

        /* Loading */
        navigationbar .nav-osd {
            background: #424242; border: 1px solid #474747; border-radius: 6px;
            box-shadow: 0 1px 3px rgba(0, 0, 0, 0.25);
        }
        navigationbar .nav-trough { background: #fbfbfb; border: 1px solid #c8c8c8; border-radius: 2px; }
        navigationbar .nav-fill {
            border: 1px solid oklab(from var(--nav-accent) 0.62 a b); border-radius: 2px;
            background-image: linear-gradient(to bottom, oklab(from var(--nav-accent) 0.83 a b),
                                              oklab(from var(--nav-accent) 0.76 a b));
        }

        /* The window unfocused */
        navigationbar:backdrop .nav-part {
            background: #fbfbfb; background-clip: padding-box; border-color: #e1e1e1; color: #979797;
            box-shadow: inset 0 1px #fcfcfc, 0 1px rgba(0, 0, 0, 0.072);
        }
        navigationbar:backdrop .nav-field, navigationbar:backdrop .nav-field .nav-dim,
        navigationbar:backdrop .nav-field breadcrumbs, navigationbar:backdrop .nav-field button,
        navigationbar:backdrop entry.nav-entry > text > placeholder { color: #c9c9c9; }
        navigationbar:backdrop button.nav-part:disabled { color: #e1e1e1; }

        navigationbar.night .nav-part {
            background: #444444; background-clip: padding-box; color: #ffffff; border-color: #242424;
            background-image: linear-gradient(to bottom, #474747 3px, #414141 23px, #474747 24px);
            box-shadow: inset 0 1px rgba(255, 255, 255, 0.06), inset 1px 0 rgba(255, 255, 255, 0.015),
                        inset -1px 0 rgba(255, 255, 255, 0.015), 0 1px rgba(0, 0, 0, 0.14);
        }
        navigationbar.night button.nav-part { -gtk-icon-shadow: 0 1px rgba(0, 0, 0, 0.6); }
        navigationbar.night .nav-field { color: #a2a2a2; }
        navigationbar.night .nav-field breadcrumbs, navigationbar.night .nav-completion,
        navigationbar.night .nav-field button { color: #ffffff; }
        navigationbar.night .nav-dim { color: #a2a2a2; }
        navigationbar.night button.nav-part:disabled { color: #666666; }
        navigationbar.night button.nav-part:active, navigationbar.night button.nav-part:checked {
            background: #2b2b2b; background-clip: padding-box; border-color: #1e1e1e;
            box-shadow: inset 0 1px #272727, inset 0 -1px #292929, inset 1px 0 #292929, inset -1px 0 #292929,
                        0 1px #3f3f3f;
        }
        navigationbar.night button.nav-start:active:dir(ltr), navigationbar.night button.nav-end:active:dir(rtl) {
            border-right-color: #242424;
        }
        navigationbar.night button.nav-end:active:dir(ltr), navigationbar.night button.nav-start:active:dir(rtl) {
            border-left-color: #242424;
        }
        navigationbar.night .nav-field.editing {
            background: #3a3a3a; background-clip: padding-box; color: #ffffff; border: 1px solid #242424;
            box-shadow: inset 0 1px #343434, inset 0 -1px #373737, 0 1px rgba(255, 255, 255, 0.07),
                        0 0 0 2px color-mix(in srgb, var(--nav-ring) 27%, transparent);
        }
        navigationbar.night entry.nav-entry > text > placeholder { color: #a2a2a2; }
        navigationbar.night entry.nav-entry > text > selection {
            background-color: color-mix(in srgb, var(--nav-accent) 42%, transparent);
            color: oklab(from var(--nav-accent) 0.93 calc(a * 0.3) calc(b * 0.3));
        }
        navigationbar.night entry.nav-entry > image { color: #cecece; }
        navigationbar.night .nav-osd { background: #eaeaea; border-color: #ededed; }
        navigationbar.night .nav-trough { background: #454545; border-color: #525252; }
        navigationbar.night:backdrop .nav-part {
            background: #404040; background-clip: padding-box; border-color: #2b2b2b; color: #999999;
            background-image: linear-gradient(to bottom, #404040, #3f3f3f);
            box-shadow: inset 0 1px #454545, 0 1px rgba(0, 0, 0, 0.08);
        }
        navigationbar.night:backdrop .nav-field, navigationbar.night:backdrop .nav-field .nav-dim,
        navigationbar.night:backdrop .nav-field breadcrumbs, navigationbar.night:backdrop .nav-field button,
        navigationbar.night:backdrop entry.nav-entry > text > placeholder { color: #6c6c6c; }
        navigationbar.night:backdrop button.nav-part:disabled { color: #4d4d4d; }
        /* An entry in an unfocused window keeps its shape and loses the glow */
        navigationbar:backdrop .nav-field.editing { border: 1px solid #e1e1e1; box-shadow: none; }
        navigationbar.night:backdrop .nav-field.editing { border: 1px solid #2b2b2b; box-shadow: none; }

        /* The popover, and a list box of suggestions in it */
        navigationbar popover.nav-popover > contents {
            padding: 6px 0; border: 1px solid rgba(0, 0, 0, 0.2); border-radius: 4px; background: #fafafa;
            color: #333333; box-shadow: inset 0 -1px #fbfbfb, 0 3px 6px rgba(0, 0, 0, 0.3);
        }
        navigationbar popover.nav-popover list, navigationbar popover.nav-popover listview,
        navigationbar popover.nav-popover gridview { background: none; color: inherit; }
        navigationbar popover.nav-popover list > row, navigationbar popover.nav-popover listview > row,
        navigationbar popover.nav-popover gridview > child {
            margin: 0; padding: 0; border: none; border-radius: 0; background: none; color: inherit;
            box-shadow: none; outline: none; transition: none;
        }
        navigationbar popover.nav-popover list > row:hover, navigationbar popover.nav-popover listview > row:hover,
        navigationbar popover.nav-popover gridview > child:hover { background: #f2f2f2; }
        navigationbar popover.nav-popover list > row:selected, navigationbar popover.nav-popover listview > row:selected,
        navigationbar popover.nav-popover gridview > child:selected { background: #e6e6e6; color: inherit; }
        navigationbar.night popover.nav-popover > contents {
            border-color: #202020; background: #333333; color: #ffffff;
            box-shadow: inset 0 -1px #3b3b3b, 0 3px 6px rgba(0, 0, 0, 0.3);
        }
        navigationbar.night popover.nav-popover list > row:hover,
        navigationbar.night popover.nav-popover listview > row:hover,
        navigationbar.night popover.nav-popover gridview > child:hover { background: #3b3b3b; }
        navigationbar.night popover.nav-popover list > row:selected,
        navigationbar.night popover.nav-popover listview > row:selected,
        navigationbar.night popover.nav-popover gridview > child:selected { background: #474747; }

        /* The thin progress line, and the faint track under it */
        navigationbar .nav-track { background: rgba(255, 255, 255, 0.03); }
        navigationbar .nav-line {
            --line: color-mix(in srgb, var(--nav-accent) 75%, white);
            background: linear-gradient(to right, var(--line), color-mix(in srgb, var(--line) 75%, white) 33%,
                                        var(--line) 66%);
        }
        navigationbar.night .nav-line { --line: var(--nav-accent); }

        /*
         * The browser's flat look, which is the desktop theme's buttons and entry. Unfocused, the theme dims a button
         * to half: the colours here are that, mixed in
         */
        navigationbar.nav-flat .nav-part {
            background: #fafafa; background-clip: padding-box; border-color: #c8c8c8;
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.2), inset 0 1px rgba(255, 255, 255, 0.3),
                        0 1px 1px rgba(0, 0, 0, 0.07), 0 1px 2px rgba(0, 0, 0, 0.08);
        }
        /*
         * The line between the left part and the field is the field's, so that the left part is as narrow as the
         * theme's: a menu or tooltip centred on it lands on the same pixel
         */
        navigationbar.nav-flat .nav-start:dir(ltr) { border-right-width: 0; }
        navigationbar.nav-flat .nav-field:not(.editing):dir(ltr) { border-left-style: solid; border-left-width: 1px; }
        /* Where there is no button after the field, it has that edge too */
        navigationbar.nav-flat .nav-field.nav-end:not(.editing):dir(ltr) {
            border-right-style: solid; border-right-width: 1px;
        }
        navigationbar.nav-flat:not(.night) button.nav-part { -gtk-icon-shadow: 0 1px rgba(255, 255, 255, 0.6); }
        navigationbar.nav-flat.night button.nav-part { -gtk-icon-shadow: 0 1px rgba(0, 0, 0, 0.675); }
        navigationbar.nav-flat.night button.nav-part:active { color: #f2f2f2; }
        navigationbar.nav-flat .nav-line {
            --line: color-mix(in srgb, @accent_color 75%, white);
            background: linear-gradient(to bottom, rgba(255, 255, 255, 0.2) 1px, transparent 1px),
                        linear-gradient(to right, var(--line), color-mix(in srgb, var(--line) 75%, white) 33%,
                                        var(--line) 66%);
        }
        navigationbar.nav-flat .nav-track {
            background: linear-gradient(to bottom, rgba(255, 255, 255, 0.22) 1px, rgba(255, 255, 255, 0.055) 1px);
        }
        /* A theme dims buttons in an unfocused window a second time */
        navigationbar.nav-flat:backdrop .nav-field button:backdrop {
            color: #333333; filter: opacity(0.5); background-image: none;
        }
        navigationbar.nav-flat.night:backdrop .nav-field button:backdrop { color: #ffffff; }
        navigationbar.nav-flat button.nav-part:active, navigationbar.nav-flat menubutton.nav-part > button:checked,
        navigationbar.nav-flat button.nav-part:checked {
            background: #fafafa; background-clip: padding-box; border-color: #c8c8c8;
            box-shadow: 0 1px rgba(0, 0, 0, 0.012), inset 0 1px 1px rgba(0, 0, 0, 0.05),
                        inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat button.nav-part:disabled {
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.2), inset 0 1px rgba(255, 255, 255, 0.3),
                        0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat:not(.night) button.nav-part:hover { color: #363636; }
        navigationbar.nav-flat:not(.night) button.nav-part:active { color: #303030; -gtk-icon-shadow: none; }
        navigationbar.nav-flat .nav-field.editing {
            background: #ffffff; background-clip: padding-box; border: 1px solid @accent_color;
            box-shadow: 0 0 0 2px alpha(@accent_color, 0.3), 0 1px rgba(255, 255, 255, 0.3),
                        inset 0 1px 1px rgba(0, 0, 0, 0.05), inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat .nav-field.whole.cleared { margin-bottom: 1px; }
        navigationbar.nav-flat entry.nav-entry { padding-left: 4px; }
        navigationbar.nav-flat entry.nav-entry > text > placeholder { color: #666666; opacity: 0.75; }
        navigationbar.nav-flat entry.nav-entry > image:hover { color: #333333; }
        navigationbar.nav-flat.night entry.nav-entry > text > placeholder { color: #cecece; opacity: 0.75; }
        navigationbar.nav-flat.night entry.nav-entry > image:hover { color: #ffffff; }
        navigationbar.nav-flat entry.nav-entry > text > selection {
            background-color: alpha(@accent_color, 0.25); color: shade(@accent_color, 0.5);
        }
        navigationbar.nav-flat:backdrop .nav-part {
            background: #fafafa; background-clip: padding-box; border-color: #e1e1e1;
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.2), inset 0 1px rgba(255, 255, 255, 0.15),
                        0 1px 1px rgba(0, 0, 0, 0.035), 0 1px 2px rgba(0, 0, 0, 0.044);
        }
        navigationbar.nav-flat:backdrop .nav-field, navigationbar.nav-flat:backdrop .nav-field .nav-dim,
        navigationbar.nav-flat:backdrop .nav-field breadcrumbs, navigationbar.nav-flat:backdrop .nav-field button {
            color: #969696;
        }
        /* Unfocused, the field being edited keeps its look and loses the glow; the selection turns grey */
        navigationbar.nav-flat:backdrop .nav-field.editing {
            background: #ffffff; background-clip: padding-box; border: 1px solid #c8c8c8; color: #333333;
            box-shadow: 0 1px rgba(255, 255, 255, 0.3), inset 0 1px 1px rgba(0, 0, 0, 0.05),
                        inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat:backdrop entry.nav-entry > text > selection {
            background-color: alpha(#333333, 0.1); color: #333333;
        }
        navigationbar.nav-flat popover.nav-popover > contents {
            background-clip: padding-box; border-radius: 6px;
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.2), inset 0 1px rgba(255, 255, 255, 0.3),
                        inset 1px 0 rgba(255, 255, 255, 0.07), inset -1px 0 rgba(255, 255, 255, 0.07),
                        0 3px 4px rgba(0, 0, 0, 0.15), 0 3px 3px -3px rgba(0, 0, 0, 0.35);
        }
        navigationbar.nav-flat popover.nav-popover list > row:hover,
        navigationbar.nav-flat popover.nav-popover listview > row:hover,
        navigationbar.nav-flat popover.nav-popover gridview > child:hover,
        navigationbar.nav-flat popover.nav-popover list > row:selected,
        navigationbar.nav-flat popover.nav-popover listview > row:selected,
        navigationbar.nav-flat popover.nav-popover gridview > child:selected { background: #dcdcdc; }

        navigationbar.nav-flat.night .nav-part {
            background: #333333; background-clip: padding-box; border-color: #242424;
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.04), inset 0 1px rgba(255, 255, 255, 0.06),
                        inset 1px 0 rgba(255, 255, 255, 0.014), inset -1px 0 rgba(255, 255, 255, 0.014),
                        0 1px 1px rgba(0, 0, 0, 0.07), 0 1px 2px rgba(0, 0, 0, 0.08);
        }
        navigationbar.nav-flat.night .nav-line {
            --line: color-mix(in srgb, @accent_color 94%, white);
            background: linear-gradient(to bottom, rgba(255, 255, 255, 0.045) 1px, transparent 1px),
                        linear-gradient(to right, var(--line), color-mix(in srgb, var(--line) 75%, white) 33%,
                                        var(--line) 66%);
        }
        navigationbar.nav-flat.night button.nav-part:disabled {
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.04), inset 0 1px rgba(255, 255, 255, 0.06),
                        inset 1px 0 rgba(255, 255, 255, 0.014), inset -1px 0 rgba(255, 255, 255, 0.014),
                        0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat.night .nav-track {
            background: linear-gradient(to bottom, rgba(255, 255, 255, 0.03) 1px, rgba(255, 255, 255, 0.014) 1px);
        }
        navigationbar.nav-flat.night button.nav-part:active,
        navigationbar.nav-flat.night menubutton.nav-part > button:checked,
        navigationbar.nav-flat.night button.nav-part:checked {
            background: #333333; background-clip: padding-box; border-color: #242424;
            box-shadow: 0 1px rgba(255, 255, 255, 0.055), inset 0 1px 1px rgba(0, 0, 0, 0.05),
                        inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat.night .nav-field.editing {
            background: #3a3a3a; background-clip: padding-box; border: 1px solid #242424;
            box-shadow: 0 0 0 2px alpha(@accent_color, 0.3), 0 1px rgba(255, 255, 255, 0.06),
                        inset 0 1px 1px rgba(0, 0, 0, 0.05), inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat.night entry.nav-entry > text > selection {
            background-color: alpha(shade(@accent_color, 0.85), 0.5);
            color: mix(shade(@accent_color, 1.1), white, 0.75);
        }
        navigationbar.nav-flat.night:backdrop .nav-part {
            background: #333333; background-clip: padding-box; border-color: #2b2b2b;
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.02), inset 0 1px rgba(255, 255, 255, 0.03),
                        inset 1px 0 rgba(255, 255, 255, 0.012), inset -1px 0 rgba(255, 255, 255, 0.012),
                        0 1px 1px rgba(0, 0, 0, 0.035), 0 1px 2px rgba(0, 0, 0, 0.04);
        }
        navigationbar.nav-flat.night:backdrop .nav-field, navigationbar.nav-flat.night:backdrop .nav-field .nav-dim,
        navigationbar.nav-flat.night:backdrop .nav-field breadcrumbs,
        navigationbar.nav-flat.night:backdrop .nav-field button { color: #9b9b9b; }
        navigationbar.nav-flat.night:backdrop .nav-field.editing {
            background: #3a3a3a; background-clip: padding-box; border: 1px solid #242424; color: #ffffff;
            box-shadow: 0 1px rgba(255, 255, 255, 0.06), inset 0 1px 1px rgba(0, 0, 0, 0.05),
                        inset 0 0 1px 1px rgba(0, 0, 0, 0.05);
        }
        navigationbar.nav-flat.night:backdrop entry.nav-entry > text > selection {
            background-color: alpha(white, 0.1); color: #ffffff;
        }
        navigationbar.nav-flat.night popover.nav-popover > contents {
            border-color: rgba(0, 0, 0, 0.75);
            box-shadow: inset 0 -1px rgba(255, 255, 255, 0.04), inset 0 1px rgba(255, 255, 255, 0.06),
                        inset 1px 0 rgba(255, 255, 255, 0.014), inset -1px 0 rgba(255, 255, 255, 0.014),
                        0 3px 4px rgba(0, 0, 0, 0.25), 0 3px 3px -3px rgba(0, 0, 0, 0.45);
        }
        navigationbar.nav-flat.night popover.nav-popover list > row:hover,
        navigationbar.nav-flat.night popover.nav-popover listview > row:hover,
        navigationbar.nav-flat.night popover.nav-popover gridview > child:hover,
        navigationbar.nav-flat.night popover.nav-popover list > row:selected,
        navigationbar.nav-flat.night popover.nav-popover listview > row:selected,
        navigationbar.nav-flat.night popover.nav-popover gridview > child:selected {
            background: #515151;
            box-shadow: inset 1px 0 rgba(255, 255, 255, 0.014), inset -1px 0 rgba(255, 255, 255, 0.014);
        }

        headerbar.navigation-header, headerbar.navigation-header > windowhandle > box {
            min-height: 40px; padding-top: 0; padding-bottom: 0;
        }
    """;

    construct {
        valign = Gtk.Align.CENTER;
        hexpand = true;

        bar = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        left_button = new Gtk.Button.from_icon_name (_left_icon_name) { focus_on_click = false };
        left_button.add_css_class ("nav-part");
        left_button.add_css_class ("nav-start");
        left_button.clicked.connect (on_left);

        field = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { hexpand = true, overflow = Gtk.Overflow.HIDDEN };
        field.add_css_class ("nav-part");
        field.add_css_class ("nav-field");
        holder = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { hexpand = true, overflow = Gtk.Overflow.HIDDEN };
        empty = new Gtk.Label ("") { hexpand = true, ellipsize = Pango.EllipsizeMode.END };
        empty.add_css_class ("nav-dim");
        holder.append (empty);
        entry = new Gtk.Entry () { hexpand = true, visible = false, width_chars = 0 };
        entry.add_css_class ("nav-entry");
        entry_text = (Gtk.Text) entry.get_delegate ();
        entry.changed.connect (on_changed);
        entry.activate.connect (on_activate);
        entry.icon_press.connect (on_icon_press);
        entry.notify["cursor-position"].connect (on_caret);
        entry.notify["selection-bound"].connect (on_caret);
        entry_text.preedit_changed.connect (on_preedit);
        var keys = new Gtk.EventControllerKey () { propagation_phase = Gtk.PropagationPhase.CAPTURE };
        keys.key_pressed.connect (on_key);
        entry.add_controller (keys);
        field.append (holder);
        field.append (entry);
        var click = new Gtk.GestureClick ();
        click.released.connect (on_field_click);
        field.add_controller (click);

        right_button = new Gtk.Button.from_icon_name ("view-refresh-symbolic") { focus_on_click = false };
        right_button.add_css_class ("nav-part");
        right_button.add_css_class ("nav-end");
        right_button.clicked.connect (on_right);
        right_button.notify["action-name"].connect (update);

        bar.append (left_button);
        bar.append (field);
        bar.append (right_button);
        bar.set_parent (this);

        ghost = new Gtk.Label ("") { can_target = false, visible = false, xalign = 0 };
        ghost.add_css_class ("nav-completion");
        ghost.set_parent (this);
        // The loading overlay, over the parts
        osd = overlay ("nav-osd");
        trough = overlay ("nav-trough");
        fill = overlay ("nav-fill");

        suggestions = new Gtk.Popover () {
            autohide = false, has_arrow = false, position = Gtk.PositionType.BOTTOM, can_focus = false
        };
        suggestions.add_css_class ("nav-popover");
        suggestions.set_offset (0, POPOVER_GAP);
        suggestions.set_parent (this);

        var shortcuts = new Gtk.ShortcutController () { scope = Gtk.ShortcutScope.GLOBAL };
        shortcuts.add_shortcut (new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>l"),
                                                  new Gtk.CallbackAction (on_location_shortcut)));
        add_controller (shortcuts);

        notify["show-left-button"].connect (update);
        notify["show-right-button"].connect (update);
        notify["placeholder"].connect (update);
        notify["root"].connect (on_root_changed);
        notify["header-height"].connect (on_root_changed);
        notify["keep-buttons-while-editing"].connect (update);
        notify["fill-header"].connect (on_fill_header);
        notify["flat"].connect (on_flat);
        notify["progress-line"].connect (show_progress);
        update ();
    }

    private void on_fill_header () {
        centre_in_header ();
        queue_resize ();
    }

    private void on_flat () {
        if (flat) {
            add_css_class ("nav-flat");
        } else {
            remove_css_class ("nav-flat");
        }
        suggestions.set_offset (0, flat ? FLAT_POPOVER_GAP : POPOVER_GAP);
        queue_resize ();
    }

    private void on_preedit (string preedit) {
        composing = preedit != "";
    }

    private Gtk.Widget left_part () {
        return left_widget ?? (Gtk.Widget) left_button;
    }

    private void show_progress () {
        bool on = progress > 0;
        osd.visible = on && !progress_line;
        trough.visible = fill.visible = on;
        trough.css_classes = { progress_line ? "nav-track" : "nav-trough" };
        fill.css_classes = { progress_line ? "nav-line" : "nav-fill" };
        queue_allocate ();
    }

    private Gtk.Box overlay (string style) {
        var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) { can_target = false, visible = false };
        box.add_css_class (style);
        box.set_parent (this);
        return box;
    }

    // Light text means a dark theme, which a style sheet cannot tell by itself. The bar's own node takes the
    // theme's text colour; only its parts set one
    public override void css_changed (Gtk.CssStyleChange change) {
        base.css_changed (change);
        var text = get_color ();
        if (text.red + text.green + text.blue > 1.5f) {
            add_css_class ("night");
        } else {
            remove_css_class ("night");
        }
    }

    public override void dispose () {
        unwatch ();
        unwatch_clicks ();
        if (fit_idle != 0) {
            Source.remove (fit_idle);
            fit_idle = 0;
        }
        if (bar != null) {
            left_popover = null;
            suggestions.unparent ();
            bar.unparent ();
            ghost.unparent ();
            osd.unparent ();
            trough.unparent ();
            fill.unparent ();
            bar = null;
        }
        base.dispose ();
    }

    private static GenericSet<string>? header_styles = null;

    // The class that gives a header a height; the style sheet has the shared design's, others are written when asked for
    private static string style_for_header (int height) {
        if (height == HEADER_HEIGHT) {
            return "navigation-header";
        }
        var name = "navigation-header-%d".printf (height);
        if (header_styles == null) {
            header_styles = new GenericSet<string> (str_hash, str_equal);
        }
        var display = Gdk.Display.get_default ();
        if (display != null && !header_styles.contains (name)) {
            header_styles.add (name);
            var css = new Gtk.CssProvider ();
            css.load_from_string (("headerbar.%s, headerbar.%s > windowhandle > box "
                                   + "{ min-height: %dpx; padding-top: 0; padding-bottom: 0; }").printf (name, name, height));
            Gtk.StyleContext.add_provider_for_display (display, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
        return name;
    }

    // The header bar the bar is put in gives it its 6 px above and below
    private void on_root_changed () {
        var header = get_ancestor (typeof (Gtk.HeaderBar));
        if (header != null) {
            if (header_style != null) {
                header.remove_css_class (header_style);
                header_style = null;
            }
            if (header_height > 0) {
                header_style = style_for_header (header_height);
                header.add_css_class (header_style);
            }
        }
        centre_in_header ();
    }

    // Adwaita's header bar gives a title widget that asks for much all the room, centred or not: told to centre
    // strictly, it gives the room about its centre
    private void centre_in_header () {
        var header = get_ancestor (typeof (Adw.HeaderBar)) as Adw.HeaderBar;
        if (header != null) {
            header.centering_policy = fill_header ? Adw.CenteringPolicy.LOOSE : Adw.CenteringPolicy.STRICT;
        }
    }

    public override void unroot () {
        unwatch ();
        unwatch_clicks ();
        base.unroot ();
    }

    /** The bar's width in the given room: all of it at first, then easing towards {@link MAXIMUM_WIDTH} */
    public static int width_for (int room) {
        if (room <= TIGHTENING_WIDTH) {
            return room;
        }
        if (room >= FULL_ROOM) {
            return MAXIMUM_WIDTH;
        }
        double rest = 1 - (room - TIGHTENING_WIDTH) / (double) (FULL_ROOM - TIGHTENING_WIDTH);
        return (int) (TIGHTENING_WIDTH + (MAXIMUM_WIDTH - TIGHTENING_WIDTH) * (1 - rest * rest * rest));
    }

    /**
     * The bar in a header of the given width, in an allocation from start that is off the header's centre. What needs
     * no more than the room about the centre is centred in the header; what needs more grows into the allocation.
     */
    internal static void place (int header, int start, int room, int needed, out int x, out int width) {
        int about = 2 * int.min (header / 2 - start, start + room - header / 2);
        int centred = int.max (0, width_for (int.max (0, about - CENTRE_SPACING)));
        int filled = room <= TIGHTENING_WIDTH ? room
                                              : width_for (int.max (TIGHTENING_WIDTH, room - FILL_SPACING));
        if (int.max (needed, centred) < filled || centred >= needed) {
            width = int.max (needed, centred);
            x = ((header - width) / 2 - start).clamp (0, int.max (0, room - width));
        } else {
            width = filled;
            x = (room - width) / 2;
        }
    }

    // Only a header bar has a centre to keep to; elsewhere the bar is centred in its allocation
    private void arrange (int room, out int x, out int width) {
        if (fill_header) {
            x = 0;
            width = room;
            return;
        }
        var header = get_ancestor (typeof (Gtk.HeaderBar));
        Graphene.Point origin = { 0, 0 };
        if (header != null && compute_point (header, { 0, 0 }, out origin)) {
            int total = header.get_width ();
            int start = (int) Math.round (origin.x);
            // Off the centre by more than a rounding
            if ((total - room - 2 * start).abs () > 1) {
                if (flat) {
                    width = int.max (0, 2 * int.min (total / 2 - start, start + room - total / 2));
                    x = (total - width) / 2 - start;
                } else {
                    place (total, start, room, needed, out x, out width);
                }
                return;
            }
        }
        width = flat ? room : width_for (room);
        x = (room - width) / 2;
    }

    /** Starts editing text, or {@link address}, with all of it selected or the caret at its end */
    public void start_editing (string? initial = null, bool select = true) {
        begin (false, initial ?? address, select);
    }

    /** Starts editing an empty search, with a magnifier */
    public void start_search () {
        begin (true, "", false);
    }

    /** Back to rest, giving the keyboard back to where it was */
    public void stop_editing () {
        if (!editing) {
            return;
        }
        var held = get_root () != null && is_inside (get_root ().get_focus ());
        unwatch ();
        if (!searching) {
            left_text = entry.text;
            left_modified = modified && entry.text != start_text && entry.text != "";
            left_caret = entry_text.cursor_position;
            left_bound = entry_text.selection_bound;
        }
        editing = false;
        searching = false;
        completion = null;
        suggestions.popdown ();
        update ();
        if (held) {
            var previous = previous_focus.get () as Gtk.Widget;
            if (previous != null && previous.get_mapped () && !is_inside (previous)) {
                previous.grab_focus ();
            } else {
                get_root ().set_focus (null);
            }
        }
        edit_ended ();
    }

    private string? _completion = null;
    /** The rest of a name the text may be completed with, shown dim after the caret. Tab takes it */
    public string? completion {
        get { return _completion; }
        set {
            _completion = value;
            ghost.label = value ?? "";
            on_caret ();
        }
    }

    public void show_suggestions () {
        if (suggestions.child == null || !editing) {
            return;
        }
        fit_suggestions ();
        suggestions.popup ();
    }

    public void hide_suggestions () {
        suggestions.popdown ();
    }

    /**
     * Starts editing with the text, caret and selection the last edit left, or as {@link start_editing} when there
     * was none
     */
    public void resume_editing () {
        if (editing) {
            return;
        }
        if (left_text == null) {
            start_editing ();
            return;
        }
        int bound = left_bound, caret = left_caret;
        begin (false, left_text, false);
        entry_text.select_region (bound, caret);
    }

    // Changed text comes back to a browser's field with its clear icon, however the application brings it back
    private void bring_back_clear_icon (string shown) {
        if (flat && editing && !searching && left_modified && shown == left_text) {
            modified = true;
            update ();
        }
    }

    private void begin (bool search, string initial, bool select) {
        if (!editing && get_root () != null) {
            previous_focus.set (get_root ().get_focus ());
        }
        editing = true;
        searching = search;
        modified = false;
        completion = null;
        start_text = initial;
        update ();
        text = initial;
        bring_back_clear_icon (initial);
        entry.grab_focus_without_selecting ();
        if (select) {
            entry.select_region (0, -1);
        } else {
            entry.set_position (-1);
        }
        watch ();
        edit_started ();
    }

    private void update () {
        bool whole = editing && !keep_buttons_while_editing;
        left_button.visible = !whole && left_widget == null && show_left_button;
        if (left_widget != null) {
            left_widget.visible = !whole && show_left_button;
        }
        right_button.visible = !whole && show_right_button;
        // The field takes the ends of a button that is left out
        if (show_left_button) {
            field.remove_css_class ("nav-start");
        } else {
            field.add_css_class ("nav-start");
        }
        if (show_right_button) {
            field.remove_css_class ("nav-end");
        } else {
            field.add_css_class ("nav-end");
        }
        right_button.icon_name = editing ? "go-jump-symbolic" : loading ? "process-stop-symbolic" : "view-refresh-symbolic";
        right_button.tooltip_text = editing ? _("Go") : loading ? _("Stop") : _("Reload");
        if (right_button.action_name == null) {
            right_button.sensitive = editing || loading || can_refresh;
        }
        holder.visible = !editing;
        entry.visible = editing;
        empty.label = placeholder;
        empty.visible = content == null;
        entry.placeholder_text = searching ? search_placeholder : placeholder;
        entry.primary_icon_name = searching ? "system-search-symbolic" : null;
        entry.secondary_icon_name = editing && modified && entry.text != "" ? "edit-clear-symbolic" : null;
        if (editing) {
            field.add_css_class ("editing");
        } else {
            field.remove_css_class ("editing");
        }
        mark_cleared ();
        if (whole) {
            field.add_css_class ("whole");
        } else {
            field.remove_css_class ("whole");
        }
    }

    private void mark_cleared () {
        if (editing && entry.secondary_icon_name != null) {
            field.add_css_class ("cleared");
        } else {
            field.remove_css_class ("cleared");
        }
    }

    private bool is_inside (Gtk.Widget? widget) {
        return widget != null && (widget == this || widget.is_ancestor (this));
    }

    // Editing ends when the keyboard goes elsewhere or something else is clicked, also something that takes no focus
    private void watch () {
        if (watched_root != null || get_root () == null) {
            return;
        }
        watched_root = get_root ();
        ((GLib.Object) watched_root).notify["focus-widget"].connect (on_focus_moved);
        if (outside == null) {
            outside = new Gtk.GestureClick () { button = 0, propagation_phase = Gtk.PropagationPhase.CAPTURE };
            outside.pressed.connect (on_window_press);
            ((Gtk.Widget) watched_root).add_controller (outside);
        }
    }

    private void unwatch () {
        if (watched_root == null) {
            return;
        }
        ((GLib.Object) watched_root).notify["focus-widget"].disconnect (on_focus_moved);
        watched_root = null;
    }

    // The window keeps the click watch until the bar leaves it, and not just while editing: a window that loses a
    // controller while it is handing a press round loses the press with it, and a click that ends the editing would do
    // nothing else
    private void unwatch_clicks () {
        if (outside == null) {
            return;
        }
        var root = outside.get_widget ();
        outside.pressed.disconnect (on_window_press);
        if (root != null) {
            root.remove_controller (outside);
        }
        outside = null;
    }

    private void on_focus_moved () {
        var focus = watched_root.get_focus ();
        if (focus != null && !is_inside (focus)) {
            stop_editing ();
        }
    }

    private void on_window_press (Gtk.GestureClick gesture, int n_press, double x, double y) {
        if (editing) {
            click_elsewhere (gesture.get_widget ().pick (x, y, Gtk.PickFlags.DEFAULT));
        }
    }

    internal void click_elsewhere (Gtk.Widget? target) {
        if (keep_editing_on_header_click && target != null) {
            var header = get_ancestor (typeof (Gtk.HeaderBar)) ?? get_ancestor (typeof (Adw.HeaderBar));
            if (header != null && (target == header || target.is_ancestor (header))) {
                return;
            }
        }
        if (target != null && !is_inside (target)) {
            stop_editing ();
        }
    }

    private void on_left () {
        if (left_popover != null) {
            left_popover.popup ();
        } else {
            left_activated ();
        }
    }

    private void on_right () {
        if (editing) {
            on_activate ();
        } else if (right_button.action_name != null) {
            return;
        } else if (loading) {
            stop ();
        } else {
            refresh ();
        }
    }

    private void on_activate () {
        var typed = entry.text;
        stop_editing ();
        left_modified = false;
        accepted (typed);
    }

    private void on_changed () {
        if (quiet) {
            return;
        }
        modified = true;
        completion = null;
        entry.secondary_icon_name = entry.text != "" ? "edit-clear-symbolic" : null;
        mark_cleared ();
        text_edited (entry.text);
    }

    internal void on_icon_press (Gtk.EntryIconPosition position) {
        if (position != Gtk.EntryIconPosition.SECONDARY) {
            return;
        }
        if (flat) {
            // A browser's suggestions and icon stay, and the application hears of no edit
            text = "";
            completion = null;
        } else {
            entry.text = "";
            suggestions.popdown ();
        }
    }

    private void on_field_click (Gtk.GestureClick gesture, int n_press, double x, double y) {
        click_field (x);
    }

    internal void click_field (double x) {
        if (editing || !editable) {
            return;
        }
        start_editing (null, select_all_on_click);
        if (!select_all_on_click) {
            int index, trailing;
            var layout = entry.create_pango_layout (entry.text);
            layout.xy_to_index ((int) (x - 7) * Pango.SCALE, 0, out index, out trailing);
            entry.set_position (entry.text.substring (0, index).char_count () + trailing);
        }
    }

    // Static: an action made from a method would hold the bar, which holds the action
    private static bool on_location_shortcut (Gtk.Widget widget, Variant? args) {
        var bar = (NavigationBar) widget;
        if (!bar.editable) {
            return false;
        }
        bar.start_editing ();
        return true;
    }

    internal bool on_key (uint keyval, uint keycode, Gdk.ModifierType state) {
        // While an input method composes, the keys are its own
        if (composing) {
            return false;
        }
        switch (keyval) {
            case Gdk.Key.Return:
            case Gdk.Key.KP_Enter:
            case Gdk.Key.ISO_Enter:
                return return_pressed (state);
            case Gdk.Key.Escape:
                escape ();
                return true;
            case Gdk.Key.Tab:
                if (completion == null || !ghost.visible) {
                    return false;
                }
                var full = entry.text + completion;
                entry.text = full;
                entry.set_position (-1);
                return true;
            case Gdk.Key.Up:
            case Gdk.Key.Down:
                if (!suggestions.visible) {
                    return false;
                }
                suggestion_move (keyval == Gdk.Key.Up ? -1 : 1);
                return true;
            default:
                return false;
        }
    }

    // With suggestions open, the first Escape closes them and takes the text back; the next one ends editing
    private void escape () {
        if (!suggestions.visible || searching) {
            stop_editing ();
            return;
        }
        suggestions.popdown ();
        completion = null;
        text = start_text;
    }

    private void on_caret () {
        int start, end;
        bool at_end = !entry.get_selection_bounds (out start, out end) && entry.cursor_position == entry.text.char_count ();
        ghost.visible = editing && at_end && completion != null && completion != "";
        queue_allocate ();
    }

    private void fit_suggestions () {
        // Inside the outline
        suggestions.child.width_request = bar_width - 2;
    }

    private bool on_fit () {
        fit_idle = 0;
        fit_suggestions ();
        return Source.REMOVE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum_baseline = natural_baseline = -1;
        int child_minimum, child_natural;
        bar.measure (orientation, -1, out child_minimum, out child_natural, null, null);
        if (orientation == Gtk.Orientation.HORIZONTAL) {
            minimum = int.max (MINIMUM_WIDTH, child_minimum);
            natural = fill_header ? ALL_ROOM : FULL_ROOM;
        } else {
            minimum = natural = int.max (flat ? FLAT_HEIGHT : HEIGHT, child_minimum);
        }
    }

    public override void size_allocate (int width, int height, int baseline) {
        int minimum;
        bar.measure (Gtk.Orientation.HORIZONTAL, -1, out minimum, null, null, null);
        int previous = bar_width;
        if (!editing) {
            int natural = 0;
            if (content != null) {
                content.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
            }
            int button;
            left_part ().measure (Gtk.Orientation.HORIZONTAL, -1, null, out button, null, null);
            needed = int.max (FIELD_WIDTH, natural + 2 * button);
        }
        arrange (width, out bar_x, out bar_width);
        bar_width = int.max (minimum, bar_width);
        bar.allocate_size ({ bar_x, 0, bar_width, height }, -1);

        if (progress_line && fill.visible) {
            int filled = (int) Math.round (bar_width * progress);
            int top = height - LINE_HEIGHT;
            trough.allocate_size ({ bar_x, top, bar_width, LINE_HEIGHT }, -1);
            fill.allocate_size ({ get_direction () == Gtk.TextDirection.RTL ? bar_x + bar_width - filled : bar_x, top,
                                  filled, LINE_HEIGHT }, -1);
        }
        if (osd.visible) {
            osd.allocate_size ({ bar_x + OSD_INSET, 0, bar_width - 2 * OSD_INSET, OSD_HEIGHT }, -1);
            int room = bar_width - 4 * OSD_INSET;
            int left = bar_x + 2 * OSD_INSET;
            trough.allocate_size ({ left, TROUGH_Y, room, TROUGH_HEIGHT }, -1);
            int filled = (int) Math.round (room * progress);
            fill.allocate_size ({ get_direction () == Gtk.TextDirection.RTL ? left + room - filled : left, TROUGH_Y,
                                  filled, TROUGH_HEIGHT }, -1);
        }
        if (ghost.visible) {
            Graphene.Rect caret;
            entry_text.compute_cursor_extents (entry.cursor_position, out caret, null);
            Graphene.Point at;
            entry_text.compute_point (this, caret.origin, out at);
            int natural, natural_height;
            ghost.measure (Gtk.Orientation.HORIZONTAL, -1, null, out natural, null, null);
            ghost.measure (Gtk.Orientation.VERTICAL, -1, null, out natural_height, null, null);
            int room = int.max (0, bar_x + bar_width - 10 - (int) at.x);
            ghost.allocate_size ({ (int) Math.round (at.x), (height - natural_height) / 2,
                                   int.min (natural, room), natural_height }, -1);
        }

        suggestions.set_pointing_to ({ bar_x, 0, bar_width, height });
        suggestions.present ();
        if (bar_width != previous && suggestions.visible && suggestions.child != null && fit_idle == 0) {
            fit_idle = Idle.add (on_fit);
        }
    }
}

}
