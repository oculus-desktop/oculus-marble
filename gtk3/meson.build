gtk3_deps = [
    marble_core_dep,
    dependency('gtk+-3.0', version: '>= 3.24'),
    dependency('granite', version: '>= 6'),
]

marble6 = library(
    'marble-6',
    widget_sources,
    dependencies: gtk3_deps,
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
    vala_header: 'marble-6.h',
    vala_vapi: 'marble-6.vapi',
    install: true,
    install_dir: [true, get_option('includedir') / 'marble-6', true],
    version: '1.0.0'
)

marble6_dep = declare_dependency(
    link_with: marble6,
    include_directories: include_directories('.'),
    dependencies: gtk3_deps,
)

pkg.generate(
    marble6,
    name: 'marble-6',
    description: 'Oculus Marble widgets for Granite 6 (GTK 3)',
    requires: ['marble-core-1', 'gtk+-3.0', 'granite'],
    subdirs: 'marble-6'
)
