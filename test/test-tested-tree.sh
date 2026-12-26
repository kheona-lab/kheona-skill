#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-tested-tree.sh: when a push reuses a green PR run of its tree, and
# every case where the gate must run in full, against a fake gh.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$HERE/.github/scripts/kskill-tested-tree.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <output> <grep -E pattern> [absent]
  if { [ "${4:-}" = absent ] && ! grep -qE "$3" <<<"$2"; } || { [ "${4:-}" != absent ] && grep -qE "$3" <<<"$2"; }; then
    pass=$((pass+1)); echo "ok   $1"
  else failn=$((failn+1)); echo "FAIL $1 (pattern $3${4:+, $4})"; printf '     %s\n' "${2//$'\n'/$'\n'     }"; fi
}
# A repository with one commit: its tree is what a push tested.
R="$T/repo"; mkdir -p "$R"; git -C "$R" init -q; echo a > "$R/a"; git -C "$R" add a
git -C "$R" -c user.name=t -c user.email=t@t commit -qm one; TREE=$(git -C "$R" rev-parse 'HEAD^{tree}')

mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
jqx=.; path=""; args=("$@")
for ((i = 1; i < ${#args[@]}; i++)); do case "${args[i]}" in --jq) jqx=${args[i+1]}; i=$((i+1)) ;; -*) ;; *) [ -n "$path" ] || path=${args[i]} ;; esac; done
[ -f "$FAKE/down" ] && { echo "gh: HTTP 502" >&2; exit 1; }
case "$path" in
  */actions/caches\?key=kskill-tested-tree-*) f=caches.json ;;
  */actions/runs/*/jobs*) id=${path#*/runs/}; f=jobs-${id%%/*}.json ;;
  */actions/runs/*) f=run-${path##*/}.json ;;
  */compare/*) f=compare.json ;;
  */git/commits/*) f=commit-${path##*/}.json ;;
  *) echo "fake gh: unexpected $*" >&2; exit 1 ;;
