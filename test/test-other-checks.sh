#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-other-checks.sh: the gate of a repository with no stack waits for the
# other apps' checks on the head commit, against a fake gh.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$HERE/.github/scripts/kskill-other-checks.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <output> <grep -E pattern>
  if grep -qE "$3" <<<"$2"; then pass=$((pass+1)); echo "ok   $1"
  else failn=$((failn+1)); echo "FAIL $1 (pattern $3)"; printf '     %s\n' "${2//$'\n'/$'\n'     }"; fi
}
mkdir -p "$T/bin" "$T/fake"
# The fake serves runs-<n>.json / status-<n>.json, n counting its calls per kind (the last file repeats).
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
jqx=.; path=""; args=("$@")
for ((i = 1; i < ${#args[@]}; i++)); do case "${args[i]}" in --jq) jqx=${args[i+1]}; i=$((i+1)) ;; -*) ;; *) [ -n "$path" ] || path=${args[i]} ;; esac; done
[ -f "$FAKE/down" ] && { echo "gh: HTTP 502" >&2; exit 1; }
case "$path" in */commits/base/*) [ -f "$FAKE/base-down" ] && { echo "gh: HTTP 502" >&2; exit 1; }; pre=base- ;; *) pre="" ;; esac
case "$path" in */check-runs*) k=${pre}runs ;; */status) k=${pre}status ;; *) echo "fake gh: unexpected $*" >&2; exit 1 ;; esac
n=$(( $(cat "$FAKE/n-$k" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FAKE/n-$k"
f="$FAKE/$k-$n.json"; while [ ! -f "$f" ] && [ "$n" -gt 1 ]; do n=$((n-1)); f="$FAKE/$k-$n.json"; done
jq -r "$jqx" "$f"
GH
chmod +x "$T/bin/gh"
FAKE="$T/fake"
reset() { rm -f "$FAKE"/*; }
runs() { echo "{\"check_runs\":[$2]}" > "$FAKE/runs-$1.json"; }
status() { echo "{\"statuses\":[$2]}" > "$FAKE/status-$1.json"; }
cr() { echo "{\"name\":\"$1\",\"app\":{\"slug\":\"${4:-cloudflare-workers-and-pages}\"},\"status\":\"$2\",\"conclusion\":${3:-null}}"; }
base() { echo "{\"check_runs\":[$1]}" > "$FAKE/base-runs-1.json"; echo '{"statuses":[]}' > "$FAKE/base-status-1.json"; }
st() { echo "{\"context\":\"$1\",\"state\":\"$2\"}"; }
OWN=$(cr 'call / Other checks' in_progress null github-actions)
go() { env PATH="$T/bin:$PATH" FAKE="$FAKE" GH_REPO=o/r SHA=0123456789abcdef WAIT_APPEAR="${APPEAR:-2}" TIMEOUT=4 INTERVAL=1 ${B:+BASE=$B} bash "$SCRIPT" 2>&1; echo "rc=$?"; }

reset; runs 1 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; status 1 ''
out=$(go);  check "the build passed: passes"                        "$out" 'Every other check passed.*Workers Builds: web'
check "... exit 0"                                                  "$out" '^rc=0$'
reset; runs 1 "$OWN,$(cr 'Workers Builds: web' completed '"failure"')"; status 1 ''
out=$(go);  check "the build failed: fails, naming it"              "$out" 'Checks failed.*Workers Builds: web \(failure\)'
check "... exit 1"                                                  "$out" '^rc=1$'
reset; runs 1 "$OWN,$(cr 'Workers Builds: web' in_progress)"; runs 3 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; status 1 ''
out=$(go);  check "in progress, then passed: waits, passes"         "$out" '^rc=0$'
reset; runs 1 "$OWN"; runs 2 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; status 1 ''
out=$(go);  check "appears late: waits for it"                      "$out" 'Every other check passed'
reset; runs 1 "$OWN"; status 1 ''
out=$(go);  check "no other check at all: passes, saying so"        "$out" 'nothing else gates it'
check "... exit 0"                                                  "$out" '^rc=0$'
reset; runs 1 "$OWN,$(cr 'Workers Builds: web' in_progress)"; status 1 ''
out=$(go);  check "never finishes: times out, fails"                "$out" 'did not finish'
check "... exit 1"                                                  "$out" '^rc=1$'
reset; runs 1 "$OWN"; status 1 "$(st ci/legacy success)"
out=$(go);  check "a commit status counts"                          "$out" 'Every other check passed.*ci/legacy'
reset; runs 1 "$OWN"; status 1 "$(st ci/legacy pending)"; status 3 "$(st ci/legacy failure)"
out=$(go);  check "a pending status that fails: fails"              "$out" 'ci/legacy \(failure\)'
reset; runs 1 "$OWN,$(cr 'Workers Builds: web' completed '"skipped"'),$(cr lint completed '"neutral"' other)"; status 1 ''
out=$(go);  check "skipped and neutral: pass"                       "$out" '^rc=0$'
reset; runs 1 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"
out=$(go);  check "statuses unreadable: check runs alone decide"   "$out" 'Every other check passed'
check "... saying so"                                               "$out" "Could not read the commit's statuses"
reset; touch "$FAKE/down"
out=$(go);  check "GitHub unreadable throughout: fails at the timeout" "$out" 'did not finish'
check "... warning each time"                                       "$out" 'Could not read'

# The base commit tells whether another app checks this repository (APPEAR=100 > TIMEOUT: a wait would fail).
reset; base "$OWN"; runs 1 "$OWN"; status 1 ''
out=$(B=base APPEAR=100 go); check "base has none, head none: passes at once" "$out" 'not waiting for one'
check "... exit 0"                                                  "$out" '^rc=0$'
reset; base "$OWN"; runs 1 "$OWN,$(cr 'Workers Builds: web' in_progress)"; runs 2 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; status 1 ''
out=$(B=base APPEAR=100 go); check "base has none, head has one: still waits for it" "$out" 'Every other check passed'
reset; base "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; runs 1 "$OWN"; runs 2 "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; status 1 ''
out=$(B=base go); check "base has one, head's appears late: waits for it" "$out" 'Every other check passed'
reset; base "$OWN,$(cr 'Workers Builds: web' completed '"success"')"; runs 1 "$OWN"; status 1 ''
out=$(B=base APPEAR=100 go); check "base has one, head never gets it: times out" "$out" 'did not finish'
reset; touch "$FAKE/base-down"; runs 1 "$OWN"; status 1 ''
out=$(B=base go); check "base unreadable: waits as before"          "$out" 'after 2s: nothing else gates it'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
