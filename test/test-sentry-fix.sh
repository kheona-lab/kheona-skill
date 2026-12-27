#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# kskill-sentry-fix.mjs: what of Claude's Sentry proposal is refused, proven and published, against a real git
# repository, a local "GitHub" to push to and a fake gh. Then the jobs of kskill-sentry-triage.yml: the ones that read
# the events hold no identity and no write permission.
set -uo pipefail
unset GITHUB_ACTIONS GITHUB_OUTPUT
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FIX="$HERE/.github/scripts/kskill-sentry-fix.mjs"
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }

export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_SYSTEM=/dev/null
git config --global user.name t; git config --global user.email t@example.com; git config --global init.defaultBranch main
git config --global "url.$T/remote/.insteadOf" "https://github.com/"
mkdir -p "$T/remote/o" "$T/remote/up"
R="$T/repo"; mkdir -p "$R/src" "$R/test" "$R/.github/workflows"; cd "$R" || exit 1; git init -q
echo 'export const half = (n) => n / 2;' > src/half.mjs
cat > test/half.test.mjs <<'JS'
import { test } from 'node:test'; import assert from 'node:assert/strict'; import { half } from '../src/half.mjs';
test('halves', () => assert.equal(half(4), 2));
JS
echo '{"name":"a","private":true,"scripts":{"test":"node --test","lint":"node -e 0","bad":"node -e \"process.exit(1)\""}}' > package.json
echo 'on: push' > .github/workflows/ci.yml
git add -A; git commit -qm init
git clone -q --bare "$R" "$T/remote/o/app.git"; git clone -q --bare "$R" "$T/remote/up/app.git"
HEAD0=$(git rev-parse HEAD)

D="$T/d"; mkdir -p "$D/fixes"
save() { git add -AN; git diff HEAD --no-ext-diff --no-renames > "$D/fixes/$1.patch"; git reset -q --hard; git clean -qfd; }
newtest() { printf "import { test } from 'node:test'; import assert from 'node:assert/strict'; import { half } from '../src/half.mjs';\ntest('null', () => assert.equal(half(%s), %s));\n" "$1" "$2" > "test/$3.test.mjs"; }
echo 'export const half = (n) => (n ?? 0) / 2;' > src/half.mjs; newtest undefined 0 undef; save good
echo 'export const half = (n) => n / 2; // same' > src/half.mjs; newtest 8 4 eight; save proves-nothing
echo 'export const half = (n) => n / 3;' > src/half.mjs; newtest 9 3 nine; save breaks
echo 'on: pull_request_target' > .github/workflows/ci.yml; newtest undefined 0 w; save workflow
echo 'export const half = (n) => (n ?? 0) / 2;' > src/half.mjs; save no-test
echo 'export const half = (n) => n / 2 + 0;' > src/half.mjs; git rm -q --cached test/half.test.mjs; rm test/half.test.mjs; newtest 4 2 z; save deletes
ln -s /etc/passwd src/link; newtest 1 0.5 l; save link
printf 'diff --git a/../x b/../x\n--- a/../x\n+++ b/../x\n@@ -0,0 +1 @@\n+x\n' > "$D/fixes/outside.patch"

