#!/bin/bash
# usage: lint-test.sh TOOLDIR TESTDIR
tool=$1/check-no-app-actions; here=$2
work=$(mktemp -d); trap 'rm -rf $work' EXIT
mkdir $work/good $work/bad; cp "$here/lint/good.vala" $work/good/; cp "$here/lint/bad.vala" $work/bad/
python3 -I "$tool" --allow /dev/null $work/good >/dev/null || { echo "FAIL: the good file was refused"; exit 1; }
python3 -I "$tool" --allow /dev/null $work/bad > $work/out.txt && { echo "FAIL: the bad file passed"; exit 1; }
for want in accepted-api direct-model tool-declaration; do
    grep -q "\[$want\]" $work/out.txt || { echo "FAIL: no $want finding"; cat $work/out.txt; exit 1; }
done
[ "$(grep -c '\[tool-declaration\]' $work/out.txt)" = 2 ] || { echo "FAIL: expected two tool-declaration findings"; cat $work/out.txt; exit 1; }
# the allowlist silences a rule for a file (paths are relative to where the lint runs)
(cd $work && printf 'bad/bad.vala:accepted-api\n' > allow.txt && python3 -I "$tool" --allow allow.txt bad | grep -q "\[accepted-api\]") && { echo "FAIL: the allowlist did not apply"; exit 1; }
echo OK
