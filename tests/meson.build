core_test = executable(
    'core-test',
    'CoreTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
prefs_test = executable(
    'prefs-test',
    'PrefsTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
test('prefs', find_program('bash'), args: [files('prefs-test.sh'), prefs_test, meson.current_source_dir()], timeout: 60)
python = find_program('python3', required: false)
if python.found()
    test('core', find_program('bash'), args: [files('core-test.sh'), core_test, meson.current_source_dir()], timeout: 60)
endif

tool_test = executable(
    'tool-test',
    'ToolTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
if python.found()
    test('tools', find_program('bash'), args: [files('tool-test.sh'), tool_test, meson.current_source_dir()], timeout: 60)
endif

pack_test = executable(
    'pack-test',
    'PackTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
if python.found()
    test('packs', find_program('bash'), args: [files('tool-test.sh'), pack_test, meson.current_source_dir()], timeout: 60)
endif

new_pack_test = executable(
    'new-pack-test',
    'NewPackTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
if python.found()
    test('new-packs', find_program('bash'), args: [files('tool-test.sh'), new_pack_test, meson.current_source_dir(), 'files.list'], timeout: 90)
endif

contractor_test = executable(
    'contractor-test',
    'ContractorTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
if find_program('dbus-daemon', required: false).found()
    test('contractor', contractor_test, timeout: 60)
endif

desktop_theme_test = executable(
    'desktop-theme-test',
    'DesktopThemeTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
if find_program('dbus-daemon', required: false).found()
    test('desktop-theme', desktop_theme_test, timeout: 90)
endif

test('lint', find_program('bash'), args: [files('lint-test.sh'), meson.project_source_root() / 'tools', meson.current_source_dir()], timeout: 30)

if get_option('examples') and get_option('granite').contains('9')
    executable(
        'ask-example',
        'AskExample.vala', 'ExampleSettings.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif

if get_option('examples') and get_option('granite').contains('6')
    executable(
        'ask-example3',
        'AskExample3.vala', 'ExampleSettings.vala',
        dependencies: [marble6_dep, dependency('gtk+-3.0')],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk3', '--pkg', 'marble-6', '--pkg', 'cairo'],
    )
endif

# The panels and cards an app discards are freed
finalize_env = {'FAKE_TOOLS': meson.current_source_dir() / 'tool-script.json', 'FAKE_ONLY_TOOLS': '1'}

# The old suggest-and-accept flow is deprecated but must keep working until every app has moved to tools
if get_option('granite').contains('9')
    legacy9 = executable(
        'ask-legacy-test9',
        'AskLegacyTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--define=GTK4', '--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    test('ask-legacy-9', find_program('bash'), args: [files('ask-legacy-test.sh'), legacy9, meson.current_source_dir(),
         meson.project_build_root() / 'core', meson.project_build_root() / 'gtk4'], timeout: 60, is_parallel: false)
    finalize9 = executable(
        'ask-finalize-test9',
        'AskFinalizeTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--define=GTK4', '--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    test('ask-finalize-9', find_program('bash'), args: [files('ask-legacy-test.sh'), finalize9, meson.current_source_dir(),
         meson.project_build_root() / 'core', meson.project_build_root() / 'gtk4'], env: finalize_env, timeout: 90, is_parallel: false)
endif
if get_option('granite').contains('6')
    legacy6 = executable(
        'ask-legacy-test6',
        'AskLegacyTest.vala',
        dependencies: [marble6_dep, dependency('gtk+-3.0')],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk3', '--pkg', 'marble-6'],
    )
    test('ask-legacy-6', find_program('bash'), args: [files('ask-legacy-test.sh'), legacy6, meson.current_source_dir(),
         meson.project_build_root() / 'core', meson.project_build_root() / 'gtk3'], timeout: 60, is_parallel: false)
    finalize6 = executable(
        'ask-finalize-test6',
        'AskFinalizeTest.vala',
        dependencies: [marble6_dep, dependency('gtk+-3.0')],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk3', '--pkg', 'marble-6'],
    )
    test('ask-finalize-6', find_program('bash'), args: [files('ask-legacy-test.sh'), finalize6, meson.current_source_dir(),
         meson.project_build_root() / 'core', meson.project_build_root() / 'gtk3'], env: finalize_env, timeout: 90, is_parallel: false)
endif

# The source list needs a display; skipped without one
if get_option('granite').contains('9')
    source_list_test = executable(
        'source-list-test',
        'SourceListTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9', '--pkg', 'gtk4'],
    )
    test('source-list-9', source_list_test, is_parallel: false)
endif

# Settings pages with tabs and search; needs a display
if get_option('granite').contains('9')
    settings_view_test = executable(
        'settings-view-test',
        'SettingsViewTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    test('settings-view-9', find_program('bash'), args: [files('ask-legacy-test.sh'), settings_view_test,
         meson.current_source_dir(), meson.project_build_root() / 'core', meson.project_build_root() / 'gtk4'], timeout: 90, is_parallel: false)
endif

# The header bar colours: no display needed
if get_option('granite').contains('9')
    brand_test = executable(
        'brand-test',
        'BrandTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    test('brand', brand_test)
endif

# Flat windows; needs a display
if get_option('granite').contains('9')
    flat_test = executable(
        'flat-test',
        'FlatTest.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    test('flat-9', find_program('bash'), args: [files('ask-legacy-test.sh'), flat_test,
         meson.current_source_dir(), meson.project_build_root() / 'core', meson.project_build_root() / 'gtk4'], timeout: 90, is_parallel: false)
endif

# Each widget vapi brings the packages it refers to
foreach major : get_option('granite')
    test('vapi-deps-' + major, find_program('bash'), args: [files('vapi-deps-test.sh'), find_program('valac'), major,
         meson.project_build_root() / 'core', meson.project_build_root() / (major == '6' ? 'gtk3' : 'gtk4')], timeout: 60)
endforeach

# A folder in each file view, for comparison shots
if get_option('examples') and get_option('granite').contains('9')
    executable(
        'file-view-example',
        'FileViewExample.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif

# How long the icon view takes with 50,000 items: meson test --benchmark, on a display
if get_option('granite').contains('9')
    file_grid_bench = executable(
        'file-grid-bench',
        'FileGridBench.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
    benchmark('file-grid-50k', file_grid_bench, timeout: 300)
endif

# The places sidebar, the tab bar and two header bars, for comparison shots
if get_option('examples') and get_option('granite').contains('9')
    executable(
        'controls-example',
        'ControlsExample.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif

# The navigation bar and breadcrumbs, to try by hand and for comparison shots
if get_option('examples') and get_option('granite').contains('9')
    executable(
        'navigation-example',
        'NavigationExample.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif
