#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# kskill-small-release.sh (may a release merge itself?) and kskill-title.sh (a fix that ships nothing), with a fake gh.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failed=0
check() { if grep -qE -- "$3" <<<"$2"; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
absent() { if grep -qE -- "$3" <<<"$2"; then failed=$((failed+1)); echo "FAIL $1 (got: $2)"; else pass=$((pass+1)); echo "ok   $1"; fi; }
mkdir -p "$T/bin" "$T/f"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$F/log"
case "$*" in
  *commits/HEAD*) if [ -s "$F/heads" ]; then head -1 "$F/heads"; sed -i.b 1d "$F/heads"; else cat "$F/head"; fi ;;
  *kskill-main.yml*) if [ -s "$F/mains" ]; then head -1 "$F/mains"; sed -i.b 1d "$F/mains"; else cat "$F/main"; fi ;;
  *kskill-pr.yml*) cat "$F/pr" ;;
  *"-X PATCH"*) ;;
  */files*) cat "$F/files" ;;
  */pulls/*) cat "$F/title" ;;
  *) exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"; export F="$T/f" PATH="$T/bin:$PATH" GH_REPO=o/r NUMBER=7
export GIT_CONFIG_GLOBAL="$T/gc" GIT_CONFIG_SYSTEM=/dev/null; git config --global user.name t; git config --global user.email t@example.com
R="$T/r"; git init -q -b main "$R"; cd "$R" || exit 1
echo '{"workflows":{"cd":{"prod":{"namespace":"p"}},"releasePlease":{"merge":"small"}}}' > .kheona.json; echo '{}' > package.json
git add -A; git commit -qm 'chore: init'; git tag v1.0.0; echo a > a.ts; git add -A; git commit -qm 'fix: a (#1)'; SHA=$(git rev-parse HEAD)
reset() { echo "$SHA" > "$F/head"; echo 'completed success' > "$F/main"; echo 'completed success' > "$F/pr"; rm -f "$F/heads" "$F/mains"; : > "$F/log"; }
ask() { : > "$T/out"; KSKILL_MAIN=$SHA KSKILL_SMALL_INTERVAL=0 KSKILL_SMALL_WAIT=${WAIT:-600} GITHUB_OUTPUT="$T/out" bash "$HERE/.github/scripts/kskill-small-release.sh" 5 bbb 2>&1; cat "$T/out"; }
reset; out=$(ask); check "small, both passed: merges" "$out" '^number=5$'; check "... that head" "$out" '^sha=bbb$'
reset; echo 'in_progress null' > "$F/mains"; check "Main ending: waited for" "$(ask)" '^number=5$'
reset; echo 'completed failure' > "$F/main"; out=$(ask); check "Main failed: not merged" "$out" 'did not pass'; absent "... no number" "$out" '^number='
reset; echo 'completed failure' > "$F/pr"; absent "its own checks failed: not merged" "$(ask)" '^number='
reset; echo 'null null' > "$F/pr"; absent "its own checks never ran: not merged" "$(WAIT=0 ask)" '^number='
reset; echo ccc > "$F/head"; absent "main moved: not merged" "$(ask)" '^number='
reset; printf '%s\nccc\n' "$SHA" > "$F/heads"; absent "main moved while waiting: not merged" "$(ask)" '^number='
echo b > b.ts; git add -A; git commit -qm 'feat: b (#2)'; SHA=$(git rev-parse HEAD); reset; out=$(ask)
check "a feature: waits for a person, saying why" "$out" '#2 \(feat\)'; absent "... not merged" "$out" '^number='

title() { echo "$1" > "$F/title"; printf '%s\n' "${@:2}" > "$F/files"; : > "$F/log"; bash "$HERE/.github/scripts/kskill-title.sh" > /dev/null 2>&1; grep -o 'title=.*' "$F/log"; }
check "a fix of tests alone: test:" "$(title 'fix(tests): flaky' tests/a.ts stryker.config.mjs)" 'title=test\(tests\): flaky'
check "docs alone: docs:" "$(title 'fix: typo' README.md docs/a.md)" 'title=docs: typo'
check "tooling alone: chore:" "$(title 'fix(mutation): scope' stryker.config.mjs)" 'title=chore\(mutation\): scope'
absent "code too: left" "$(title 'fix: x' src/a.ts tests/a.ts)" 'title='
absent "breaking: left" "$(title 'fix!: x' tests/a.ts)" 'title='
absent "a dependency update: left" "$(title 'fix(deps): x' tests/a.ts)" 'title='
absent "a chore: left" "$(title 'chore: x' tests/a.ts)" 'title='
echo "$pass passed, $failed failed"; [ "$failed" = 0 ]
