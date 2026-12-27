# oculus-contrast-v1, served by Gala: light or dark text over a translucent header bar
scanner = find_program(dependency('wayland-scanner', native: true).get_variable(pkgconfig: 'wayland_scanner'))
contrast_protocol = [
    custom_target(
        'oculus-contrast-v1-client-protocol.h',
        command: [scanner, 'client-header', '@INPUT@', '@OUTPUT@'],
        input: '../protocol/oculus-contrast-v1.xml',
        output: 'oculus-contrast-v1-client-protocol.h',
    ),
    custom_target(
        'oculus-contrast-v1-protocol.c',
        command: [scanner, 'private-code', '@INPUT@', '@OUTPUT@'],
        input: '../protocol/oculus-contrast-v1.xml',
        output: 'oculus-contrast-v1-protocol.c',
    ),
]

# The GTK 4 widgets, once for each Granite major that is wanted: 7 and 9 share the source and differ only in which Granite
# the application links, since two Granite majors cannot live in one process.
foreach major : get_option('granite')
    if major == '7' or major == '9'
        gtk4_deps = [
            marble_core_dep,
            dependency('gtk4', version: '>= 4.14'),
            dependency('granite-' + major),
            dependency('gee-0.8'),
            meson.get_compiler('c').find_library('m', required: false),
            dependency('libadwaita-1', version: '>= 1.4'),
            dependency('gtk4-wayland'),
            dependency('wayland-client'),
            meson.get_compiler('c').find_library('m'),
        ]

        lib = library(
            'marble-' + major,
            widget_sources,
            # GTK 4 only: elementary's source list, for app sidebars, and the view for settings pages
            files('Tokyo.vala', 'SourceList.vala', 'HeaderSplit.vala', 'TabBar.vala', 'SettingsView.vala', 'StackSwitcher.vala',
                  'FileView.vala', 'EditableLabel.vala', 'FileItem.vala', 'FileCell.vala', 'FileGrid.vala',
                  'FileRows.vala', 'FileList.vala', 'FileColumns.vala',
                  'Breadcrumbs.vala', 'NavigationBar.vala'),
            # The coloured header bar of an app's brand
            files('Brand.vala', 'HeaderContrast.vala', 'contrast-wayland.c', 'contrast.vapi'),
            # Flat windows: a page and its header bar as one surface, beside a sidebar or not
            files('Flat.vala'),
            contrast_protocol,
            dependencies: gtk4_deps,
            vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1', '--define', 'GTK4'],
            vala_header: 'marble-' + major + '.h',
            vala_vapi: 'marble-' + major + '.vapi',
            install: true,
            install_dir: [true, get_option('includedir') / ('marble-' + major), true],
            version: '1.0.0'
        )

        # What the vapi refers to (Adw among it), so apps need no --pkg of their own for that
        configure_file(
            input: 'marble.deps.in',
            output: 'marble-' + major + '.deps',
            configuration: {'MAJOR': major},
            install: true,
            install_dir: get_option('datadir') / 'vala' / 'vapi'
        )

        lib_dep = declare_dependency(
            link_with: lib,
            include_directories: include_directories('.'),
            dependencies: gtk4_deps,
        )
        if major == '9'
            marble9_dep = lib_dep
        endif

        pkg.generate(
            lib,
            name: 'marble-' + major,
            description: 'Oculus Marble widgets for Granite ' + major,
            requires: ['marble-core-1', 'gtk4', 'granite-' + major, 'gee-0.8', 'libadwaita-1'],
            subdirs: 'marble-' + major
        )
    endif
endforeach
