#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# kskill-sentry-triage.mjs collect and result against a fake Sentry (a local HTTP server) and a fake gh: quiet issues
# closed once enough releases passed, recurring UNVERIFIED issues listed for the triage (capped, by growth), open
# Sentry issues labelled bug, and waiting when the body opens with a `Waiting on:` line (the Sentry line second).
set -uo pipefail
unset GITHUB_ACTIONS
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d)
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }

cat > "$T/server.mjs" <<'JS'
import { createServer } from 'node:http';
const issue = (id, shortId, count, lastSeen) => ({ id, shortId, permalink: `https://sentry.example/issues/${id}/`, title: `E${id}`,
  level: 'error', userCount: 1, count: String(count), firstSeen: '2026-10-01T00:00:00Z', lastSeen });
const issues = [
  issue('1', 'APP-1', 1, '2026-11-10T00:00:00Z'),    // quiet, 3 releases since: closed
  issue('2', 'APP-2', 1, '2026-12-01T00:00:00Z'),    // quiet, 1 release since: waiting
  issue('3', 'APP-3', 45, '2026-12-05T00:00:00Z'),   // unverified, 10 -> 45: recurring
  issue('4', 'APP-4', 10, '2026-12-05T00:00:00Z'),   // unverified, unchanged
  issue('5', 'APP-5', 99, '2026-12-05T00:00:00Z'),   // unverified, grown, an open PR names it
  issue('6', 'APP-6', 12, '2026-12-05T00:00:00Z'),   // unverified, 10 -> 12: past the cap of 1
  issue('7', 'APP-7', 2, '2020-01-01T00:00:00Z'),    // quiet 7 days, years since: closed
  issue('8', 'APP-8', 2, new Date(Date.now() - 2 * 86400000).toISOString()),   // quiet 7 days, 2 since: waiting
];
const releases = ['1.4.0', '1.3.0', '1.2.0', '1.1.0'].map((v, i) => ({ version: v, dateCreated: new Date(Date.UTC(2026, 11, 4 - i * 10)).toISOString() }));
const server = createServer((req, res) => {
  const send = (o) => { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify(o)); };
  const u = req.url;
  if (u.includes('/issues/?query=')) return send(issues);
  if (u.includes('/releases/')) return send(releases);
  const m = u.match(/issues\/(\d+)\/events\/latest/);
  if (m) return send({ dateCreated: '2026-12-05T00:00:00Z', tags: [{ key: 'release', value: 'app@1.4.0' }],
    contexts: { device: { model: 'phone', type: 'device' }, failure: { detail: 'x'.repeat(400), elapsedMs: 12, nested: { a: 1 }, type: 'default' } },
    entries: [{ type: 'breadcrumbs', data: { values: [{ timestamp: 't', category: 'http', message: '', level: 'warning',
      data: { method: 'POST', url: 'https://api.example/oauth/token?code=secret#f', status_code: 400, body: 'b' } }] } }] });
  res.writeHead(404); res.end('{}');
});
server.listen(0, '127.0.0.1', () => console.log(server.address().port));
JS
node "$T/server.mjs" > "$T/port" & SERVER=$!; disown
trap 'kill $SERVER 2>/dev/null; rm -rf "$T"' EXIT
for _ in $(seq 50); do [ -s "$T/port" ] && break; sleep 0.1; done
P=$(cat "$T/port")

