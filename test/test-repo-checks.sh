#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-repo-checks.sh: which repository checks a Flutter run runs, against a fake gh
# serving GitHub's compare.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$HERE/.github/scripts/kskill-repo-checks.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <output> <grep -E pattern> [absent]
  if { [ "${4:-}" = absent ] && ! grep -qE "$3" <<<"$2"; } || { [ "${4:-}" != absent ] && grep -qE "$3" <<<"$2"; }; then
    pass=$((pass+1)); echo "ok   $1"
  else failn=$((failn+1)); echo "FAIL $1 (pattern $3${4:+, $4})"; printf '     %s\n' "${2//$'\n'/$'\n'     }"; fi
}
mkdir -p "$T/bin" "$T/fake"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
[ -f "$FAKE/compare.json" ] || { echo "gh: HTTP 502" >&2; exit 1; }
cat "$FAKE/compare.json"
GH
chmod +x "$T/bin/gh"
export FAKE="$T/fake" KSKILL_HOME="$HERE" GH_REPO=owner/repo BASE=b HEAD=h PATH="$T/bin:$PATH"
changed() { jq -n --args '{files: [$ARGS.positional[] | {filename: ., patch: "@@ -1 +1 @@\n-a\n+b"}]}' "$@" > "$FAKE/compare.json"; }
run() { CHECKS="$1" EVENT_NAME="$2" bash "$SCRIPT" 2>&1; echo "exit=$?"; }

WEB='["echo plain-ran", {"run": "echo web-ran", "paths": ["web/*", "pubspec.lock", "lib/**/web_*.dart"]}]'

changed lib/a.dart test/b.dart
out=$(run "$WEB" pull_request)
check "PR touching no path: the plain check runs" "$out" '^plain-ran$'
check "... the paths check is skipped" "$out" 'Skipped, no changed file matches its paths: echo web-ran'
check "... and the run passes" "$out" '^exit=0$'

changed lib/a.dart web/index.html
out=$(run "$WEB" pull_request)
check "PR touching web/: the paths check runs" "$out" '^web-ran$'

changed lib/core/platform/web_storage.dart
out=$(run "$WEB" pull_request)
check "* crosses /: lib/**/web_*.dart matches a nested file" "$out" '^web-ran$'

changed lib/a.dart
out=$(run "$WEB" push)
check "Not a PR: every check runs" "$out" '^web-ran$'

jq -n '{files: [range(300) | {filename: "f\(.)", patch: "x"}]}' > "$FAKE/compare.json"
out=$(run "$WEB" pull_request)
check "300 files: every check runs" "$out" '^web-ran$'

rm -f "$FAKE/compare.json"
out=$(run "$WEB" pull_request)
check "Compare refused: every check runs" "$out" '^web-ran$'
check "... with a warning" "$out" 'Could not list'

out=$(run '["echo plain-ran"]' pull_request)
check "No check has paths: GitHub is not asked" "$out" 'Could not list' absent
check "... and the check runs" "$out" '^plain-ran$'

changed web/x
out=$(run '["false", "echo after"]' pull_request)
check "A failing check fails the run" "$out" '^exit=1$'
check "... after running the others" "$out" '^after$'

out=$(run '[{"paths": ["web/*"]}]' push)
check "An entry without run is refused" "$out" 'each entry is a command'
check "... exit 1" "$out" '^exit=1$'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
