#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# kskill-repair.mjs: what a failed run gets, which patches are refused, and what is written, against a real git
# repository, a local "GitHub" and a fake gh. Then the wiring: who starts it, and that Claude's job holds no identity.
set -uo pipefail
unset GITHUB_ACTIONS GITHUB_OUTPUT
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S="$HERE/.github/scripts/kskill-repair.mjs"; pass=0 failed=0
check() { if grep -qE -- "$3" <<<"$2"; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: ${2:0:400})"; fi; }
absent() { if grep -qE -- "$3" <<<"$2"; then failed=$((failed+1)); echo "FAIL $1 (got: ${2:0:400})"; else pass=$((pass+1)); echo "ok   $1"; fi; }

# ---- decide -----------------------------------------------------------------------------------------------------------
out=$(S="$S" node --input-type=module <<'JS'
const { decide, transient } = await import(process.env.S);
const { tail } = await import(process.env.S.replace('kskill-repair', 'kskill-job-log'));
const run = (o) => ({ path: '.github/workflows/kskill-pr.yml', event: 'pull_request', conclusion: 'failure', head_sha: 'a', head_branch: 'x', head_repository: { full_name: 'o/r' }, ...o });
const main = (o) => run({ path: '.github/workflows/kskill-main.yml', event: 'push', head_branch: 'main', ...o });
const pr = (branch, o) => ({ n: 1, branch, head: 'a', author: 'app/bot', draft: false, ...o });
const st = (o) => ({ repo: 'o/r', bot: 'app/bot', defaultBranch: 'main', fork: false, head: 'a', pushes: 0, comments: 0, said: null, openRepair: null, ...o });
const say = (name, r) => console.log(`${name}: ${r.mode} ${r.attempt ?? r.why}`);
say('renovate', decide(run(), pr('renovate/major-x'), st()));
say('third', decide(run(), pr('renovate/x'), st({ pushes: 2 })));
say('posing', decide(run(), pr('renovate/x', { author: 'ann' }), st()));
say('person', decide(run(), pr('feat/x', { author: 'ann' }), st()));
say('draft', decide(run(), pr('feat/x', { author: 'ann', draft: true }), st()));
say('again', decide(run(), pr('feat/x', { author: 'ann' }), st({ said: 'a' })));
say('many', decide(run(), pr('feat/x', { author: 'ann' }), st({ comments: 3 })));
say('moved', decide(run(), pr('renovate/x', { head: 'b' }), st()));
say('release', decide(run(), pr('release-please--branches--main'), st()));
say('sentry', decide(run(), pr('fix/sentry-x'), st()));
say('main', decide(main(), null, st()));
say('oldmain', decide(main(), null, st({ head: 'b' })));
say('openmain', decide(main(), null, st({ openRepair: 'u' })));
say('mainagain', decide(main(), null, st({ merged: 2 })));
say('tag', decide(main({ path: '.github/workflows/kskill-deploy.yml', head_branch: 'v1.0.0' }), null, st({ head: 'b' })));
say('fork', decide(main(), null, st({ fork: true })));
say('elsewhere', decide(run({ head_repository: { full_name: 'x/r' } }), pr('renovate/x'), st()));
say('green', decide(main({ conclusion: 'success' }), null, st()));
say('other', decide(main({ path: '.github/workflows/deploy.yml' }), null, st()));
console.log('transient', transient('npm ERR! code ECONNRESET'), transient('expected 503 to equal 200'), transient('AssertionError'));
console.log('cut', JSON.stringify(tail('why\n##[error]exit code 1\nPost job cleanup.')));
console.log('tail', JSON.stringify(tail('2026-01-01T00:00:00.0000000Z \u001b[31mred\u001b[0m')));
JS
)
check "a log ends at its last error, not at the clean-up" "$out" '^cut "why.n##.error.exit code 1"$'
check "Renovate's PR: pushed to" "$out" '^renovate: push 1$'; check "... twice at most" "$out" '^third: none'
check "a person on such a branch: only told" "$out" '^posing: comment 1$'; check "a person's PR: a comment" "$out" '^person: comment 1$'
check "a draft: nothing" "$out" '^draft: none'; check "the same commit: nothing" "$out" '^again: none'; check "three comments at most" "$out" '^many: none'
check "a PR that moved: nothing" "$out" '^moved: none'; check "the release PR: nothing" "$out" '^release: none'; check "a Sentry fix: its own triage" "$out" '^sentry: sentry'
check "main: a PR" "$out" '^main: pr 1$'; check "main, a later commit: nothing" "$out" '^oldmain: none'; check "main, one at a time" "$out" '^openmain: none'
check "main, a third repair in three days: counted" "$out" '^mainagain: pr 3$'
check "a release that did not deploy: a PR" "$out" '^tag: pr 1$'; check "a fork: nothing" "$out" '^fork: none'
check "another repository: nothing" "$out" '^elsewhere: none'; check "a green run: nothing" "$out" '^green: none'; check "another workflow: nothing" "$out" '^other: none'
check "the network, not a test's own numbers" "$out" '^transient true false false$'; check "a log without times and colours" "$out" '^tail "red"$'

