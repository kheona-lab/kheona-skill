#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# .github/scripts/kskill-lib-package.sh, offline (a fake gh and npm): a library package.json names by its commit is
# found in every GitHub form and moved to a release's commit, package.json's formatting kept, the token in no file and
# out of every argument. Also the inbox's wiring.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); S="$HERE/.github/scripts/kskill-lib-package.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
old=1111111111111111111111111111111111111111; new=2222222222222222222222222222222222222222

for spec in "github:org/lib#$old" "org/lib#$old" "Org/Lib" "git+ssh://git@github.com/org/lib.git#$old" "git+https://github.com/org/lib.git#$old"; do
  jq -n --arg s "$spec" '{devDependencies: {l: $s}}' > "$T/p.json"
  check "uses: ${spec%%#*}" "$(bash "$S" uses org/lib "$T/p.json"; echo $?)" '^0$'
done
for spec in "^1.0.0" "github:org/library#$old" "github:other/lib#$old" "file:submodules/lib" "npm:lib@1"; do
  jq -n --arg s "$spec" '{dependencies: {l: $s}}' > "$T/p.json"
  check "not a use: ${spec%%#*}" "$(bash "$S" uses org/lib "$T/p.json"; echo $?)" '^1$'
done
check "no package.json: not a use" "$(bash "$S" uses org/lib "$T/none.json"; echo $?)" '^1$'

mkdir -p "$T/bin" "$T/app"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$2" in repos/org/lib/commits/lib-v1.3.0 | repos/org/lib/commits/lib-v2.0.0) echo "$NEW_SHA" ;; *) exit 1 ;; esac
GH
cat > "$T/bin/npm" <<'NPM'
#!/usr/bin/env bash
echo "npm $* token=${PACKAGES_TOKEN:-none} rewrite=${GIT_CONFIG_KEY_1:-none}" >> "$LOG"
[ -z "${NPM_BROKEN:-}" ] || exit 0
sha=$(jq -r '.dependencies["@org/lib"] | split("#")[1]' package.json)
jq --arg s "$sha" '.packages["node_modules/@org/lib"] = {version: "9.9.9", resolved: "git+ssh://git@github.com/org/lib.git#\($s)"}' package-lock.json > l && mv l package-lock.json
NPM
chmod +x "$T/bin/gh" "$T/bin/npm"
app() {
  printf '{\n    "name": "app",\n    "dependencies": { "@org/lib": "github:org/lib#%s", "z": "1.0.0" }\n}\n' "$1" > "$T/app/package.json"
  jq -n --arg s "$1" '{packages: {"node_modules/@org/lib": {version: "1.2.0", resolved: "git+ssh://git@github.com/org/lib.git#\($s)"}}}' > "$T/app/package-lock.json"
  : > "$T/out"; : > "$T/log"
}
run() { (cd "$T/app" && env PATH="$T/bin:$PATH" NEW_SHA=$new LOG="$T/log" LIB_REPO="${LIB:-org/lib}" TAG="$1" PACKAGES_TOKEN=ghs_secret0123 \
  NPM_BROKEN="${NPM_BROKEN:-}" GITHUB_OUTPUT="$T/out" GITHUB_STEP_SUMMARY=/dev/null bash "$S" move 2>&1); }

app $old; out=$(run lib-v1.3.0); rc=$?
check "moved: exit 0"                        "$rc:$out" '^0:'
check "package.json: the commit alone changed, formatting kept" "$(cat "$T/app/package.json")" "^\{
    \"name\": \"app\",
    \"dependencies\": \{ \"@org/lib\": \"github:org/lib#$new\", \"z\": \"1.0.0\" \}
\}$"
check "the lockfile followed"                "$(cat "$T/app/package-lock.json")" "#$new"
check "name, tag, from, same major"          "$(tr '\n' ' ' < "$T/out")" 'name=@org/lib tag=lib-v1\.3\.0 from=1\.2\.0 same_major=true current=false'
check "no install script runs"               "$(cat "$T/log")" 'npm install --package-lock-only --ignore-scripts'
check "npm is given git's rewrite, not the token variable" "$(cat "$T/log")" 'token=none rewrite=url\.https://x-access-token:ghs_secret0123@github\.com/\.insteadOf'
check "the token is in no file of the project" "$(grep -rl ghs_secret0123 "$T/app" | wc -l | tr -d ' ')" '^0$'
app $old; run lib-v2.0.0 > /dev/null
check "a new major: not same_major"          "$(grep '^same_major=' "$T/out")" '^same_major=false$'
app $new; run lib-v1.3.0 > /dev/null
check "already there: current, npm not run"  "$(grep '^current=' "$T/out"):$(wc -l < "$T/log" | tr -d ' ')" '^current=true:0$'
app $old; out=$(run main);         check "not a release tag: refused"  "$?:$out" '^1:.*Unexpected release tag'
app $old; out=$(run lib-v9.9.9);   check "a tag the library lacks: refused" "$?:$out" '^1:.*no tag lib-v9\.9\.9'
app $old; out=$(LIB=org/x run lib-v1.3.0); check "another library: refused" "$?:$out" '^1:.*No dependency of package\.json is org/x'
app $old; out=$(NPM_BROKEN=1 run lib-v1.3.0); check "a lockfile that did not follow: refused" "$?:$out" '^1:.*does not hold @org/lib'

W=$HERE/.github/workflows/kskill-inbox-bump-lib.yml
job=$(awk '/^  bump-lib-package:$/ { f = 1; print; next } f && /^  [a-z-]+:$/ { exit } f' "$W")
check "inbox: the job runs this script"      "$job" 'kskill-lib-package\.sh" move'
check "... only when the plan says package, never in a fork" "$job" "outputs.package == 'true' && \(!github.event.repository.fork\)"
check "... merged by CI only on the same major" "$job" 'if \[ "\$SAME_MAJOR" = "true" \]; then.*--add-label automerge'

echo "lib-package: $pass passed, $failed failed"
[ "$failed" = 0 ]