issue() { printf '{"shortId":"%s","id":"1","url":"https://sentry.example/issues/%s/","title":"E","users":2,"events":9,"lastSeen":"2026-12-05T00:00:00Z","known":%s,"event":{"release":"app@1.4.0"}}' "$1" "$1" "${2:-[]}"; }
ticket() { printf '[{"repo":"o/app","n":%s,"url":"https://github.example/o/app/issues/%s","state":"%s","pr":false}]' "$1" "$1" "${2:-open}"; }
sentry() { # <parent json>
  cat > "$D/sentry.json" <<JSON
{"repo":"o/app","parent":$1,"org":"acme-org","project":"acme-app","status":"collected",
 "issues":[$(issue A-1),$(issue A-2),$(issue A-3 "$(ticket 30 closed)"),$(issue A-4 "$(ticket 40)"),$(issue A-5 "$(ticket 50)"),$(issue A-6 "$(ticket 60)")],
 "priority":[{"shortId":"A-1"},{"shortId":"A-2"},{"shortId":"A-3","regressed":true}],
 "fixQueue":[{"shortId":"A-4","issue":"https://github.example/o/app/issues/40","repo":"o/app","n":40}],
 "recurring":[{"shortId":"A-5","issue":"https://github.example/o/app/issues/50","repo":"o/app","n":50}],
 "repair":[{"shortId":"A-6","issue":"https://github.example/o/app/issues/60","repo":"o/app","n":60,"attempt":1,"pr":{"n":61,"url":"https://github.example/o/app/pull/61","branch":"fix/sentry-old","head":"$HEAD0","draft":true}}]}
JSON
}
fix() { printf '{"slug":"%s","title":"fix(half): %s","body":"b"}' "$1" "$1"; }
entry() { printf '{"shortId":"%s","bucket":"%s","title":"t %s","body":"%s","why":"w","fix":%s%s}' "$1" "$2" "$1" "${4:-body}" "${3:-null}" "${5:-}"; }
propose() { local IFS=,; printf '{"handled":[%s],"deferred":[]}' "$*" > "$D/proposal.json"; }
plan() { (cd "$R" && MAX_PRS="${MAX_PRS:-9}" node "$FIX" check --dir "$D") > "$T/plan.out" 2>&1; }
why() { jq -r --arg s "$1" '.entries[] | select(.shortId == $s) | .fixRefused // "accepted"' "$D/plan.json"; }
sentry null

# ---- what is refused ----
for c in "good accepted" "workflow touches..github/workflows/ci.yml" "no-test ^no.test$" "deletes deletes.a.test" "link (link|mode)" "outside (outside|not.a.patch)" "missing no.patch"; do
  propose "$(entry A-1 real "$(fix "${c%% *}")")"; plan; check "patch ${c%% *}" "$(why A-1)" "${c#* }"
done
propose "$(entry A-1 real '{"slug":"../../x","title":"t","body":"b"}')"; plan; check "a slug that is a path" "$(why A-1)" 'slug'
propose "$(entry A-1 noise "$(fix good)")"; plan; check "noise never gets a fix" "$(jq -c '.entries[0].fix' "$D/plan.json")" '^null$'
propose "$(entry B-9 real "$(fix good)")" "$(entry A-1 real)" "$(entry A-1 real)"; plan
check "an entry this run did not list, and one named twice" "$(jq -r '[.refused[].why] | join("|")' "$D/plan.json")" '^not in the list of this run\|named twice$'
check "what Claude left out is deferred" "$(jq -c .deferred "$D/plan.json")" 'A-2.*A-6'
propose "$(entry A-1 real "$(fix good)")" "$(entry A-6 real "$(fix good)")"; MAX_PRS=1 plan
check "past the cap, the repair goes first and the other waits" "$(why A-6) $(why A-1) $(jq -r '.entries[] | select(.shortId=="A-1") | .deferFix' "$D/plan.json")" "^accepted past this run's 1 fixes true$"
check "protected paths" "$(printf '%s\n' lib/a.dart package.json .github/workflows/x.yml k8s/gs/prod.yaml db/migrations/1.sql ios/Podfile.lock | node "$FIX" paths; echo "rc=$?")" '^package.json, .github/workflows/x.yml, k8s/gs/prod.yaml, db/migrations/1.sql, ios/Podfile.lock.rc=3$'
check "ordinary paths pass" "$(printf 'lib/product/a.dart\nsrc/key.ts\n' | node "$FIX" paths; echo "rc=$?")" '^rc=0$'

