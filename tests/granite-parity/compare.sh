#!/bin/bash
# Build the gallery against Granite 7 and 9, screenshot both in each desktop theme, light and dark, and count differing pixels.
#   compare.sh <output directory>
# Needs: valac, granite-7 and granite (9) headers, oculus-stylesheet, oculus-icons, the Inter and JetBrains Mono fonts,
# python3-gobject, weston, dbus-daemon, ImageMagick.
set -euo pipefail
here="$(dirname "$(readlink -f "$0")")"
out="$(mkdir -p "$1" && readlink -f "$1")"

for v in 7 9; do
    valac --target-glib=2.80 --pkg gtk4 --pkg "granite-$([ $v = 7 ] && echo 7 || echo 9)" \
        -o "$out/gallery-$v" "$here/Gallery.vala" -X -w
done

export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=wayland WAYLAND_DISPLAY=parity
export XDG_RUNTIME_DIR="$(mktemp -d)"
weston --backend=headless --renderer=pixman --width=1280 --height=800 --socket=parity --idle-time=0 > "$out/weston.log" 2>&1 &
trap 'kill $!' EXIT
sleep 2
differ=0
for theme in watson stained-glass tokyo; do
    for mode in light dark; do
        name="$theme-$mode"
        for v in 7 9; do
            mkdir -p "$out/$name/$v"
            XDG_CONFIG_HOME="$(mktemp -d)" dbus-run-session -- python3 "$here/desktop.py" "$theme" "$mode" "$out/gallery-$v" "$out/$name/$v" 2> "$out/$name/$v.log"
        done
    for seven in "$out/$name/7"/*.png; do
        case="$(basename "$seven" .png)"
        nine="$out/$name/9/$case.png"
        pixels="$(compare -metric AE "$seven" "$nine" "$out/$name/$case.diff.png" 2>&1)" && same=1 || same=
        if [ -n "$same" ]; then
            rm "$out/$name/$case.diff.png"
        else
            echo "$name $case: $pixels (7: $(identify -format %wx%h "$seven"), 9: $(identify -format %wx%h "$nine"))"
            differ=1
        fi
    done
    done
done
[ $differ = 0 ] && echo "Granite 7 and 9 match" || exit 1
