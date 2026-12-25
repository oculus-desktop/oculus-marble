# The Ask icon, shared by every app that has an Ask button
icons = get_option('datadir') / 'icons' / 'hicolor'
foreach size : ['16', '24', '32', '48']
    install_data(size / 'ai-ask.svg', install_dir: icons / (size + 'x' + size) / 'actions')
    install_data(size / 'ai-ask.svg', install_dir: icons / (size + 'x' + size + '@2') / 'actions')
endforeach
# hicolor has no symbolic/actions folder; GTK looks for a symbolic action here
install_data('ai-ask-symbolic.svg', install_dir: icons / 'scalable' / 'actions')
