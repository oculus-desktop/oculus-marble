#!/bin/bash
# Build the gallery against Granite 7 and 9, screenshot both under the Oculus stylesheet and count differing pixels.
#   compare.sh <output directory>
# Needs: valac, granite-7 and granite (9) headers, oculus-stylesheet, oculus-icons, Inter, xvfb-run, ImageMagick.
set -euo pipefail
here="$(dirname "$(readlink -f "$0")")"
out="$(mkdir -p "$1" && readlink -f "$1")"

for v in 7 9; do
    valac --target-glib=2.80 --pkg gtk4 --pkg "granite-$([ $v = 7 ] && echo 7 || echo 9)" \
        -o "$out/gallery-$v" "$here/Gallery.vala" -X -w
done

export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=x11
export XDG_RUNTIME_DIR="$(mktemp -d)"
differ=0
for theme in blueberry blueberry:dark blueberry-tokyo blueberry-tokyo:dark blueberry-glass blueberry-glass:dark; do
    name="${theme/:/-}"
    for v in 7 9; do
        mkdir -p "$out/$name/$v"
        GTK_THEME="io.elementary.stylesheet.$theme" xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- \
            "$out/gallery-$v" "$out/$name/$v" 2> "$out/$name/$v.log"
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
[ $differ = 0 ] && echo "Granite 7 and 9 match" || exit 1
