#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline test of scripts/kskill-renovate-plan.sh: GitHub's API is a stub `curl` on PATH. The configuration it writes
# Offline test of .github/scripts/kskill-update-check.sh: a follower's kheona-skill update is checked by rule, and
# anything unexpected goes back to Claude's review. A real repository, the callers written by this checkout's generator.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
pass=0; failn=0
check() { if grep -qE "$3" <<<"$2"; then pass=$((pass+1)); echo "ok   $1"; else failn=$((failn+1)); echo "FAIL $1 (pattern $3)"; printf '     %s\n' "$2"; fi; }
A=0123456789abcdef0123456789abcdef01234567; B=89abcdef0123456789abcdef0123456789abcdef
mkdir -p "$T/bin" "$T/r"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "pr view 7 --json body --jq .body") printf '%b\n' "$BODY" ;;
  "api repos/owner/kheona-skill/commits/tags/v2.1.0 --jq .sha") echo "$TAG" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/gh"; cd "$T/r" || exit 1
git init -q -b main .; git config user.name t; git config user.email t@example.com; git config commit.gpgsign false; git config core.hooksPath /dev/null
write() { node "$HERE/scripts/kskill-callers.mjs" write --self owner/kheona-skill --sha "$1" --version "$2" > /dev/null; }
npm() { # npm <version> <commit>: the manifest and lockfile as npm writes them; a library folder keeps its own reference
  printf '{\n  "devDependencies": {\n    "kheona-skill": "github:owner/kheona-skill#%s"\n  }\n}\n' "$1" > package.json
  printf '{\n  "packages": {\n    "": {\n      "devDependencies": {\n        "kheona-skill": "github:owner/kheona-skill#%s"\n      }\n    },\n    "lib": {\n      "devDependencies": {\n        "kheona-skill": "github:owner/kheona-skill#v2.0.0"\n      }\n    },\n    "node_modules/kheona-skill": {\n      "resolved": "git+ssh://git@github.com/owner/kheona-skill.git#%s",\n      "dev": true\n    }\n  }\n}\n' "$1" "$2" > package-lock.json
}
echo '{"extends": ["github>owner/kheona-skill//renovate/default#v2.0.0"]}' > renovate.json
echo '{"role": "project"}' > .kheona.json; echo code > index.js; npm v2.0.0 $A; write $A v2.0.0
git add -A; git commit -qm base
pr() { git checkout -q -B pr "${1:-main}"; npm v2.1.0 $B; write $B v2.1.0; } # Renovate's PR, before its commit
run() { # run [VAR=value...]: commits, runs the check, prints what it says and writes
  git add -A; git commit -qm pr --allow-empty; git checkout -q main; : > "$T/out"
  env PATH="$T/bin:$PATH" GH_TOKEN=t GH_REPO=owner/repo NUMBER=7 KSKILL_REPO=owner/kheona-skill RUNNING=$B TAG=$B \
    BODY='| Package |\n\nCanary: v2.1.0 passed the full gate.\r\n' GITHUB_OUTPUT="$T/out" GITHUB_STEP_SUMMARY=/dev/null "$@" \
    bash "$HERE/.github/scripts/kskill-update-check.sh" main pr 2>&1; echo "rc=$? result=$(sed -n 's/^result=//p' "$T/out")"
}
pr; out=$(run); check "Renovate's PR: checked by rule"        "$out" '^rc=0 result=\{"verdict":"ok","findings":\[\]\}$'
check "... the version, for the comment"                       "$(cat "$T/out")" '^version=v2\.1\.0$'
check "... the clone's own index is untouched"                 "clean:$(git status --porcelain)" '^clean:$'
echo moved > other.txt; git add -A; git commit -qm "main moved on"
pr main~1; check "a base that moved on since: compared from the common commit" "$(run)" '"verdict":"ok"'
refuse() { # refuse <name> <reason> [VAR=value...]
  local o; o=$(run "${@:3}"); check "$1" "$o" "Claude reviews: .*$2"; check "... no verdict" "$o" '^rc=0 result=$'
}
pr; refuse "no canary note (none configured, or a ticked update)" 'no canary merged' BODY=text
pr; refuse "the canary merged another version"  'the canary merged v2\.0\.9' 'BODY=Canary: v2.0.9 passed'
pr; refuse "the pinned commit is not the tag's" "is commit $A" TAG=$A
pr; refuse "the tag cannot be read"             'is commit unknown' TAG=
pr; refuse "another version runs this workflow" "runs from $A" RUNNING=$A
pr; refuse "another repository's callers"       'another repository' KSKILL_REPO=owner/other
pr; echo changed > index.js; refuse "a source file changed" '\(index\.js\)'
pr; echo new > added.txt; refuse "a file added"  '\(added\.txt\)'
pr; mv .kheona.json "$T/k"; refuse "a file removed" 'differs from what'
pr; echo '# x' >> .github/workflows/kskill-pr.yml; refuse "an edited caller" 'kskill-pr\.yml'
pr; echo 'on: push' > .github/workflows/own.yml; refuse "a workflow added" 'own\.yml'
pr; chmod +x index.js; refuse "a file mode changed" '\(index\.js\)'
pr; sed -i.bak 's/"dev": true/"dev": false/' package-lock.json; mv package-lock.json.bak "$T/"; refuse "another lockfile line" '\(package-lock\.json\)'
pr; run > /dev/null; git checkout -q -B main pr
git checkout -q -B pr main; npm v2.0.0 $A; write $A v2.0.0
refuse "a downgrade" 'v2\.0\.0 is not newer than v2\.1\.0' 'BODY=Canary: v2.0.0 passed' RUNNING=$A
echo "$pass passed, $failn failed"; [ $failn -eq 0 ]