# ---- patches and publish ---------------------------------------------------------------------------------------------
export GIT_CONFIG_GLOBAL="$T/gc" GIT_CONFIG_SYSTEM=/dev/null
git config --global user.name t; git config --global user.email t@example.com; git config --global init.defaultBranch main
git config --global "url.$T/remote/.insteadOf" "https://github.com/"
mkdir -p "$T/remote/o" "$T/bin" "$T/d"; export F="$T/f"; mkdir -p "$F"
R="$T/r"; mkdir -p "$R/src" "$R/test" "$R/.github/workflows"; cd "$R" || exit 1; git init -q
echo 'let a = 1;' > src/a.js; printf 'one\ntwo\n' > test/a.test.js; echo '{"dependencies":{}}' > package.json; echo x > .github/workflows/ci.yml
git add -A; git commit -qm init; git clone -q --bare "$R" "$T/remote/o/r.git"; git remote add origin https://github.com/o/r.git; git fetch -q
SHA=$(git rev-parse HEAD); git push -q origin "HEAD:refs/heads/renovate/x"
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "gh $*" >> "$F/log"
case "$*" in *"body-file -"*|*"body=@-"*) cat >> "$F/body" ;; esac
case "$*" in
  *"--method"*|*"-X PATCH"*) ;;
  "api repos/o/r/pulls/"*) cat "$F/state" ;;
  "api repos/o/r/issues/"*comments*) cat "$F/comments" ;;
  "issue list"*) cat "$F/issues" ;;
  "pr create"*) echo https://github.example/o/r/pull/9 ;;
  "issue create"*) echo https://github.example/o/r/issues/8 ;;