# The repository's issues and PRs, as gh api --paginate --slurp answers them.
first() { printf 'Sentry: [%s](https://sentry.example/issues/%s/) — 1 users / %s events, last seen 2026-11-30, app@1.3.0.' "$1" "$2" "$3"; }
UNV=$'\n\n## Root cause\nUNVERIFIED. Framework frames only.'
QUIET3=$'\n\nWaiting on: no recurrence in 3 releases, then close'
DAYS7=$'\n\nWaiting on: no recurrence in 7 days, then close'
WAIT=$'Waiting on: a person (check the node)\n'
node -e '
const [a1, a2, a3, a4, a5, a6, unv, q3, a7, a8, d7, w] = process.argv.slice(1);
const i = (n, body, extra = {}) => ({ number: n, html_url: `https://github.example/o/app/issues/${n}`, state: "open", title: `t${n}`, body, labels: [], ...extra });
console.log(JSON.stringify([[
  i(10, a1 + q3), i(11, a2 + q3), i(12, a3 + unv), i(13, w + a4 + unv), i(14, a5 + unv, { labels: [{ name: "bug" }] }), i(16, w + a6 + unv),
  i(21, w + a2, { labels: [{ name: "bug" }, { name: "waiting" }] }),
  i(17, a2, { state: "closed" }), i(19, a7 + d7, { labels: [{ name: "bug" }] }), i(20, a8 + d7, { labels: [{ name: "bug" }] }),
  i(15, "Fixes #14. APP-5", { pull_request: { merged_at: null } }),
]]));' "$(first APP-1 1 1)" "$(first APP-2 2 1)" "$(first APP-3 3 10)" "$(first APP-4 4 10)" "$(first APP-5 5 10)" "$(first APP-6 6 10)" "$UNV" "$QUIET3" "$(first APP-7 7 2)" "$(first APP-8 8 2)" "$DAYS7" "$WAIT" > "$T/issues.json"
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$T/gh.log"
case "\$*" in *issues/comments*) cat "$T/comments.json" 2>/dev/null || exit 1; exit ;; esac
case "\$1 \$2" in
  "api --paginate") cat "$T/issues.json" ;;
  "api repos/o/app") echo '{}' ;;
  "issue comment"|"issue close") : ;;
  "pr view") cat "$T/pr.json" 2>/dev/null || exit 1 ;;
  "api repos/o/app/actions/jobs/77/logs") exit 1 ;; # a recent gh, a log with colours
  "api --allow-escape-sequences") printf '2026-12-05T00:00:00.0000000Z expected 2, got 3\n' ;;
  "label create") exit 1 ;;
  "issue edit") [ "\$3" = 16 ] && { echo 'HTTP 403: no access' >&2; exit 1; }; : ;;
  *) exit 1 ;;
esac
SH
chmod +x "$T/bin/gh"

cd "$T" || exit 1
PATH="$T/bin:$PATH" SENTRY_ORG=o SENTRY_PROJECT=p SENTRY_URL="http://127.0.0.1:$P" SENTRY_AUTH_TOKEN=t GITHUB_REPOSITORY=o/app MAX_INVESTIGATE=1 \
  node "$HERE/.github/scripts/kskill-sentry-triage.mjs" collect --out "$T/sentry.json" > "$T/collect.out" 2>&1
check "collect: status collected" "$(jq -r .status sentry.json)" '^collected$'
check "quiet: APP-1 closed (3 of 3 releases)" "$(jq -c '[.quiet[] | select(.shortId=="APP-1") | .op, .releasesSince]' sentry.json)" '^\["closed",3\]$'
check "... commented, then closed as completed" "$(grep -c '^issue comment 10 -R o/app' gh.log) $(grep -c '^issue close 10 -R o/app --reason completed' gh.log)" '^1 1$'
check "... the comment gives the evidence" "$(grep '^issue comment 10' gh.log)" 'last seen 2026-11-10.*3 release\(s\).*newest: 1.4.0, 1.3.0, 1.2.0'
check "quiet: APP-2 waiting (1 of 3)" "$(jq -c '[.quiet[] | select(.shortId=="APP-2") | .op, .releasesSince]' sentry.json)" '^\["waiting",1\]$'
check "... and not closed" "$(grep -c 'issue close 11' gh.log)" '^0$'
check "quiet days: APP-7 closed (years since its last event, 7 asked)" "$(jq -c '[.quiet[] | select(.shortId=="APP-7") | .op, .unit, (.daysSince > 7)]' sentry.json)" '^\["closed","days",true\]$'
check "... commented with the evidence, closed as completed" "$(grep '^issue comment 19' gh.log) $(grep -c '^issue close 19 -R o/app --reason completed' gh.log)" 'last seen 2020-01-01.*days ago, 7 asked.* 1$'
check "quiet days: APP-8 waiting (2 of 7)" "$(jq -c '[.quiet[] | select(.shortId=="APP-8") | .op, .daysSince]' sentry.json)" '^\["waiting",2\]$'
check "... and not closed" "$(grep -c 'issue close 20' gh.log)" '^0$'
check "recurring: APP-3 alone (cap 1, largest growth)" "$(jq -c '[.recurring[] | .shortId, .before, .events]' sentry.json)" '^\["APP-3",10,45\]$'
check "... with its latest event" "$(jq -r '.recurring[0].event.release' sentry.json)" '^app@1.4.0$'
check "... the app's own context, cut short, SDK contexts left out" "$(jq -c '.recurring[0].event.contexts | [keys, (.failure.detail|length), .failure.elapsedMs, (.failure|has("nested")), (.failure|has("type"))]' sentry.json)" '^\[\["failure"\],300,12,false,false\]$'
check "... a breadcrumb's data: method, URL without its query, status" "$(jq -c '.recurring[0].event.breadcrumbs[0].data' sentry.json)" '^\{"method":"POST","status_code":"400","url":"https://api.example/oauth/token"\}$'
check "... no id or GitHub text left in the file" "$(jq -r '[.recurring[0].id, .issues[0].known[0].text] | map(. == null) | all' sentry.json)" '^true$'
check "summary names both" "$(cat collect.out)" '1 recurring unverified, 2 closed as quiet'
check "labels: each ensured once, with its colour" "$(grep -c '^label create bug -R o/app --color d73a4a --description' gh.log) $(grep -c '^label create waiting -R o/app --color FBCA04 --description' gh.log)" '^1 1$'
check "bug: added to each open Sentry issue lacking it (not the one closed as quiet, the labelled ones, the closed one, the PR)" \
  "$(grep -- '--add-label bug$' gh.log | awk '{print $3}' | sort -n | tr '\n' ' ')" '^11 12 13 16 $'
