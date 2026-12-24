#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-flutter-test.mjs, `flutter` a recorder: every test file runs exactly once,
# those that cannot share a bundle on their own; a failing bundled run is decided file by file; nothing is left behind.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
mkdir -p "$T/bin" "$T/app/test/a" "$T/app/test/own"
cat > "$T/bin/flutter" <<'F'
#!/usr/bin/env bash
echo "flutter $*" >> "$LOG"
cat test/kskill_bundle_*_test.dart >> "$BUNDLES" 2>/dev/null
n=$(grep -c '' "$LOG"); set -- $CODES; eval "exit \${$n:-0}"
F
chmod +x "$T/bin/flutter"; cd "$T/app" || exit 1
for i in 1 2 3 4 5; do printf 'void main() {\n}\n' > "test/a/t${i}_test.dart"; done
printf "@Tags(['slow'])\nvoid main() {}\n" > test/tagged_test.dart
printf "void main() { matchesGoldenFile('x.png'); }\n" > test/golden_test.dart
printf "Future<void> main() async {}\n" > test/async_test.dart
printf 'void main() {}\n' > test/own/own_test.dart; echo > test/own/flutter_test_config.dart
run() { : > "$T/log"; : > "$T/bundles"; CODES=$1; shift; LOG="$T/log" BUNDLES="$T/bundles" CODES=$CODES PATH="$T/bin:$PATH" node "$HERE/.github/scripts/kskill-flutter-test.mjs" "$@" 2>&1; echo "rc=$?"; }

out=$(run "0" 2)
check "a green bundled run passes" "$out" '5 test files in 2 bundles, 4 on their own.*rc=0$'
check "... in one flutter run" "$(grep -c '' "$T/log")" '^1$'
check "... every shareable file in a bundle, once" "$(grep -oE "import 'a/t[0-9]_test" "$T/bundles" | sort | uniq -c | tr -s ' \n' ' ')" "^ 1 import 'a/t1_test 1 import 'a/t2_test 1 import 'a/t3_test 1 import 'a/t4_test 1 import 'a/t5_test $"
for f in tagged golden async own/own; do check "... $f on its own" "$(cat "$T/log")" "test/${f}_test\.dart"; done
check "... none of them in a bundle too" "$(grep -cE 'tagged|golden|async_|own' "$T/bundles")" '^0$'
check "... no bundle left" "$(find test -name "kskill_bundle*" | wc -l | tr -d " ")" '^0$'
out=$(run "1 0" 2)
check "red together, green apart: passes, with a warning" "$out" '::warning::The tests pass file by file.*rc=0$'
check "... the second run is the whole suite" "$(sed -n 2p "$T/log")" '^flutter test --concurrency=2$'
check "red together and apart: fails" "$(run "1 1" 2)" 'rc=1$'
check "... no bundle left" "$(find test -name "kskill_bundle*" | wc -l | tr -d " ")" '^0$'
run "0" 2 --separate -- --coverage >/dev/null
check "--separate: no bundle, the arguments passed on" "$(cat "$T/log")" '^flutter test --concurrency=2 --coverage$'
run "0" 8 >/dev/null
check "too few files to be worth it: as before" "$(cat "$T/log")" '^flutter test --concurrency=8$'
check "a bad concurrency is refused" "$(run "0" x)" 'rc=64$'
echo "flutter-test: $pass passed, $failed failed"; [ "$failed" = 0 ]
