gtk4_deps = [
    marble_core_dep,
    dependency('gtk4', version: '>= 4.14'),
    dependency('granite-9'),
]

marble9 = library(
    'marble-9',
    widget_sources,
    dependencies: gtk4_deps,
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1', '--define', 'GTK4'],
    vala_header: 'marble-9.h',
    vala_vapi: 'marble-9.vapi',
    install: true,
    install_dir: [true, get_option('includedir') / 'marble-9', true],
    version: '1.0.0'
)

marble9_dep = declare_dependency(
    link_with: marble9,
    include_directories: include_directories('.'),
    dependencies: gtk4_deps,
)

pkg.generate(
    marble9,
    name: 'marble-9',
    description: 'Oculus Marble widgets for Granite 9',
    requires: ['marble-core-1', 'gtk4', 'granite-9'],
    subdirs: 'marble-9'
)
