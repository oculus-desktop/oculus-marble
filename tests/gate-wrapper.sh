#!/bin/bash
# Manual harness (not run by meson): the Accept button counts only for a real click or key press.
# Real keys: dbus-run-session -- bash -c 'export SAVED_BUS=$DBUS_SESSION_BUS_ADDRESS; .build/offscreen.sh gl <this> "wait 6" "key Tab"... "key Return"' -> prints "applied:" (the example needs six Tabs: the two text views take focus too).
# FORGE=1 with "wait 9": a script calls clicked () on the buttons -> "forging a click" printed and nothing applied.
# Runs inside offscreen.sh (mutter on the dbus-run-session bus, SAVED_BUS). Starts the Ask example and types real keys at its card.
S=/var/lib/flatpak/runtime/com.oculusdesktop.Sdk/x86_64/27.0/active/files
W=$(mktemp -d); SOCK=$W/api.sock
FAKE_TOOLS=$PWD/.build/marble-tools-wt/tests/example-script.json python3 -I .build/marble-tools-wt/tests/fake-service.py $SOCK & STUB=$!
sleep 0.5
env ${FORGE:+ASK_FORGE=1} OCULUS_MODELS_SOCKET=$SOCK "ASK_SHOT=$PWD/.build/marble-gate.png,${SHOTAT:-22},${QUESTION:-Shorten}" \
GSETTINGS_BACKEND=memory XDG_DATA_DIRS=$S/share:/usr/share FONTCONFIG_FILE=$PWD/.build/qa/fonts.conf \
LD_LIBRARY_PATH=$PWD/.build/marble-tools-b/core:$PWD/.build/marble-tools-b/gtk4:$S/lib:$S/lib64:$S/lib/x86_64-linux-gnu \
  .build/monitor-styled.sh .build/marble-tools-b/tests/ask-example > $W/app.log 2>&1 &
APP=$!
DBUS_SESSION_BUS_ADDRESS=$SAVED_BUS python3 -I oculus-marble/tests/send-keys.py "$@"
wait $APP
grep -E "forging|applied|saved" $W/app.log | head -20
kill $STUB