check "waiting: added where the body opens with Waiting on: (not where it is there already)" \
  "$(grep -- '--add-label waiting$' gh.log | awk '{print $3}' | sort -n | tr '\n' ' ')" '^13 16 $'
check "labels: recorded, a refused edit as failed with its reason" "$(jq -c '[.labelled[] | [.shortId, .label, .op]]' sentry.json) $(jq -r '[.labelled[] | select(.op=="failed") | .error] | unique[]' sentry.json)" \
  '^\[\["APP-2","bug","labelled"\],\["APP-3","bug","labelled"\],\["APP-4","bug","labelled"\],\["APP-4","waiting","labelled"\],\["APP-6","bug","failed"\],\["APP-6","waiting","failed"\]\] HTTP 403: no access$'
check "summary counts the labelled" "$(cat collect.out)" '3 labelled bug, 1 waiting'

# Without a cap the unchanged one and the one with an open PR still stay out.
: > gh.log
PATH="$T/bin:$PATH" SENTRY_ORG=o SENTRY_PROJECT=p SENTRY_URL="http://127.0.0.1:$P" SENTRY_AUTH_TOKEN=t GITHUB_REPOSITORY=o/app MAX_INVESTIGATE=9 \
  node "$HERE/.github/scripts/kskill-sentry-triage.mjs" collect --out "$T/sentry.json" > /dev/null 2>&1
check "recurring, no cap: APP-3 then APP-6 (unchanged and open-PR ones out)" "$(jq -c '[.recurring[].shortId]' sentry.json)" '^\["APP-3","APP-6"\]$'

echo '{"handled": [{"shortId": "APP-3", "bucket": "real", "op": "investigated", "issue": "https://github.example/o/app/issues/12", "pr": null}], "deferred": []}' > triage.json
node "$HERE/.github/scripts/kskill-sentry-triage.mjs" result --dir "$T" > result.out 2>&1
check "result: triage done (recurring counts as work)" "$(jq -r .triage result.json)" '^done$'
check "result: investigated and quiet counted" "$(jq -c '[.recurring, .investigated, .quietClosed]' result.json)" '^\[2,1,2\]$'
check "result: labelled counted" "$(jq -r .labelled result.json)" '^4$'
check "result summary" "$(head -1 result.out)" '1/2 recurring investigated, 2 closed as quiet'
check "result: a days-closed line says days" "$(cat result.out)" 'APP-7 quiet closed .*\([0-9]+/7 days since 2020-01-01'

