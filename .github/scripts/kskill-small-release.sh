#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# May this release PR merge itself (workflows.releasePlease.merge "small")? Run by kskill-release-please.yml when Kheona
# Skill · Main dispatched it, from a full clone. Yes only when all of this holds, in this order:
#   1. main is still the commit this run started on: a later one starts its own;
#   2. the release holds only small changes (kskill-release.sh small);
#   3. Kheona Skill · Main passed on that commit, staging included;
#   4. Kheona Skill · PR passed on the release PR's head.
# 3 and 4 are ending when this starts: each is waited for, KSKILL_SMALL_WAIT seconds at most (600).
# Usage: kskill-small-release.sh <number> <head sha>; writes number= and sha= to $GITHUB_OUTPUT when it may merge.
# Env: GH_TOKEN (contents, pull requests, actions read), GH_REPO, KSKILL_MAIN (the commit). Never merges.
set -euo pipefail
number=$1 head=$2; main=${KSKILL_MAIN:?}
here=$(cd "$(dirname "$0")" && pwd)
say() { echo "Release PR #$number: $1" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"; }
stop() { say "$1"; exit 0; }
[ "$(gh api "repos/$GH_REPO/commits/HEAD" --jq .sha)" = "$main" ] || stop "a later commit is on main, its own run decides."
why=$(KSKILL_MAIN="$main" KSKILL_FORK=false bash "$here/kskill-release.sh" small) || stop "its changes could not be read: left for a person."
[ -z "$why" ] || stop "waits for a person:"$'\n'"$why"
wait_for() { # wait_for <what> <workflow file> <event> <sha>
  local waited=0 max=${KSKILL_SMALL_WAIT:-600} every=${KSKILL_SMALL_INTERVAL:-20} state
  while :; do
    state=$(gh run list --workflow "$2" --event "$3" --commit "$4" --limit 1 --json status,conclusion --jq '.[0] | "\(.status) \(.conclusion)"')
    case "$state" in
      "completed success") return 0 ;;
      completed*) stop "$1 did not pass ($state): not merged." ;;
    esac
    [ "$waited" -lt "$max" ] || stop "$1 has not ended after $((waited / 60)) min: the next commit on main tries again."
    sleep "$every"; waited=$((waited + every))
  done
}
wait_for "Kheona Skill · Main on ${main:0:7}" kskill-main.yml push "$main"
wait_for "its own checks" kskill-pr.yml pull_request "$head"
[ "$(gh api "repos/$GH_REPO/commits/HEAD" --jq .sha)" = "$main" ] || stop "a later commit reached main meanwhile, its own run decides."
say "only fixes and updates, staging passed on ${main:0:7}: it merges itself."
{ echo "number=$number"; echo "sha=$head"; } >> "${GITHUB_OUTPUT:-/dev/stdout}"
