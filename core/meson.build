core_deps = [
    dependency('glib-2.0', version: '>= 2.80'),
    dependency('gobject-2.0'),
    dependency('gio-2.0'),
    dependency('gio-unix-2.0'),
    dependency('libsoup-3.0'),
    dependency('json-glib-1.0'),
]

marble_core = library(
    'marble-core-1',
    'ModelsClient.vala',
    'AiGate.vala',
    'InstallWatch.vala',
    'ToolPolicy.vala',
    'Tool.vala',
    'HumanGate.vala',
    'ToolSettings.vala',
    'ToolRunner.vala',
    'packs/Core.vala',
    'packs/Document.vala',
    'packs/Mail.vala',
    'packs/Others.vala',
    'packs/Adapters.vala',
    'packs/Files.vala',
    'packs/Settings.vala',
    'packs/Create.vala',
    'ModelPrefs.vala',
    'Contractor.vala',
    'DesktopTheme.vala',
    dependencies: core_deps + [meson.get_compiler('vala').find_library('posix')],
    vala_header: 'marble-core.h',
    vala_vapi: 'marble-core-1.vapi',
    vala_gir: 'MarbleCore-1.gir',
    install: true,
    install_dir: [true, get_option('includedir') / 'marble-core-1', true, true],
    version: '1.0.0'
)

# The vapi's API uses Json and Soup, so consumers need no --pkg for them
configure_file(
    input: 'marble-core-1.deps',
    output: 'marble-core-1.deps',
    copy: true,
    install: true,
    install_dir: get_option('datadir') / 'vala' / 'vapi'
)

marble_core_dep = declare_dependency(
    link_with: marble_core,
    include_directories: include_directories('.'),
    sources: [],
    dependencies: core_deps,
)

pkg.generate(
    marble_core,
    name: 'marble-core-1',
    description: 'Oculus Marble: the model service client',
    requires: ['glib-2.0', 'gio-2.0', 'gio-unix-2.0', 'libsoup-3.0', 'json-glib-1.0'],
    subdirs: 'marble-core-1',
    variables: {'lint_test': '${prefix}/' + get_option('bindir') + '/marble-lint-test'}
)