# The triage's own PR (15, for APP-5): stopped, running, another author's, and out of attempts.
H=$(printf 'a%.0s' $(seq 40))
pr() { # <author> <attempt> <conclusion> <verdict> <status>
  jq -n --arg a "$1" --arg n "$2" --arg c "$3" --arg v "$4" --arg s "${5:-COMPLETED}" --arg h "$H" '{author: {login: $a}, headRefName: "fix/sentry-x", headRefOid: $h, isDraft: false,
    body: "Fixes #14.\n<!-- kskill-heal-attempt: \($n) -->", statusCheckRollup: [{name: "CI / test", status: $s, conclusion: $c, detailsUrl: "https://github.example/o/app/actions/runs/1/job/77"}],
    comments: [{author: {login: "github-actions"}, body: "**Claude review**\n- `a.dart:1` hides the error\n<!-- kskill-claude-review-verdict: \($v) \($h) -->"}]}' > pr.json
  : > gh.log
  PATH="$T/bin:$PATH" KSKILL_BOT='app[bot]' SENTRY_ORG=o SENTRY_PROJECT=p SENTRY_URL="http://127.0.0.1:$P" SENTRY_AUTH_TOKEN=t GITHUB_REPOSITORY=o/app \
    node "$HERE/.github/scripts/kskill-sentry-triage.mjs" collect --out "$T/sentry.json" > /dev/null 2>&1
}
pr app/app 1 FAILURE ok; check "repair: CI failed, with the end of its log" "$(jq -c '.repair[] | [.shortId, .n, .attempt, .pr.n, .review, .failed[0].log]' sentry.json)" '^\["APP-5",14,1,15,null,"expected 2, got 3'
pr app/app 2 SUCCESS blocking; check "repair: the review stopped it, with what it said" "$(jq -r '.repair[] | "\(.attempt) \(.review)"' sentry.json)" '^2 .*hides the error'
pr app/app 1 SUCCESS ok; check "repair: a PR that passes is left alone" "$(jq '.repair | length' sentry.json)" '^0$'
pr app/app 1 FAILURE ok IN_PROGRESS; check "repair: not while checks run" "$(jq '.repair | length' sentry.json)" '^0$'
pr someone 1 FAILURE ok; check "repair: never a person's PR" "$(jq '.repair | length' sentry.json)" '^0$'
pr app/app 3 FAILURE ok; check "repair: after 3 versions a person is asked, once, on its issue" "$(jq '.repair | length' sentry.json) $(grep -c '^issue edit 14 -R o/app --add-label waiting --body Waiting on: a person (finish or close' gh.log)" '^0 1$'

# What names a Sentry issue: a `Sentry:` line in a comment too, from the automation or someone of the repository.
says() { # <login> <association> <text>
  jq -n --arg l "$1" --arg a "$2" --arg b "$3" '[[{issue_url: "https://api.example/repos/o/app/issues/40", user: {login: $l}, author_association: $a, body: $b}]]' > comments.json
  jq '.[0] |= map(select(.number != 16)) + [{number: 40, html_url: "https://github.example/o/app/issues/40", state: "open", title: "filed under the wrong one", body: "", labels: []}]' issues.json > i2 && cp issues.json i1 && mv i2 issues.json
  pr app/app 1 SUCCESS ok; mv i1 issues.json; rm comments.json; }
new() { jq -r '[.priority[].shortId] | index("APP-6") != null' sentry.json; }
says x NONE nothing; check "named nowhere: new" "$(new)" '^true$'
says 'app[bot]' NONE $'Look:\n\nSentry: [APP-6](https://sentry.example/issues/6/) x'; check "named in the automation's comment: known" "$(new)" '^false$'
says someone MEMBER 'Sentry: [APP-6](https://sentry.example/issues/6/)'; check "... or a member's" "$(new)" '^false$'
check "... no comment text left in the file" "$(jq '[.issues[].known[]? | has("said") or has("text")] | any' sentry.json)" '^false$'
says stranger NONE 'Sentry: [APP-6](https://sentry.example/issues/6/)'; check "a stranger's comment hides nothing" "$(new)" '^true$'
says someone MEMBER 'Same family as APP-6'; check "a mention in passing hides nothing" "$(new)" '^true$'

# A queued issue: the triage gets its event, and why its last fix was refused.
jq '.[0] |= map(if .number == 14 then .labels = [{name: "sentry: fix deferred"}] | .body += "\n\nA fix was proposed and refused by the checks (2 of 3): no test" else . end)' issues.json > i2 && mv i2 issues.json
pr app/app 1 SUCCESS ok; check "queued: its event, how many fixes were refused and why" "$(jq -c '.fixQueue[] | [.shortId, .refused.attempt, .refused.why]' sentry.json) $(jq -r '.issues[] | select(.shortId == "APP-5") | .event.release' sentry.json)" '^\["APP-5",2,"no test"\] app@1.4.0$'

echo "sentry-triage: $pass passed, $failed failed"
[ "$failed" = 0 ]
