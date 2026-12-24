#!/bin/bash
# usage: lint-test.sh TOOLDIR TESTDIR
tool=$1/check-no-app-actions; here=$2
work=$(mktemp -d); trap 'rm -rf $work' EXIT
mkdir $work/good $work/bad; cp "$here/lint/good.vala" $work/good/; cp "$here/lint/bad.vala" $work/bad/
python3 -I "$tool" --allow /dev/null $work/good >/dev/null || { echo "FAIL: the good file was refused"; exit 1; }
python3 -I "$tool" --allow /dev/null $work/bad > $work/out.txt && { echo "FAIL: the bad file passed"; exit 1; }
for want in accepted-api direct-model direct-execute tool-declaration; do
    grep -q "\[$want\]" $work/out.txt || { echo "FAIL: no $want finding"; cat $work/out.txt; exit 1; }
done
[ "$(grep -c '\[tool-declaration\]' $work/out.txt)" = 2 ] || { echo "FAIL: expected two tool-declaration findings"; cat $work/out.txt; exit 1; }
# the allowlist silences a rule for a file (paths are relative to where the lint runs)
(cd $work && printf 'bad/bad.vala:accepted-api\n' > allow.txt && python3 -I "$tool" --allow allow.txt bad | grep -q "\[accepted-api\]") && { echo "FAIL: the allowlist did not apply"; exit 1; }
# The helper any app repository runs as a meson test: its source root, its allowlist, exit 77 without python3
helper=$1/marble-lint-test
mkdir -p $work/app/src; cp "$here/lint/good.vala" $work/app/src/
"$helper" $work/app >/dev/null || { echo "FAIL: the helper refused a good app"; exit 1; }
cp "$here/lint/bad.vala" $work/app/src/
"$helper" $work/app > $work/helper.txt && { echo "FAIL: the helper passed a bad app"; exit 1; }
grep -q "src/bad.vala" $work/helper.txt || { echo "FAIL: the helper did not name the file"; cat $work/helper.txt; exit 1; }
printf 'src/bad.vala:accepted-api\nsrc/bad.vala:direct-model\nsrc/bad.vala:direct-execute\nsrc/bad.vala:tool-declaration\n' > $work/app/.marble-lint-allow
"$helper" $work/app >/dev/null || { echo "FAIL: the helper ignored the app's allowlist"; exit 1; }
python3 -I "$tool" --rules | grep -q "^direct-execute:" || { echo "FAIL: --rules"; exit 1; }
echo OK
