core_test = executable(
    'core-test',
    'CoreTest.vala',
    dependencies: [marble_core_dep],
    vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1'],
)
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

test('lint', find_program('bash'), args: [files('lint-test.sh'), meson.project_source_root() / 'tools', meson.current_source_dir()], timeout: 30)

if get_option('examples') and get_option('granite').contains('9')
    executable(
        'ask-example',
        'AskExample.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif

if get_option('examples') and get_option('granite').contains('6')
    executable(
        'ask-example3',
        'AskExample3.vala',
        dependencies: [marble6_dep, dependency('gtk+-3.0')],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk3', '--pkg', 'marble-6', '--pkg', 'cairo'],
    )
endif