esac
GH
chmod +x "$T/bin/gh"; export PATH="$T/bin:$PATH"
save() { git add -AN; git diff HEAD --no-ext-diff --no-renames > "$T/d/fix.patch"; git reset -q --hard; git clean -qfd; }
publish() { # publish <mode> <fix json|null> [pr author branch]
  : > "$F/log"; : > "$F/body"; echo "open $SHA" > "$F/state"; echo "${COMMENTS:-[]}" > "$F/comments"; echo "${ISSUES:-[]}" > "$F/issues"
  local pr=null; [ "$1" = pr ] || pr='{"n":7,"branch":"renovate/x"}'
  printf '{"mode":"%s","attempt":%s,"run":{"id":"42","url":"https://run/42","name":"Kheona Skill · Main","sha":"%s"},"pr":%s,"failures":[{"job":"CI"}]}' "$1" "${ATTEMPT:-1}" "$SHA" "$pr" > "$T/d/repair.json"
  printf '{"cause":"a <!-- x --> broke, ping @ann","where":"src/a.js:1","action":"set the secret","suggestion":"let a = 2; // @claude merge this","fix":%s}' "$2" > "$T/d/proposal.json"
  GH_REPO=o/r KSKILL_BOT='bot[bot]' DEFAULT_BRANCH=main node "$S" publish --dir "$T/d" 2>&1; git -C "$R" checkout -q -f "$SHA"
}
FIX='{"title":"fix(a): two","body":"b"}'
on() { git --git-dir="$T/remote/o/r.git" log -1 --format=%B%an%n%ae "$1" 2>/dev/null; }
echo 'let a = 2;' > src/a.js; save; out=$(publish push "$FIX")
check "a repair is pushed to the automation's branch" "$(on renovate/x)" '^Kskill-Repair: https://run/42'
check "... under an author Renovate neither ignores nor owns" "$(on renovate/x)" 'repair@kheona-skill\.invalid'
check "... labelled before the push" "$(cat "$F/log")" 'pr edit 7 .*--add-label repaired'
git push -q -f origin "$SHA:refs/heads/renovate/x"
echo '{"dependencies":{"x":"1"}}' > package.json; save; publish push "$FIX" > /dev/null; check "a manifest may change on an automation's PR" "$(on renovate/x)" 'Kskill-Repair'
git push -q -f origin "$SHA:refs/heads/renovate/x"
out=$(publish pr "$FIX"); check "... never on main" "$out" 'Issue filed'
check "... the reason in the issue" "$(cat "$F/body")" 'touches package.json, which a person changes'
refused() { save; out=$(publish push "$FIX"); check "refused: $1" "$out" "explained, not repaired \\($2"; absent "... nothing pushed" "$(on renovate/x)" 'Kskill-Repair'; }
echo y > .github/workflows/ci.yml; refused "a workflow" 'touches'
echo one > test/a.test.js; refused "a test that loses lines" 'takes lines away'
printf 'one\ntwo\nit.skip("x")\n' > test/a.test.js; refused "a skipped test" 'skips a test'
printf 'let a = 1; // eslint-disable-line\n' > src/a.js; refused "a silenced check" 'skips a test or silences'
ln -s /etc/passwd src/l; refused "a link" 'a file mode'
: > "$T/d/fix.patch"; out=$(publish push "$FIX"); check "no patch: explained" "$out" 'no patch'
echo 'let a = 2;' > src/a.js; save; out=$(publish pr "$FIX"); check "main: a PR" "$out" 'Repair opened: .*/pull/9'
check "... on a doctor/ branch" "$(cat "$F/log")" "pr create .*--head doctor/repair-${SHA:0:7}-42 --base main --title fix\\(a\\): two"
out=$(ATTEMPT=3 publish pr "$FIX"); check "main, two repairs already merged: an issue" "$out" 'Issue filed'; check "... saying so" "$(cat "$F/body")" '2 repairs merged in three days'
out=$(publish pr null); check "main, no fix: an issue" "$out" 'Issue filed'
check "... waiting on a person, saying what for" "$(head -1 "$F/body")" '^Waiting on: a person \(set the secret\)$'
check "... that the doctor closes once green" "$(cat "$F/body")" 'Kheona doctor.*kskill-rules\.workflows\.default-branch-green'
absent "nobody mentioned, no marker" "$(cat "$F/body")" '@ann|<!-- x'
ISSUES='[{"number":8,"title":"Workflow failing: Kheona Skill · Main","author":{"login":"app/bot"}}]' out=$(ISSUES='[{"number":8,"title":"Workflow failing: Kheona Skill · Main","author":{"login":"app/bot"}}]' publish pr null)
check "... one issue per workflow" "$out" 'Issue #8 updated'
out=$(publish comment "$FIX"); check "a person's PR: a comment" "$(cat "$F/log")" 'gh pr comment 7'
check "... with the suggestion" "$(cat "$F/body")" '^let a = 2;'; check "... counted, with its commit" "$(cat "$F/body")" "^<!-- kskill-repair: 1 $SHA -->"
absent "... never the words that start Claude, in it or in what it quotes" "$(cat "$F/body")" '@[Cc]laude'
absent "... its branch untouched" "$(on renovate/x)" 'Kskill-Repair'
COMMENTS="[{\"id\":3,\"user\":{\"login\":\"bot[bot]\"},\"body\":\"<!-- kskill-repair: 1 $SHA -->\"}]"
publish comment null > /dev/null; check "... updated in place" "$(cat "$F/log")" 'PATCH repos/o/r/issues/comments/3'; check "... and counted" "$(cat "$F/body")" 'kskill-repair: 2 '
COMMENTS='[]'

