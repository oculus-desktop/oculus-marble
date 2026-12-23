#!/bin/bash
# usage: core-test.sh CORE_TEST_BINARY TESTDIR
bin=$1; here=$2
work=$(mktemp -d); trap 'kill $pid 2>/dev/null; rm -rf $work' EXIT
python3 -I "$here/fake-service.py" "$work/api.sock" & pid=$!
for i in $(seq 50); do [ -S "$work/api.sock" ] && break; sleep 0.1; done
FAKE_AI_OFF=1 python3 -I "$here/fake-service.py" "$work/off.sock" & pid2=$!
for i in $(seq 50); do [ -S "$work/off.sock" ] && break; sleep 0.1; done
trap 'kill $pid $pid2 2>/dev/null; rm -rf $work' EXIT
MODELS_SOCKET=$work/api.sock MODELS_OFF_SOCKET=$work/off.sock "$bin"
