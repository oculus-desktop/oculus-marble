// The tabs of a settings window: a Gtk.StackSwitcher in the stylesheet's own buttons, the selected one in the accent colour.
namespace Marble {

public class StackSwitcher : Object {
    private static bool styled = false;

    /** Gives a switcher that is already there, such as tabs inside a page, the settings look */
    public static void style (Gtk.StackSwitcher switcher) {
        load_style ();
        switcher.add_css_class ("marble-switcher");
    }

    private static void load_style () {
        if (styled) {
            return;
        }
        var display = Gdk.Display.get_default ();
        if (display == null) {
            return;
        }
        styled = true;

        var provider = new Gtk.CssProvider ();
        // The buttons stay the stylesheet's own (gradient, bevel, shadow); only size and the selected tab change.
        // Named colours only, so the tabs follow the accent colour and light or dark
        provider.load_from_string ("""
            stackswitcher.marble-switcher > button { min-height: 0; padding: 5px 14px; }
            stackswitcher.marble-switcher.slim > button { padding: 5px 8px; }
            stackswitcher.marble-switcher.compact > button { padding: 5px 3px; }
            stackswitcher.marble-switcher > button:checked {
                background-color: @accent_color;
                background-image: linear-gradient(to bottom, alpha(white, 0.18), alpha(white, 0));
                border-color: mix(@accent_color, black, 0.25);
                box-shadow: var(--flat-shadow, inset 0 1px 0 0 alpha(white, 0.25), 0 1px 2px alpha(black, 0.25));
                color: white; font-weight: 600;
            }
            stackswitcher.marble-switcher > button:checked label { color: white; text-shadow: var(--flat-shadow, 0 1px 1px alpha(black, 0.3)); }
            stackswitcher.marble-switcher > button:focus-visible { outline: var(--focus-outline, 2px solid alpha(@accent_color, 0.5)); }
        """);
        Gtk.StyleContext.add_provider_for_display (display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }
}

}
