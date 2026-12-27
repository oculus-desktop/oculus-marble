/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Pure arithmetic: no display needed. Every app's brand pair must keep readable header bar text.
void test_known_ratios () {
    assert_cmpfloat_with_epsilon (Marble.Brand.contrast ("#000000", "#ffffff"), 21.0, 0.01);
    assert_cmpfloat_with_epsilon (Marble.Brand.contrast ("#ffffff", "#ffffff"), 1.0, 0.001);
}

void test_text_follows_the_background () {
    assert_cmpstr (Marble.Brand.text_on ("#6cc18f"), CompareOperator.EQ, "#1a1a1a");
    assert_cmpstr (Marble.Brand.text_on ("#185c37"), CompareOperator.EQ, "#ffffff");
}

void test_app_brands_are_readable () {
    // The header bar pairs. Quill's light shade is a little deeper than its AppStream <branding> (#4a7bd0
    // reaches only 4.17:1 with white); the others match theirs.
    var brands = new Marble.Brand[] {
        new Marble.Brand ("#426fc2", "#2b579a"),  // Quill
        new Marble.Brand ("#6cc18f", "#185c37"),  // Cellmere
        new Marble.Brand ("#cf4033", "#8f2a22"),  // Lectern
    };
    foreach (var brand in brands) {
        if (!brand.is_readable ()) {
            Test.fail_printf ("%s / %s: %.2f and %.2f", brand.light, brand.dark,
                Marble.Brand.text_contrast (brand.light), Marble.Brand.text_contrast (brand.dark));
        }
    }
}

void test_css_names_the_colour () {
    var css = new Marble.Brand ("#cf4033", "#8f2a22").css (true);
    assert_true (css.contains ("@define-color color_primary #8f2a22;"));
    assert_true (css.contains ("color: #ffffff"));
    // A menu's heading keeps the menu's colour when the bar's text turns light or dark
    assert_true (css.contains ("glass-light-text headerbar popover .title,"));
    assert_true (css.contains ("glass-dark-text headerbar popover .title { color: #fafafa; }"));
}

int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/brand/ratios", test_known_ratios);
    Test.add_func ("/brand/text", test_text_follows_the_background);
    Test.add_func ("/brand/apps-readable", test_app_brands_are_readable);
    Test.add_func ("/brand/css", test_css_names_the_colour);
    return Test.run ();
}
