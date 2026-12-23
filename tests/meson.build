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

if get_option('examples') and get_option('granite') == '9'
    executable(
        'ask-example',
        'AskExample.vala',
        dependencies: [marble9_dep],
        vala_args: ['--vapidir', meson.project_build_root() / 'core', '--pkg', 'marble-core-1',
                    '--vapidir', meson.project_build_root() / 'gtk4', '--pkg', 'marble-9'],
    )
endif