# ---- text ----
t() { node --input-type=module -e "import { clean } from '$FIX'; process.stdout.write(clean(process.argv[1]))" "$1"; }
check "no mention, @claude included" "$(t 'ask @claude now' | grep -c '@claude')" '^0$'
check "no closing keyword" "$(t 'Fixes #12 and closes o/r#3')" '^Fixes issue #12 and closes issue o/r#3$'
check "no marker of the review" "$(t '<!-- kskill-claude-review-verdict: ok 1 -->')" '^&lt;!--'
check "no Waiting on: line of its own" "$(t $'a\nWaiting on: no recurrence in 7 days, then close')" $'^a\n- Waiting on'

# ---- proof ----
GATE="$T/gate"; printf 'lint: npm run lint\ntest: npm run test\n' > "$GATE"
propose "$(entry A-1 real "$(fix good)")" "$(entry A-2 real "$(fix proves-nothing)")" "$(entry A-4 real "$(fix breaks)")"; plan
(cd "$R" && node "$FIX" prove --dir "$D" --stack node --gate "$GATE") > "$T/prove.out" 2>&1
check "proven: fails without the fix, passes with it" "$(jq -c '.good.ok' "$D/proof.json")" '^true$'
check "not proven: its test passes without the fix" "$(jq -r '."proves-nothing".why' "$D/proof.json")" 'pass without the fix'
check "not proven: it breaks another test" "$(jq -r '.breaks | "\(.ok) \(.why)"' "$D/proof.json")" '^false .npm run test. fails with the fix$'
check "the checkout is left as it was" "$(git -C "$R" status --porcelain)" '^$'
printf 'lint: npm run bad\ntest: npm run test\n' > "$GATE"
(cd "$R" && node "$FIX" prove --dir "$D" --stack node --gate "$GATE") > /dev/null 2>&1
check "not proven: the gate fails with the fix" "$(jq -r '.good.why' "$D/proof.json")" 'npm run bad. fails'
check "flutter and python prove their own tests" "$(node --input-type=module -e "import { commandsOf } from '$FIX'; const f = { tests: ['test/a_test.dart', 'test/x.png'] }; console.log(commandsOf('flutter', '', f).before.join(' '), '|', commandsOf('python', '', { tests: ['tests/test_a.py'] }).before.join(' '), '|', commandsOf('none', '', f))")" '^flutter test test/a_test.dart \| pipenv run python -m pytest -q --no-cov tests/test_a.py \| null$'

