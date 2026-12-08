# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# The gate of a repository with no stack (a static site: nothing for kskill-ci.yml to build or test): the checks
# other apps run on the PR's head commit, a hosting provider's preview build for one. Check runs of GitHub Actions are
# left out (this workflow's own jobs among them); commit statuses count where the token reads them. When the base commit
# (BASE) carries none either, nothing else checks this repository: passes at once on what the head shows. Otherwise
# (or BASE unset or unreadable) waits up to WAIT_APPEAR seconds for a first one (none at all: passes, saying so), then
# until every one completed, up to TIMEOUT seconds. Fails on any conclusion but success, neutral or skipped, and on a
# failed or errored status. An app installed since the base's checks gates from the PR after its first base commit.
# Env: GH_REPO, SHA; BASE; WAIT_APPEAR (default 180), TIMEOUT (default 1200), INTERVAL (default 20).
# Used by kskill-pr.yml's `checks` job.
set -euo pipefail
: "${GH_REPO:?}" "${SHA:?}"
appear=${WAIT_APPEAR:-180}; timeout=${TIMEOUT:-1200}; interval=${INTERVAL:-20}
start=$SECONDS
# read_all runs in a subshell: a file remembers the statuses notice was given.
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; flag=$tmp/statuses-noted
read_all() { # read_all <sha>
  local runs statuses
  runs=$(gh api --paginate "repos/$GH_REPO/commits/$1/check-runs?per_page=100" \
    --jq '.check_runs[] | select(.app.slug != "github-actions") | [.name, .status, (.conclusion // "")] | @tsv') || return 1
  # Statuses are best effort: the token may not read them (the broker grants `checks` only).
  statuses=$(gh api "repos/$GH_REPO/commits/$1/status" \
    --jq '.statuses[] | [.context, (if .state == "pending" then "in_progress" else "completed" end), .state] | @tsv' 2>/dev/null) || {
    [ -f "$flag" ] || { echo "::notice::Could not read the commit's statuses: check runs only." >&2; : > "$flag"; }; statuses=""; }
  printf '%s\n%s\n' "$runs" "$statuses" | sed '/^$/d'
}
if [ -n "${BASE:-}" ] && base=$(read_all "$BASE") && [ -z "$base" ]; then
  echo "No other check on the base commit ${BASE:0:7}: not waiting for one."; appear=0
fi
while :; do
  if ! all=$(read_all "$SHA"); then echo "::warning::Could not read the commit's checks; retrying."; all="?"; fi
  elapsed=$((SECONDS - start))
  if [ "$all" != "?" ]; then
    if [ -z "$all" ]; then
      if [ "$elapsed" -ge "$appear" ]; then echo "No check but this workflow's on ${SHA:0:7} after ${appear}s: nothing else gates it."; exit 0; fi
    elif ! awk -F'\t' '$2 != "completed" {found=1} END {exit !found}' <<<"$all"; then
      bad=$(awk -F'\t' '$3 !~ /^(success|neutral|skipped)$/ {print $1" ("$3")"}' <<<"$all")
      if [ -n "$bad" ]; then echo "::error::Checks failed on ${SHA:0:7}: $(paste -sd, - <<<"$bad" | sed 's/,/, /g')."; exit 1; fi
      echo "Every other check passed on ${SHA:0:7}: $(cut -f1 <<<"$all" | paste -sd, - | sed 's/,/, /g')."; exit 0
    fi
  fi
  if [ "$elapsed" -ge "$timeout" ]; then echo "::error::The commit's other checks did not finish within ${timeout}s."; exit 1; fi
  sleep "$interval"
done
