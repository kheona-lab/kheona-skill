#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-ios-plan.sh: when a Flutter PR runs the macOS iOS-packages job, against a
# fake gh serving GitHub's compare.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$HERE/.github/scripts/kskill-ios-plan.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <output> <grep -E pattern> [absent]
  if { [ "${4:-}" = absent ] && ! grep -qE "$3" <<<"$2"; } || { [ "${4:-}" != absent ] && grep -qE "$3" <<<"$2"; }; then
    pass=$((pass+1)); echo "ok   $1"
  else failn=$((failn+1)); echo "FAIL $1 (pattern $3${4:+, $4})"; printf '     %s\n' "${2//$'\n'/$'\n'     }"; fi
}
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
[ -f "$FAKE/compare.json" ] || { echo "gh: HTTP 502" >&2; exit 1; }
cat "$FAKE/compare.json"
GH
chmod +x "$T/bin/gh"
FAKE="$T/fake"; mkdir -p "$FAKE"
compare() { printf '%s' "$1" > "$FAKE/compare.json"; }
file() { echo "{\"filename\":\"$1\",\"patch\":\"$2\"}"; }
# An app whose ios/ is only in the commit's tree (a sparse checkout), and one with no ios/ at all.
R="$T/app"; mkdir -p "$R/ios"; echo x > "$R/ios/Podfile"; echo 'name: a' > "$R/pubspec.yaml"
git -C "$R" init -q; git -C "$R" add .; git -C "$R" -c user.name=t -c user.email=t@t commit -qm one; rm -rf "$R/ios"
N="$T/noios"; mkdir -p "$N"; git -C "$N" init -q; echo 'name: a' > "$N/pubspec.yaml"; git -C "$N" add .
git -C "$N" -c user.name=t -c user.email=t@t commit -qm one
plan() { local dir=$1; shift; (cd "$dir" && env PATH="$T/bin:$PATH" FAKE="$FAKE" GH_REPO=o/r BASE=b HEAD=h KSKILL_HOME="$HERE" \
  EVENT_NAME=pull_request "$@" bash "$SCRIPT" 2>&1); }

compare "{\"files\":[$(file pubspec.lock '@@ -1 +1 @@\n-a\n+b')]}"
out=$(plan "$R");                          check "pubspec.lock changed: runs"                  "$out" '^run=true$'
out=$(plan "$R" EVENT_NAME=push);          check "a push: never runs"                          "$out" '^run=false$'
out=$(plan "$N");                          check "no ios/: never runs"                         "$out" '^run=false$'
compare "{\"files\":[$(file ios/Podfile.lock '@@ -1 +1 @@\n-a\n+b')]}"
out=$(plan "$R");                          check "ios/ changed: runs"                          "$out" '^run=true$'
compare "{\"files\":[$(file pubspec.yaml '@@ -1 +1 @@\n-version: 1.0.0+1\n+version: 1.0.1+2')],\"x\":1}"
out=$(plan "$R");                          check "pubspec.yaml version only: skipped"          "$out" '^run=false$'
compare "{\"files\":[$(file pubspec.yaml '@@ -1 +1 @@\n-  http: 1.0.0\n+  http: 1.1.0')]}"
out=$(plan "$R");                          check "pubspec.yaml dependency: runs"               "$out" '^run=true$'
compare "{\"files\":[$(file lib/main.dart '@@ -1 +1 @@\n-a\n+b')]}"
out=$(plan "$R");                          check "Dart code only: skipped"                     "$out" '^run=false$'
rm -f "$FAKE/compare.json"
out=$(plan "$R");                          check "compare unreadable: runs anyway"             "$out" '^run=true$'
check "... and says so"                                                                   "$out" 'Could not list'
echo '{"workflows":{"ci":{"iosPackages":true},"cd":{"ios":{"xcode":"26.1"}}}}' > "$N/.kheona.json"
compare "{\"files\":[$(file pubspec.lock '@@ -1 +1 @@\n-a\n+b')]}"
out=$(plan "$N");                          check "iosPackages true without ios/: runs"         "$out" '^run=true$'
check "... with the configured Xcode"                                                     "$out" '^xcode=26\.1$'
echo '{"workflows":{"ci":{"iosPackages":false}}}' > "$R/.kheona.json"
out=$(plan "$R");                          check "iosPackages false: never runs"               "$out" '^run=false$'
echo '{"workflows":{"cd":{"ios":{"xcode":"latest"}}}}' > "$R/.kheona.json"
out=$(plan "$R"); rc=$?;                   check "a bad Xcode version: refused"                "$out" 'must be a version'
check "... and prints no decision"                                                        "$out" '^run=' absent
[ "$rc" -ne 0 ] && { pass=$((pass+1)); echo "ok   ... and fails"; } || { failn=$((failn+1)); echo "FAIL ... and fails"; }
echo '{' > "$R/.kheona.json"
out=$(plan "$R");                          check "an invalid .kheona.json: refused"            "$out" 'not valid JSON'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
