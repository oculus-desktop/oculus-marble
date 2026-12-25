#!/bin/bash
# usage: vapi-deps-test.sh VALAC GRANITE_MAJOR VAPIDIR...   A program naming only marble-<major> compiles.
valac=$1 major=$2; shift 2
work=$(mktemp -d)
trap 'rm -rf $work' EXIT
echo 'void main () { var type = typeof (Marble.AskPanel); assert (type.is_object ()); }' > $work/app.vala
dirs=()
for d; do dirs+=(--vapidir "$d"); done
"$valac" -C -d $work "${dirs[@]}" --pkg marble-$major $work/app.vala
