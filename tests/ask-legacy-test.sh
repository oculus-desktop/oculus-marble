#!/bin/bash
# usage: ask-legacy-test.sh TEST_BINARY TESTDIR LIBDIR...   Runs the old accept flow check under a headless mutter (skips without one).
bin=$1; here=$2; shift 2
command -v mutter >/dev/null || { echo "no mutter: skipped"; exit 77; }
work=$(mktemp -d); chmod 700 $work
trap 'kill $pid $mp 2>/dev/null; rm -rf $work' EXIT
python3 -I "$here/fake-service.py" "$work/api.sock" & pid=$!
export XDG_RUNTIME_DIR=$work; sock=marble-legacy-$$
mutter --headless --wayland --no-x11 --wayland-display=$sock --virtual-monitor 800x600 >$work/mutter.log 2>&1 & mp=$!
for i in $(seq 50); do [ -S $work/$sock ] && [ -S "$work/api.sock" ] && break; sleep 0.2; done
libs=$(IFS=:; echo "$*")
WAYLAND_DISPLAY=$sock GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none NO_AT_BRIDGE=1 GSETTINGS_BACKEND=memory \
  DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent OCULUS_MODELS_SOCKET=$work/api.sock LD_LIBRARY_PATH=$libs:$LD_LIBRARY_PATH "$bin"
