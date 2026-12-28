project(
    'oculus-marble',
    'vala', 'c',
    # Follows the Platform: releases are tagged 27.0-N
    version: '27.0',
    license: 'LGPL-3.0-or-later',
    meson_version: '>= 1.1'
)

# Marble carries the Oculus-specific widgets that apps share, the way Granite carries elementary's. It comes in a
# toolkit-free part (talking to the model service) and one build of the widgets per Granite major from one shared source (widgets/): Granite 6 (GTK 3), and Granite 7 and 9
# (GTK 4), chosen with -Dgranite=6,7,9.
add_project_arguments('-DGETTEXT_PACKAGE="oculus-marble"', '-DG_LOG_DOMAIN="Marble"', language: 'c')

pkg = import('pkgconfig')

# The widget source shared by every toolkit build
widget_sources = files('widgets/AskPanel.vala', 'widgets/ToolCard.vala', 'widgets/ModelPicker.vala', 'widgets/ConsentSheet.vala', 'widgets/InstallView.vala')

install_data('tools/check-no-app-actions', 'tools/marble-lint-test', install_dir: get_option('bindir'), install_mode: 'rwxr-xr-x')

subdir('data/icons')
subdir('core')
if get_option('granite').contains('6')
    subdir('gtk3')
endif
if get_option('granite').contains('7') or get_option('granite').contains('9')
    subdir('gtk4')
endif
subdir('tests')

# The tests that put up windows run one at a time: they share a display, and each window takes the keyboard from the
# others'.
# The file views' tests; they need a display. They are built here, from the sources, so that it can drive what gestures would:
# valac cannot mix sources from sibling folders
if get_option('granite').contains('9')
    file_grid_test = executable(
        'file-grid-test',
        files('tests/FileGridTest.vala', 'gtk4/Tokyo.vala', 'gtk4/FileView.vala', 'gtk4/EditableLabel.vala', 'gtk4/FileItem.vala',
              'gtk4/FileCell.vala', 'gtk4/FileGrid.vala', 'gtk4/FileRows.vala', 'gtk4/FileList.vala',
              'gtk4/FileColumns.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('granite-9'),
                       dependency('libadwaita-1', version: '>= 1.4'),
                       meson.get_compiler('c').find_library('m', required: false)],
    )
    test('file-grid-9', file_grid_test, timeout: 120, is_parallel: false)
    test('file-grid-granite-9', file_grid_test, env: {'MARBLE_TEST_GRANITE': '1'}, timeout: 120, is_parallel: false)
    file_rows_test = executable(
        'file-rows-test',
        files('tests/FileRowsTest.vala', 'gtk4/Tokyo.vala', 'gtk4/FileView.vala', 'gtk4/EditableLabel.vala', 'gtk4/FileItem.vala',
              'gtk4/FileCell.vala', 'gtk4/FileGrid.vala', 'gtk4/FileRows.vala', 'gtk4/FileList.vala',
              'gtk4/FileColumns.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('granite-9'),
                       dependency('libadwaita-1', version: '>= 1.4'),
                       meson.get_compiler('c').find_library('m', required: false)],
    )
    test('file-rows-9', file_rows_test, timeout: 180, is_parallel: false)
    test('file-rows-granite-9', file_rows_test, env: {'MARBLE_TEST_GRANITE': '1'}, timeout: 180, is_parallel: false)

    places_test = executable(
        'places-test',
        files('tests/PlacesTest.vala', 'gtk4/Tokyo.vala', 'gtk4/SourceList.vala', 'gtk4/HeaderSplit.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('gee-0.8'),
                       dependency('libadwaita-1', version: '>= 1.4')],
    )
    test('places-9', places_test, timeout: 120, is_parallel: false)

    tab_bar_test = executable(
        'tab-bar-test',
        files('tests/TabBarTest.vala', 'gtk4/Tokyo.vala', 'gtk4/TabBar.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('granite-9'),
                       dependency('libadwaita-1', version: '>= 1.4')],
        vala_args: ['-D', 'HAVE_GRANITE'],
    )
    test('tab-bar-9', tab_bar_test, timeout: 120, is_parallel: false)
    test('tab-bar-granite-9', tab_bar_test, env: {'MARBLE_TEST_GRANITE': '1'}, timeout: 120, is_parallel: false)

    # How long the list and column views take with 50,000 items: meson test --benchmark, on a display
    file_rows_bench = executable(
        'file-rows-bench',
        files('tests/FileRowsBench.vala', 'gtk4/Tokyo.vala', 'gtk4/FileView.vala', 'gtk4/EditableLabel.vala', 'gtk4/FileItem.vala',
              'gtk4/FileCell.vala', 'gtk4/FileGrid.vala', 'gtk4/FileRows.vala', 'gtk4/FileList.vala',
              'gtk4/FileColumns.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('granite-9'),
                       dependency('libadwaita-1', version: '>= 1.4'),
                       meson.get_compiler('c').find_library('m', required: false)],
    )
    benchmark('file-rows-50k', file_rows_bench, timeout: 300)
endif

# The navigation bar and breadcrumbs, built from the sources to reach what gestures would; they need a display
if get_option('granite').contains('9')
    navigation_test = executable(
        'navigation-test',
        files('tests/NavigationTest.vala', 'gtk4/Tokyo.vala', 'gtk4/Breadcrumbs.vala', 'gtk4/NavigationBar.vala'),
        dependencies: [dependency('gtk4', version: '>= 4.14'), dependency('granite-9'),
                       dependency('libadwaita-1', version: '>= 1.4'),
                       meson.get_compiler('c').find_library('m', required: false)],
    )
    test('navigation-9', navigation_test, timeout: 120, is_parallel: false)
endif
