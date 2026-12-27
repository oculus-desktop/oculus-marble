#!/bin/bash
# usage: core-test.sh CORE_TEST_BINARY TESTDIR
bin=$1; here=$2
work=$(mktemp -d); trap 'kill $pid 2>/dev/null; rm -rf $work' EXIT
python3 -I "$here/fake-service.py" "$work/api.sock" & pid=$!
for i in $(seq 50); do [ -S "$work/api.sock" ] && break; sleep 0.1; done
FAKE_AI_OFF=1 python3 -I "$here/fake-service.py" "$work/off.sock" & pid2=$!
for i in $(seq 50); do [ -S "$work/off.sock" ] && break; sleep 0.1; done
FAKE_INSTALL=1 FAKE_INSTALLING=1 python3 -I "$here/fake-service.py" "$work/inst.sock" & pid3=$!
for i in $(seq 50); do [ -S "$work/inst.sock" ] && break; sleep 0.1; done
FAKE_RANKED=1 python3 -I "$here/fake-service.py" "$work/ranked.sock" & pid4=$!
for i in $(seq 50); do [ -S "$work/ranked.sock" ] && break; sleep 0.1; done
trap 'kill $pid $pid2 $pid3 $pid4 2>/dev/null; rm -rf $work' EXIT
MODELS_SOCKET=$work/api.sock MODELS_OFF_SOCKET=$work/off.sock MODELS_INSTALL_SOCKET=$work/inst.sock MODELS_RANKED_SOCKET=$work/ranked.sock "$bin"