esac
[ -f "$FAKE/$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
jq -r "$jqx" "$FAKE/$f"
GH
chmod +x "$T/bin/gh"
FAKE="$T/fake"
reset() { rm -rf "$FAKE"; mkdir -p "$FAKE"; }
put() { printf '%s' "$2" > "$FAKE/$1"; }
entry() { put caches.json "{\"actions_caches\":[$1]}"; }
art() { echo "{\"key\":\"kskill-tested-tree-$TREE-$1${2:--1}\",\"ref\":\"refs/pull/7/merge\"}"; } # art <run id> [end of the key]
run() { # run <id> [path] [event] [repo]
  put "run-$1.json" "{\"event\":\"${3:-pull_request}\",\"path\":\"${2:-.github/workflows/kskill-pr.yml}\",\"head_repository\":{\"full_name\":\"${4:-o/r}\"},\"html_url\":\"https://run/$1\",\"pull_requests\":[{\"number\":7}]}"
}
jobs() { put "jobs-$1.json" "{\"jobs\":[$2]}"; }
job() { echo "{\"name\":\"$1\",\"status\":\"${2:-completed}\",\"conclusion\":${3:-\"success\"}}"; }
GREEN="$(job 'CI / Read the configuration'),$(job 'CI / Check, build and test'),$(job 'CI / Build the Docker image' completed '"skipped"'),$(job 'Merge if eligible' in_progress null)"
find_() { (cd "${DIR:-$R}" && : > "$T/out" && env PATH="$T/bin:$PATH" FAKE="$FAKE" GH_TOKEN=x GH_REPO=o/r EVENT_NAME=push \
  GITHUB_REF=refs/heads/main GITHUB_SHA="$(git -C "${DIR:-$R}" rev-parse HEAD)" DEFAULT_BRANCH=main GITHUB_OUTPUT="$T/out" \
  GITHUB_STEP_SUMMARY=/dev/null "$@" bash "$SCRIPT" find 2>&1; cat "$T/out"); }

out=$(cd "$R" && : > "$T/out" && RUNNER_TEMP="$T" GITHUB_RUN_ID=42 GITHUB_RUN_ATTEMPT=2 GITHUB_OUTPUT="$T/out" bash "$SCRIPT" record >/dev/null && cat "$T/out" "$T/kskill-tested-tree.txt")
check "record: the checked-out tree"                      "$out" "^tree=$TREE$"
check "record: the key names the tree and the run"         "$out" "^key=kskill-tested-tree-$TREE-42-2$"
check "record: a file naming it, to save"                 "$out" "^tree $TREE$"

reset; entry "$(art 11)"; run 11; jobs 11 "$GREEN"
out=$(find_)
check "a green PR run of this tree: reused"               "$out" '^reused=true$'
check "... naming the run and the PR"                     "$out" '^run=https://run/11$'
check "... the PR"                                        "$out" '^pr=7$'
check "... a merge job still running does not matter"     "$out" 'the rest of this gate is skipped'
check "a pull_request run never reuses"                   "$(find_ EVENT_NAME=pull_request)" '^reused=false$'
check "a dispatch never reuses"                           "$(find_ EVENT_NAME=workflow_dispatch)" '^reused=false$'
check "no default branch known: full"                     "$(find_ DEFAULT_BRANCH=)" '^reused=false$'
reset; entry ""
check "no entry for this tree: full"                      "$(find_)" 'no Kheona Skill · PR or Main run tested tree'
reset; entry "$(art 11 -x)"; run 11; jobs 11 "$GREEN"
check "an entry whose key names no run: full"                       "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11 .github/workflows/other.yml; jobs 11 "$GREEN"
check "an entry from another workflow: full"           "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11 .github/workflows/kskill-pr.yml pull_request someone/fork; jobs 11 "$GREEN"
check "a run from another repository: full"               "$(find_)" '^reused=false$'
# A push run of Main on the default branch is the same gate on the same tree.
main() { put "run-$1.json" "{\"event\":\"${2:-push}\",\"path\":\".github/workflows/kskill-main.yml\",\"head_branch\":\"${3:-main}\",\"head_repository\":{\"full_name\":\"${4:-o/r}\"},\"html_url\":\"https://run/$1\",\"pull_requests\":[]}"; }
MAIN="$(job 'call / Read the stack'),$(job 'call / CI / node / Check, build and test'),$(job 'call / Staging / Deploy to staging' completed '"failure"')"
reset; entry "$(art 11)"; main 11; jobs 11 "$MAIN"
out=$(find_)
check "a green Main run of this tree: reused"             "$out" '^reused=true$'
check "... said so, with no PR"                           "$out" 'Main run https://run/11 passed CI'
check "... a version tag on it too"                       "$(put compare.json '{"status":"identical"}'; find_ GITHUB_REF=refs/tags/v1.2.3)" '^reused=true$'
check "... never this very run"                           "$(find_ GITHUB_RUN_ID=11)" '^reused=false$'
jobs 11 "$(job 'call / Read the stack'),$(job 'call / CI / node / Check, build and test' completed '"failure"')"
check "a Main run whose CI failed: full"                  "$(find_)" '^reused=false$'
jobs 11 "$(job 'call / Read the stack'),$(job 'call / CI / node / Check, build and test' in_progress null)"
check "a Main run still testing: full"                    "$(find_)" '^reused=false$'
jobs 11 "$MAIN"; main 11 push feature
check "a Main run of another branch: full"                "$(find_)" '^reused=false$'
main 11 push main someone/fork
check "a Main run of another repository: full"            "$(find_)" '^reused=false$'
main 11 workflow_dispatch
check "a Main run no push started: full"                  "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11 .github/workflows/kskill-pr.yml push; jobs 11 "$GREEN"
check "a run that was not a pull_request: full"           "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'CI / Read the configuration'),$(job 'CI / Check, build and test' completed '"failure"')"
check "a CI job failed: full"                             "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'CI / Read the configuration'),$(job 'CI / Check, build and test' in_progress null)"
check "CI still running: full"                            "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'CI / Read the configuration' completed '"skipped"')"
check "CI all skipped (nothing ran): full"                "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'Merge if eligible')"
check "no CI job in the run: full"                        "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'CI / Check' completed '"cancelled"')"
check "a cancelled CI: full"                              "$(find_)" '^reused=false$'
reset; entry "$(art 11),$(art 12)"; run 11; jobs 11 "$(job 'CI / Check' completed '"failure"')"; run 12; jobs 12 "$GREEN"
check "a failed run and a green one: the green one"       "$(find_)" '^run=https://run/12$'
reset; entry "$(art 11)"; run 11; jobs 11 "$GREEN"; touch "$FAKE/down"
check "GitHub unreachable: full"                          "$(find_)" '^reused=false$'

# A caller's job is `call`: GitHub names the called jobs `call / CI / ...`. The lookup reads them as CI jobs.
CALLED="$(job 'call / Conventional title'),$(job 'call / CI / Read the stack'),$(job 'call / CI / flutter / Verify'),$(job 'call / CI / node' completed '"skipped"'),$(job 'call / Merge if eligible' in_progress null)"
reset; entry "$(art 11)"; run 11; jobs 11 "$CALLED"
check "a caller's call / CI / jobs, green: reused"        "$(find_)" '^reused=true$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'call / CI / Read the stack'),$(job 'call / CI / flutter / Verify' completed '"failure"')"
check "a caller's call / CI / job failed: full"           "$(find_)" '^reused=false$'
reset; entry "$(art 11)"; run 11; jobs 11 "$(job 'call / Conventional title'),$(job 'call / Merge if eligible')"
check "a caller's run with no CI job: full"               "$(find_)" '^reused=false$'

# A fork: its sync looks the tree up in the parent and records it; the push it makes reuses that record.
parent_() { (cd "$R" && : > "$T/out" && env PATH="$T/bin:$PATH" FAKE="$FAKE" GH_TOKEN=x GH_REPO=o/r RUNNER_TEMP="$T" GITHUB_OUTPUT="$T/out" \
  GITHUB_STEP_SUMMARY=/dev/null bash "$SCRIPT" parent "${1:-HEAD}" 2>&1; cat "$T/out"); }
reset; entry "$(art 11)"; run 11; jobs 11 "$CALLED"
out=$(parent_)
check "parent: a green PR run there: reused"              "$out" '^reused=true$'
check "... with the tree to save"                         "$out" "^tree=$TREE$"
check "... and its file"                                  "$out" '^file=.*kskill-tested-tree.txt$'
jobs 11 "$(job 'call / CI / Check' completed '"failure"')"; out=$(parent_)
check "parent: its CI failed: not reused"                 "$out" '^reused=false$'
check "... no tree to save"                             "$out" '^tree=' absent
check "parent: an unknown ref: not reused"                "$(parent_ refs/remotes/upstream/none)" '^reused=false$'
reset; entry ""
check "parent: tree never tested there: not reused"       "$(parent_)" '^reused=false$'
SYNC="$(job 'call / Read the stack' completed '"skipped"'),$(job 'call / sync-upstream / Merge the parent into the sync branch' in_progress null)"
sync() { put run-11.json "{\"event\":\"${1:-repository_dispatch}\",\"path\":\".github/workflows/kskill-inbox.yml\",\"head_branch\":\"${2:-main}\",\"head_repository\":{\"full_name\":\"${3:-o/r}\"},\"html_url\":\"https://run/11\",\"pull_requests\":[]}"; }
reset; entry "$(art 11)"; sync; jobs 11 "$SYNC"
check "the fork's push, recorded by its sync: reused"     "$(find_)" '^reused=true$'
check "... never for a version tag"                       "$(put compare.json '{"status":"identical"}'; find_ GITHUB_REF=refs/tags/v1.2.3)" '^reused=false$'
check "... never for a pull request"                      "$(find_ EVENT_NAME=pull_request)" '^reused=false$'
sync workflow_dispatch feature
check "a sync run from another branch: full"              "$(find_)" '^reused=false$'
sync repository_dispatch main someone/else
check "a sync run of another repository: full"            "$(find_)" '^reused=false$'
sync pull_request
check "an inbox run of another event: full"               "$(find_)" '^reused=false$'
sync; jobs 11 "$(job 'call / Bump lib'),$(job 'call / Merge the parent into the sync branch' completed '"skipped"')"
check "an inbox run that synced nothing: full"            "$(find_)" '^reused=false$'

# A version tag: its tree, when the tagged commit is on the default branch.
reset; entry "$(art 11)"; run 11; jobs 11 "$CALLED"; put compare.json '{"status":"behind"}'
check "a version tag on main, tree tested: reused"        "$(find_ GITHUB_REF=refs/tags/v1.2.3)" '^reused=true$'
put compare.json '{"status":"identical"}'
check "... the tag at main's tip too"                     "$(find_ GITHUB_REF=refs/tags/v1.2.3)" '^reused=true$'
put compare.json '{"status":"diverged"}'
check "a version tag off main: full"                      "$(find_ GITHUB_REF=refs/tags/v1.2.3)" 'not on main'
rm "$FAKE/compare.json"
check "a version tag, its place unreadable: full"         "$(find_ GITHUB_REF=refs/tags/v1.2.3)" '^reused=false$'
check "another tag (not a version): full"                 "$(find_ GITHUB_REF=refs/tags/nightly)" '^reused=false$'
check "another branch: full"                              "$(find_ GITHUB_REF=refs/heads/feature)" '^reused=false$'

# release-please's release PR: the checkout is the PR merged into its base; version-only files reuse the base's tree.
M="$T/merge"; git clone -q "$R" "$M"; BASE=$(git -C "$M" rev-parse HEAD); BASETREE=$TREE
git -C "$M" checkout -q -b release-please--branches--main
printf 'name: app\nversion: 1.0.0+1\n' > "$M/pubspec.yaml"; git -C "$M" add pubspec.yaml
git -C "$M" -c user.name=t -c user.email=t@t commit -qm release; PRHEAD=$(git -C "$M" rev-parse HEAD)
git -C "$M" checkout -q --detach "$BASE"; git -C "$M" -c user.name=t -c user.email=t@t merge -q --no-ff -m merge "$PRHEAD"
patch() { printf '%s' "$1" | jq -Rs .; }
VERSIONS="{\"files\":[{\"filename\":\"CHANGELOG.md\",\"patch\":\"+## 1.0.1\"},{\"filename\":\".release-please-manifest.json\",\"patch\":$(patch $'-  ".": "1.0.0"\n+  ".": "1.0.1"')},{\"filename\":\"pubspec.yaml\",\"patch\":$(patch $'@@ -1,2 +1,2 @@\n name: app\n-version: 1.0.0+1\n+version: 1.0.1+2')},{\"filename\":\"package-lock.json\",\"patch\":$(patch $'-  "version": "1.0.0",\n+  "version": "1.0.1",')}]}"
pr() { DIR="$M" find_ EVENT_NAME=pull_request GITHUB_REF=refs/pull/9/merge BASE="$BASE" HEAD_REF=release-please--branches--main "$@"; }
reset; entry "$(art 11)"; run 11; jobs 11 "$CALLED"; put compare.json "$VERSIONS"; put "commit-$BASE.json" "{\"tree\":{\"sha\":\"$BASETREE\"}}"
out=$(pr)
check "a version-only release PR: its base's run reused"  "$out" '^reused=true$'
check "... saying it reused the base's tree"              "$out" "base's tree .*$BASETREE"
check "a PR from another branch: full"                    "$(pr HEAD_REF=feat/x)" '^reused=false$'
check "a release PR, base not the merge's parent: full"   "$(pr BASE=0000000000000000000000000000000000000000)" 'not the PR merged'
put compare.json "{\"files\":[{\"filename\":\"pubspec.yaml\",\"patch\":$(patch $'-version: 1.0.0\n+version: 1.0.1\n+  http: ^1.0.0')}]}"
check "a release PR that changes more than versions: full" "$(pr)" 'more than release notes'
put compare.json '{"files":[{"filename":"lib/main.dart","patch":"+void main() {}"}]}'
check "a release PR touching code: full"                  "$(pr)" '^reused=false$'
put compare.json '{"files":[]}'
check "a release PR listing no file: full"                "$(pr)" '^reused=false$'
put compare.json "$VERSIONS"; entry ""
check "a release PR whose base was never tested: full"    "$(pr)" '^reused=false$'
reset; put compare.json "$VERSIONS"; entry "$(art 11)"; run 11; jobs 11 "$CALLED"
check "a release PR, base tree unreadable: full"          "$(pr)" '^reused=false$'

# A documentation PR: Markdown nothing reads, merged into its base, stands on the base's run.
docs() { pr HEAD_REF=docs/x "$@"; }
reset; entry "$(art 11)"; run 11; jobs 11 "$CALLED"; put "commit-$BASE.json" "{\"tree\":{\"sha\":\"$BASETREE\"}}"
put compare.json '{"files":[{"filename":"README.md","patch":"+x"},{"filename":"docs/guide.md","patch":"+x"}]}'
out=$(docs)
check "a documentation PR: its base's run reused"         "$out" '^reused=true$'
check "... marked, so its own checks still run"           "$out" '^docs=true$'
check "... saying so"                                     "$out" 'only the checks that read documentation run'
main 11; jobs 11 "$MAIN"
check "... its base tested by Main alone: reused"         "$(docs)" '^docs=true$'
check "... its base not the merge's parent: full"         "$(docs BASE=0000000000000000000000000000000000000000)" 'not the PR merged'
put compare.json '{"files":[{"filename":"README.md"},{"filename":"lib/main.dart"}]}'
out=$(docs)
check "a PR touching code too: full"                      "$out" 'lib/main.dart is not documentation'
check "... not marked"                                    "$out" '^docs=' absent
put compare.json '{"files":[{"filename":"README.md"}]}'; entry ""
check "a documentation PR whose base was never tested: full" "$(docs)" '^docs=|^reused=true' absent
rm "$FAKE/compare.json"
check "a documentation PR, its files unreadable: full"    "$(docs)" 'files are unreadable'

# kskill-pr-files.sh: the classification on its own.
FILES="$HERE/.github/scripts/kskill-pr-files.sh"
out=$(bash "$FILES" <<<"$VERSIONS")
check "pr-files: CHANGELOG.md is notes"                   "$out" $'^notes\tCHANGELOG.md$'
check "pr-files: the manifest is notes"                   "$out" $'^notes\t.release-please-manifest.json$'
check "pr-files: a version: line is version"              "$out" $'^version\tpubspec.yaml$'
check "pr-files: a \"version\": line is version"          "$out" $'^version\tpackage-lock.json$'
out=$(bash "$FILES" <<<'{"files":[{"filename":"pubspec.yaml","patch":"-version: 1.0.0\n+version: 1.0.1\n-  http: ^0.1\n+  http: ^0.2"},{"filename":"ios/Podfile.lock"},{"filename":"package.json","patch":"-    \"versionist\": \"1\"\n+    \"versionist\": \"2\""},{"filename":"docs/CHANGELOG.md","patch":"+x"}]}')
check "pr-files: a dependency change is code"             "$out" $'^code\tpubspec.yaml$'
check "pr-files: no patch shown is code"                  "$out" $'^code\tios/Podfile.lock$'
check "pr-files: a key that only starts with version is code" "$out" $'^code\tpackage.json$'
check "pr-files: a CHANGELOG.md in a folder is notes"     "$out" $'^notes\tdocs/CHANGELOG.md$'
out=$(jq -n '{files: [range(300) | {filename: "f\(.)", patch: "+x"}]}' | bash "$FILES")
check "pr-files: 300 files or more is MANY"               "$out" '^MANY$'

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