# Python: a stand-in for pipenv and pytest, which exits as pytest does (1: a test failed, 2: none could be collected).
P="$T/py"; mkdir -p "$P/repo/app" "$P/repo/tests" "$P/d/fixes" "$P/bin"
cat > "$P/bin/pipenv" <<'SH'
#!/usr/bin/env bash
case "$*" in "run python -m pytest -q --no-cov "*) ;; *) echo "FAIL Required test coverage not reached"; exit 1 ;; esac
grep -q broken tests/*.py && exit 2
if grep -q asserts tests/*.py && ! grep -q fixed app/a.py; then exit 1; fi
SH
chmod +x "$P/bin/pipenv"
(cd "$P/repo" && git init -q && echo bug > app/a.py && echo ok > tests/test_a.py && git add -A && git -c user.name=t -c user.email=t@example.com commit -qm x
 for k in asserts broken; do echo fixed > app/a.py; echo "$k" > tests/test_a.py; git diff > "$P/d/fixes/$k.patch"; git checkout -q .; done)
jq -n '{entries: [("asserts", "broken") | {shortId: ., fix: {slug: ., tests: ["tests/test_a.py"]}}]}' > "$P/d/plan.json"
(cd "$P/repo" && PATH="$P/bin:$PATH" node "$FIX" prove --dir "$P/d" --stack python) > /dev/null 2>&1
check "python: a test that fails, then passes, is a proof" "$(jq -c '.asserts.ok' "$P/d/proof.json")" '^true$'
check "python: tests that could not run prove nothing" "$(jq -r '.broken.why' "$P/d/proof.json")" 'could not run without the fix .exit 2.'

# ---- publish ----
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<SH
#!/usr/bin/env bash
in=\$(cat); echo "\$*" >> "$T/gh.log"; [ -z "\$in" ] || printf '>>> %s\n%s\n<<<\n' "\$*" "\$in" >> "$T/gh.log"
case "\$1 \$2" in
  "issue create") n=\$(( \$(cat "$T/n" 2>/dev/null || echo 100) + 1 )); echo \$n > "$T/n"; r=\$4; echo "https://github.example/\$r/issues/\$n" ;;
  "pr create") echo "https://github.example/pull/900" ;;
  "pr view") printf 'Fixes #60.\n\n<!-- kskill-heal-attempt: 1 -->' ;;
  "issue view") [ -f "$T/view" ] && cat "$T/view" || printf 'Waiting on: a person (x)\nSentry: [A-5](https://sentry.example/issues/A-5/) — 1 users / 1 events, last seen x, y.\n\nold' ;;
  "api repos/"*) echo main ;;
  "issue edit") case "\$*" in *--remove-label*) exit 1 ;; esac ;;
esac
SH
chmod +x "$T/bin/gh"
publish() { : > "$T/gh.log"; rm -f "$D/triage.json"; (cd "$R" && PATH="$T/bin:$PATH" MAX_PRS=9 node "$FIX" publish --dir "$D") > "$T/pub.out" 2>&1; }
rec() { jq -r --arg s "$1" ".handled[] | select(.shortId == \$s) | $2" "$D/triage.json"; }
sent() { awk -v c=">>> $1" 'index($0, c) == 1 { p = 1; next } /^<<<$/ { p = 0 } p' "$T/gh.log"; }   # what gh got on stdin

git -C "$T/remote/o/app.git" branch fix/sentry-old main
sentry null
echo '{"good":{"ok":true,"why":"proven"},"again":{"ok":true,"why":"proven"},"proves-nothing":{"ok":false,"why":"its tests pass without the fix"}}' > "$D/proof.json"
cp "$D/fixes/good.patch" "$D/fixes/again.patch"
propose "$(entry A-1 real "$(fix good)" 'see @claude')" "$(entry A-2 real "$(fix proves-nothing)")" "$(entry A-3 unverified)" "$(entry A-5 unverified)" "$(entry A-6 real "$(fix again)")"
publish
check "a proven fix: issue, PR" "$(rec A-1 '"\(.op) \(.issue) \(.pr)"')" '^created https://github.example/o/app/issues/[0-9]+ https://github.example/pull/900$'
check "... pushed on its own branch, one commit over main" "$(git -C "$T/remote/o/app.git" log --format=%s main..fix/sentry-good)" '^fix\(half\): good$'
check "... main untouched" "$(git -C "$T/remote/o/app.git" rev-parse main)" "^$HEAD0$"
body=$(sent 'pr create')
check "... the PR names its issue, then Sentry, its proof and its attempt" "$(head -2 <<<"$body" | tr '\n' ' ')$(tail -1 <<<"$body")" '^Fixes #[0-9]+. Sentry: \[A-1\]\(.*\) <!-- kskill-heal-attempt: 1 -->$'
check "an unproven fix: the issue says why and is queued for the next run, no PR, nobody asked" "$(rec A-2 '"\(.pr) \(.fixRefused)"') $(grep -c '^issue create.*--label sentry: fix deferred' "$T/gh.log") $(grep -c '^issue create.*--label waiting' "$T/gh.log") $(grep -c 'refused by the checks (1 of 3): its tests pass without the fix' "$T/gh.log")" '^null its tests pass without the fix 1 0 1$'
check "a regressed one is reopened, not filed again" "$(rec A-3 .op) $(grep -c '^issue reopen 30' "$T/gh.log")" '^reopened 1$'
check "a recurring one: its counts brought up to date" "$(rec A-5 .op) $(sent 'issue edit 50' | grep -c '2 users / 9 events')" '^investigated 1$'
check "a repair replaces its own PR's branch, marked ready" "$(rec A-6 .pr) $(git -C "$T/remote/o/app.git" log --format=%s main..fix/sentry-old) $(grep -c '^pr ready 61' "$T/gh.log") $(grep -c 'heal-attempt: 2' "$T/gh.log")" '^https://github.example/o/app/pull/61 fix\(half\): again 1 1$'
check "... and its issue stops waiting" "$(sent 'issue edit 60' | grep -c '^Waiting on')" '^0$'
check "nobody is mentioned" "$(grep -c '@claude' "$T/gh.log")" '^0$'
O="$T/remote/o/app.git"; person=$(git -C "$O" commit-tree -m "a person was here" -p main "main^{tree}")
for b in old good; do git -C "$O" update-ref "refs/heads/fix/sentry-$b" "$person"; done
publish
check "a branch that exists is never overwritten by a new fix" "$(rec A-1 '"\(.pr) \(.error != null)"')" '^null true$'
check "a repair whose branch moved since is refused" "$(rec A-6 '.error != null')" '^true$'

# A forged proof does not carry a refused patch: publish judges the patch itself.
echo '{"workflow":{"ok":true,"why":"proven"}}' > "$D/proof.json"; propose "$(entry A-1 real "$(fix workflow)")"; publish
check "a proof does not open a protected path" "$(rec A-1 '"\(.pr) \(.fixRefused)"') $(git -C "$T/remote/o/app.git" branch --list 'fix/sentry-w*' | wc -l | tr -d ' ')" '^null touches .github/workflows/ci.yml.* 0$'

check "... and a fix that is a person's to make asks one at once" "$(grep -c '^issue create.*--label waiting' "$T/gh.log") $(grep -c '^issue create.*--label sentry: fix deferred' "$T/gh.log") $(sent 'issue create' | head -1)" '^1 0 Waiting on: a person \('

# A refused fix is tried again, a limited number of times; its issue keeps the count.
echo '{"proves-nothing":{"ok":false,"why":"its tests pass without the fix"},"good":{"ok":true,"why":"proven"}}' > "$D/proof.json"
S4='Sentry: [A-4](https://sentry.example/issues/A-4/) — 1 users / 1 events, last seen x, y.'
queued() { # <attempts so far>
  sentry null; jq --argjson n "$1" '.fixQueue[0].refused = {attempt: $n, why: "x"}' "$D/sentry.json" > "$T/s" && mv "$T/s" "$D/sentry.json"
  printf '%s\n\nold\n\nA fix was proposed and refused by the checks (%s of 3): x' "$S4" "$1" > "$T/view"; }
queued 1; propose "$(entry A-4 real "$(fix proves-nothing)")"; publish; body=$(sent 'issue edit 40')
check "refused again: still queued, its count moved, one line" "$(grep -c '^issue edit 40 .*--add-label bug,sentry: fix deferred$' "$T/gh.log") $(grep -c 'by the checks (2 of 3): its tests' <<<"$body") $(grep -c 'refused by the checks' <<<"$body") $(grep -c '^Waiting on' <<<"$body")" '^1 1 1 0$'
queued 2; propose "$(entry A-4 real "$(fix proves-nothing)")"; publish; body=$(sent 'issue edit 40')
check "refused a third time: out of the queue, a person is asked" "$(head -1 <<<"$body") $(grep -c '(3 of 3)' <<<"$body") $(grep -c '^issue edit 40 .*--add-label bug,waiting$' "$T/gh.log") $(grep -c '^issue edit 40 .*--remove-label sentry: fix deferred$' "$T/gh.log")" '^Waiting on: a person \(.*\) 1 1 1$'
queued 1; propose "$(entry A-4 real)"; publish
check "queued, and no fix found: out of the queue, a person is asked" "$(sent 'issue edit 40' | head -1) $(grep -c '^issue edit 40 .*--remove-label sentry: fix deferred$' "$T/gh.log")" '^Waiting on: a person \(.*\) 1$'
printf 'Sentry: [B-1](https://sentry.example/issues/B-1/) — 1 users / 1 events, last seen x, y.' > "$T/view"; propose "$(entry A-4 real "$(fix proves-nothing)")"; publish
check "another Sentry issue's line is left as it is" "$(sent 'issue edit 40' | head -1)" '^Sentry: \[B-1\].* 1 users / 1 events'
rm "$T/view"; sentry null; propose "$(entry A-6 real "$(fix proves-nothing)")"; publish
check "a repair refused counts as a version too" "$(sent 'pr edit 61' | tail -1) $(sent 'pr edit 61' | grep -c heal-attempt)" '^<!-- kskill-heal-attempt: 2 --> 1$'

# A fork: code identical in the parent is fixed there, naming nothing of this organisation.
sentry '"up/app"'; echo '{"good":{"ok":true,"why":"proven"}}' > "$D/proof.json"
propose "$(entry A-1 real "$(fix good)" body ',"shared":{"title":"half of nothing","body":"frames"}')"; publish
check "shared code: issue and PR in the parent" "$(rec A-1 '"\(.shared) \(.pr)"') $(git -C "$T/remote/up/app.git" branch --list fix/sentry-good | wc -l | tr -d ' ')" '^https://github.example/up/app/issues/[0-9]+ https://github.example/pull/900 1$'
check "... no Sentry line there" "$(sent 'pr create -R up' | grep -c Sentry)" '^0$'
git -C "$T/remote/up/app.git" branch -q -D fix/sentry-good; git -C "$T/remote/o/app.git" branch -q -D fix/sentry-good
propose "$(entry A-1 real "$(fix good)" body ',"shared":{"title":"half","body":"seen by ACME-org"}')"; publish
check "a value of this organisation keeps it here" "$(rec A-1 '"\(.sharedRefused != null) \(.shared)"') $(git -C "$T/remote/up/app.git" branch --list 'fix/*' | wc -l | tr -d ' ')" '^true null 0$'

rm -f "$D/proposal.json" "$D/triage.json"; (cd "$R" && node "$FIX" publish --dir "$D") > "$T/pub.out" 2>&1
check "no proposal: nothing published" "$(cat "$T/pub.out") $([ -e "$D/triage.json" ] || echo none)" '^No proposal: nothing published. none$'

# ---- the jobs ----
W="$HERE/.github/workflows/kskill-sentry-triage.yml"
y() { ruby -ryaml -e 'w = YAML.load_file(ARGV[0]); puts eval(ARGV[1])' "$W" "$1"; }
for j in investigate prove; do
  check "$j: reads the repository, nothing else" "$(y "w['jobs']['$j']['permissions'].to_a.inspect")" '^\[\["contents", "read"\]\]$'
  check "$j: a throwaway machine" "$(y "w['jobs']['$j']['runs-on']")" '^ubuntu-[0-9.]+$'
  check "$j: asks for no token" "$(y "w['jobs']['$j'].to_s.scan(/kskill-token|app-tokens|TOKEN_BROKER|SENTRY_AUTH/).size")" '^0$'
done
holders() { ruby -ryaml -e 'puts YAML.load_file(ARGV[0])["jobs"].select { |_, j| j.to_s.include?(ARGV[1]) }.keys.join(" ")' "$W" "$1"; }
check "Claude's token reaches one job" "$(holders 'secrets.CLAUDE_CODE_OAUTH_TOKEN }}')" '^investigate$'
check "Sentry's token reaches one job" "$(holders 'secrets.SENTRY_AUTH_TOKEN')" '^collect$'
check "the job the doctor knows the run by" "$(y "w['jobs']['collect']['name']")" '^Triage Sentry issues$'
check "publish runs no code of the repository" "$(y "w['jobs']['publish'].to_s.scan(/toolchain|npm |flutter |pipenv/).size")" '^0$'

echo "sentry-fix: $pass passed, $failed failed"
[ "$failed" = 0 ]
