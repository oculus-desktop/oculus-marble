/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

namespace Marble {
    /**
     * An app's brand colour for its header bar: one shade for the light style and one for the dark style, the
     * same pair the app declares in its AppStream `<branding>`. The text colour on it is chosen by contrast, so
     * a light green gets dark text and a deep blue gets white, and either keeps at least 4.5:1 (WCAG AA).
     */
    public class Brand : Object {
        /** The least contrast between the header bar and its text. */
        public const double MIN_CONTRAST = 4.5;

        public string light { get; construct; }
        public string dark { get; construct; }

        private static Gtk.CssProvider? provider = null;

        /**
         * Colours `window`'s header bar with this brand. The shade follows the light or dark style, and under
         * Stained Glass the text follows what is behind the window. An app has one brand for all its windows.
         */
        public void apply (Gtk.Window window) {
            if (provider == null) {
                provider = new Gtk.CssProvider ();
                var style_manager = Adw.StyleManager.get_default ();
                provider.load_from_string (css (style_manager.dark));
                style_manager.notify["dark"].connect (() => {
                    provider.load_from_string (css (style_manager.dark));
                });
                Gtk.StyleContext.add_provider_for_display (
                    window.get_display (), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
                );
            }

            window.add_css_class ("oculus-brand");
            window.set_data<HeaderContrast> ("marble-header-contrast", new HeaderContrast (window, this));
        }

        /** `light` and `dark` are `#rrggbb`. */
        public Brand (string light, string dark) {
            Object (light: light, dark: dark);
        }

        /** The brand colour for a style. */
        public string primary (bool dark_style) {
            return dark_style ? dark : light;
        }

        /** `#ffffff` or `#1a1a1a`, whichever reads better on `primary`. */
        public static string text_on (string primary) {
            var bg = luminance (primary);
            var white = contrast_between (1.0, bg);
            var black = contrast_between (luminance ("#1a1a1a"), bg);
            return white >= black ? "#ffffff" : "#1a1a1a";
        }

        /** WCAG contrast ratio of two `#rrggbb` colours, 1 to 21. */
        public static double contrast (string a, string b) {
            return contrast_between (luminance (a), luminance (b));
        }

        /** The contrast of the text colour `text_on` picks for `primary`. */
        public static double text_contrast (string primary) {
            return contrast (primary, text_on (primary));
        }

        /** True when both shades have readable text on them. */
        public bool is_readable () {
            return text_contrast (light) >= MIN_CONTRAST && text_contrast (dark) >= MIN_CONTRAST;
        }

        /** Relative luminance (WCAG 2) of a `#rrggbb` colour; 0 for text that is not one. */
        public static double luminance (string hex) {
            if (hex.length != 7 || hex[0] != '#') {
                return 0.0;
            }
            double[] channels = new double[3];
            for (int i = 0; i < 3; i++) {
                var value = (int) uint.parse (hex.substring (1 + i * 2, 2), 16) ;
                var c = value / 255.0;
                channels[i] = c <= 0.03928 ? c / 12.92 : Math.pow ((c + 0.055) / 1.055, 2.4);
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
        }

        private static double contrast_between (double l1, double l2) {
            var hi = double.max (l1, l2);
            var lo = double.min (l1, l2);
            return (hi + 0.05) / (lo + 0.05);
        }

        /**
         * The CSS that colours the header bar for a style. Only the header bar: `@color_primary` is what the
         * elementary stylesheet paints it with, and the text and icons on it follow `color`.
         */
        public string css (bool dark_style) {
            var bg = primary (dark_style);
            var fg = text_on (bg);
            var menu = dark_style ? "#fafafa" : "#333333";
            // The bar gets its background outright as well, so a theme that ignores @color_primary still shows the brand
            // colour. Window controls are plain icons on it (no circles), spaced so they never overlap.
            return ("@define-color color_primary %s;\n" +
                    "window.oculus-brand headerbar { background: %s; color: %s; }\n" +
                    /* Under Stained Glass, which sets these variables, the bar is glass of the brand's own colour: no accent
                       in it, and much less to see through than on a neutral bar. Watson sets none of them. */
                    "window.oculus-brand.glass headerbar { background: color-mix(in srgb, color-mix(in srgb, %s, black var(--brand-glass-shade, 0%%)) var(--brand-glass-opacity, 100%%), transparent); backdrop-filter: var(--brand-glass-filter, none); }\n" +
                    "window.oculus-brand headerbar .title, window.oculus-brand headerbar windowcontrols button { color: %s; text-shadow: none; -gtk-icon-shadow: none; }\n" +
                    "window.oculus-brand headerbar windowcontrols button { background: none; border-color: transparent; box-shadow: none; min-width: 24px; min-height: 24px; margin: 0 2px; padding: 0 4px; }\n" +
                    "window.oculus-brand headerbar windowcontrols button:hover { background: alpha(%s, 0.18); }\n" +
                    /* What the shell says reads better on the glass over what is behind it (see `HeaderContrast`). */
                    "window.oculus-brand.glass.glass-light-text headerbar { color: #ffffff; }\n" +
                    "window.oculus-brand.glass.glass-light-text headerbar .title, window.oculus-brand.glass.glass-light-text headerbar windowcontrols button { color: #ffffff; }\n" +
                    "window.oculus-brand.glass.glass-dark-text headerbar { color: #1a1a1a; }\n" +
                    "window.oculus-brand.glass.glass-dark-text headerbar .title, window.oculus-brand.glass.glass-dark-text headerbar windowcontrols button { color: #1a1a1a; }\n" +
                    /* A menu's headings are titles under a header bar too, but stay the menu's colour, not the bar's. */
                    "window.oculus-brand.glass.glass-light-text headerbar popover .title, window.oculus-brand.glass.glass-dark-text headerbar popover .title { color: %s; }\n" +
                    "/* Popovers hang off header buttons but are not on the brand colour. The colour is literal: a theme\n" +
                    "   colour name that does not resolve would leave the header's own colour, white on white. */\n" +
                    "window.oculus-brand headerbar popover, window.oculus-brand headerbar popover .title, window.oculus-brand.glass headerbar popover, window.oculus-brand.glass headerbar popover .title { color: %s; text-shadow: none; -gtk-icon-shadow: none; }\n").printf (bg, bg, fg, bg, fg, fg, menu, menu);
        }
    }
}
