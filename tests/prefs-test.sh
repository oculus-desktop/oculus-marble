#!/bin/bash
# usage: prefs-test.sh PREFS_TEST_BINARY TESTDIR — the choices through GSettings, with a private memory backend and no service
bin=$1; here=$2
work=$(mktemp -d); trap 'rm -rf $work' EXIT
command -v glib-compile-schemas >/dev/null || exit 77
mkdir "$work/schemas"; cp "$here/com.oculusdesktop.ai.gschema.xml" "$work/schemas/"; glib-compile-schemas "$work/schemas"
mkdir "$work/run"
XDG_RUNTIME_DIR=$work/run GSETTINGS_SCHEMA_DIR=$work/schemas GSETTINGS_BACKEND=memory "$bin" gsettings
