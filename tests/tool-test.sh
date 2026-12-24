#!/bin/bash
# usage: tool-test.sh TOOL_TEST_BINARY TESTDIR [TOOL the tool model must have been offered]
bin=$1; here=$2
work=$(mktemp -d); export XDG_DATA_HOME=$work/data; mkdir -p $XDG_DATA_HOME; trap 'kill $pid $pid2 2>/dev/null; rm -rf $work' EXIT
FAKE_TOOLS="$here/tool-script.json" FAKE_LOG=$work/tools.log python3 -I "$here/fake-service.py" "$work/api.sock" & pid=$!
FAKE_TOOLS_OFF=1 FAKE_LOG=$work/text.log python3 -I "$here/fake-service.py" "$work/text.sock" & pid2=$!
for i in $(seq 50); do [ -S "$work/api.sock" ] && [ -S "$work/text.sock" ] && break; sleep 0.1; done
MODELS_LOG=$work/tools.log MODELS_SOCKET=$work/api.sock MODELS_TEXT_SOCKET=$work/text.sock "$bin" || exit 1
# Again with the real schema, so the person's choices go through GSettings (a{ss}) as they do in a native app
data=${OCULUS_MODELS_DATA:-$here}   # our own copy of the schema, so this leg also runs where oculus-models is not checked out
if [ -f "$data/com.oculusdesktop.ai.gschema.xml" ] && command -v glib-compile-schemas >/dev/null; then
    mkdir $work/schemas && cp "$data/com.oculusdesktop.ai.gschema.xml" $work/schemas/ && glib-compile-schemas $work/schemas || exit 1
    GSETTINGS_SCHEMA_DIR=$work/schemas GSETTINGS_BACKEND=memory MODELS_LOG=$work/tools.log MODELS_SOCKET=$work/api.sock MODELS_TEXT_SOCKET=$work/text.sock "$bin" || { echo "FAIL: with GSettings"; exit 1; }
fi
# The text-only model was never sent a tool
if grep -q '"tools": \["' $work/text.log; then echo "FAIL: a text-only model was sent tools"; exit 1; fi
# The tool model was
grep -q "\"${3:-mail.read_message}\"" $work/tools.log || { echo "FAIL: the tool model was sent no tools"; exit 1; }
