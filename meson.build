project(
    'oculus-marble',
    'vala', 'c',
    version: '1.0.0',
    license: 'LGPL-2.1-or-later',
    meson_version: '>= 1.1'
)

# Marble carries the Oculus-specific widgets that apps share, the way Granite carries elementary's. It comes in a
# toolkit-free part (talking to the model service) and one build of the widgets per Granite major. Only Granite 9
# (GTK 4) is built so far: -Dgranite=9. The Granite 6 (GTK 3) and 7 builds are not written yet.
add_project_arguments('-DGETTEXT_PACKAGE="oculus-marble"', '-DG_LOG_DOMAIN="Marble"', language: 'c')

pkg = import('pkgconfig')

subdir('core')
if get_option('granite') == '9'
    subdir('gtk4')
endif
subdir('tests')
