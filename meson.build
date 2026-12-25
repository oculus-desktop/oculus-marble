project(
    'oculus-marble',
    'vala', 'c',
    # Follows the Platform: releases are tagged 27.0-N
    version: '27.0',
    license: 'LGPL-2.1-or-later',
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