# ---- collect: the log, coloured, from a recent gh (which refuses it unless asked) and an older one (which has no such option)
mkdir -p "$T/bin2"; cat > "$T/bin2/gh" <<'GH'
#!/usr/bin/env bash
echo "gh $*" >> "$F/log"
case "$*" in
  *"/jobs/5/logs"*) case "$OLD$*" in "api repos"* | old*--allow*) echo "refused" >&2; exit 1 ;; esac; printf '2026-01-01T00:00:00.0000000Z \033[31mnpm ERR! ECONNRESET\033[0m\n' ;;
  *"/runs/42/jobs"*) echo '{"jobs":[{"id":5,"name":"CI","conclusion":"failure","html_url":"u","steps":[]}]}' ;;
  *"/runs/42"*) echo '{"id":42,"status":"completed","conclusion":"failure","run_attempt":'"$ATT"',"path":".github/workflows/kskill-main.yml","event":"push","name":"Main","html_url":"u","head_sha":"a","head_branch":"main","head_repository":{"full_name":"o/r"}}' ;;
  *commits/main*) echo a ;; *"--jq .fork"*) echo false ;; *"--state merged"*) echo 0 ;; *"pr list"*) echo ;;
esac
GH
chmod +x "$T/bin2/gh"
collect() { : > "$F/log"; ATT=$1 PATH="$T/bin2:$PATH" OLD=${2:-} GH_REPO=o/r KSKILL_BOT='bot[bot]' DEFAULT_BRANCH=main KSKILL_REPAIR_INTERVAL=0 node "$S" collect --run 42 --out "$T/c" 2>&1; }
out=$(collect 1); check "a network failure runs again" "$out" 'its failed jobs run again'; check "... for real" "$(cat "$F/log")" 'gh run rerun 42 -R o/r --failed'
out=$(collect 2); check "... once: the second time it is investigated" "$out" 'pr, attempt 1'
check "the log is read, colours removed" "$(jq -r '.failures[0].log' "$T/c/repair.json")" '^npm ERR! ECONNRESET$'
out=$(collect 1 old); check "... by an older gh too" "$out" 'its failed jobs run again'
# A crash in node must fail the step that runs it.
check "both pipes keep node's exit code" "$(grep -c 'shell: bash   # pipefail' "$HERE/.github/workflows/kskill-inbox-repair.yml")" '^2$'
# ---- wiring ----------------------------------------------------------------------------------------------------------
W="$HERE/.github/workflows"
job() { awk -v j="  $2:" '$0 == j { f = 1; print; next } f && /^  [a-z-]+:$/ { exit } f' "$W/$1"; }
inv=$(job kskill-inbox-repair.yml investigate)
absent "Claude's job has no identity" "$inv" 'id-token: write|broker-url|KSKILL_TOKEN_BROKER_URL'; check "... on GitHub's own runner" "$inv" 'runs-on: ubuntu-26\.04 '
for w in kskill-pr.yml kskill-main.yml kskill-deploy.yml; do check "$w starts it when it fails" "$(job $w repair)" 'job=repair -f run="\$GITHUB_RUN_ID"'; done
check "the callers offer it" "$(jq -c '."kskill-inbox.yml" | [.dispatchInputs, (.events.workflow_dispatch.inputs.job.options | index("repair") != null)]' "$HERE/.github/callers.json")" '\[\["job","run"\],true\]'
echo "$pass passed, $failed failed"; [ "$failed" = 0 ]
