# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# The gate runs once per tree: a run whose tree a green `Kheona Skill · PR` run already tested skips the rest of
# its CI. Run by every kskill-ci-* copy's first job, from the repository root.
#   record  (a pull_request run): writes tree=<the checked-out tree> and file=<a small file naming it> to
#           $GITHUB_OUTPUT; the job uploads that file as the artifact `kskill-tested-tree-<tree>` (the PR run's checkout
#           is the PR merged into its base: the tree it tests).
#   find    (every run): writes reused=true|false, and with true run=<url> and pr=<number>. Reuses only when every
#           condition holds, else runs the gate in full ("never skip when unsure"). The tree looked up:
#           - a push (a called run's event is its caller's) to the default branch: the checked-out tree;
#           - a push of a version tag (v<digit>...) whose commit is on the default branch: the checked-out tree. A
#             release commit is the squash of its release PR, so its tree is the one that PR's run tested;
#           - a pull_request from release-please (head branch release-please--*) whose checkout is the PR merged into
#             BASE and whose files are release notes and `version` lines only (kskill-pr-files.sh): BASE's tree. The
#             rest of the release PR is the default branch, already tested; a version bump changes no behaviour;
#           - anything else (a dispatch, another branch, another PR): none, the gate runs.
#           Then: an unexpired artifact of that name belongs to a `pull_request` run of .github/workflows/kskill-pr.yml
#           from this repository, and that run's CI jobs (`CI / ...`, `call / CI / ...` as a caller's `call` job
#           names them) are all completed, each success or skipped, one at least a success. Any API error: the gate runs.
# A squash merge of an up-to-date PR has the tree its PR run tested; a PR behind its base does not, and runs in full.
# Env (find): GH_TOKEN (actions: read, contents: read), GH_REPO, EVENT_NAME, GITHUB_REF, GITHUB_SHA, DEFAULT_BRANCH;
# for a pull_request, BASE (the base commit) and HEAD_REF (the head branch) too (the PR head is the merge's 2nd parent). Never writes to GitHub.
set -uo pipefail

mode=${1:?usage: kskill-tested-tree.sh record|find}
out=${GITHUB_OUTPUT:-/dev/stdout}
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
tree=$(git rev-parse 'HEAD^{tree}' 2>/dev/null) || tree=""

if [ "$mode" = record ]; then
  [ -n "$tree" ] || { echo "::error::No checked-out tree to record."; exit 1; }
  file="${RUNNER_TEMP:-/tmp}/kskill-tested-tree.txt"
  printf 'tree %s\ncommit %s\n' "$tree" "$(git rev-parse HEAD)" > "$file"
  { echo "tree=$tree"; echo "file=$file"; } >> "$out"
  echo "Tested tree $tree (artifact kskill-tested-tree-$tree)."
  exit 0
fi
[ "$mode" = find ] || { echo "::error::usage: kskill-tested-tree.sh record|find" >&2; exit 64; }

full() { echo "The gate runs in full: $1."; echo "reused=false" >> "$out"; exit 0; }
[ -n "$tree" ] || full "no checked-out tree"
lookup=$tree; what="this tree"
case "${EVENT_NAME:-}" in
  push)
    [ -n "${DEFAULT_BRANCH:-}" ] || full "no default branch known"
    if [ "${GITHUB_REF:-}" = "refs/heads/$DEFAULT_BRANCH" ]; then :
    elif [[ "${GITHUB_REF:-}" =~ ^refs/tags/v[0-9] ]]; then
      [[ "${GITHUB_SHA:-}" =~ ^[0-9a-f]{40}$ ]] || full "no tagged commit known"
      status=$(gh api "repos/$GH_REPO/compare/$DEFAULT_BRANCH...$GITHUB_SHA" --jq .status 2>/dev/null) ||
        full "the tagged commit's place is unreadable"
      [ "$status" = identical ] || [ "$status" = behind ] ||
        full "the tagged commit is not on $DEFAULT_BRANCH ($status)"
    else
      full "only a push to the default branch or of a version tag reuses a PR run (${GITHUB_REF:-?})"
    fi ;;
  pull_request)
    [[ "${HEAD_REF:-}" == release-please--* ]] || full "a pull request reuses a run only as release-please's release PR"
    [[ "${BASE:-}" =~ ^[0-9a-f]{40}$ ]] || full "no base commit known"
    parents=$(git cat-file -p HEAD 2>/dev/null | sed -n 's/^parent //p')
    [ "$(sed -n 1p <<<"$parents")" = "$BASE" ] || full "the checkout is not the PR merged into its base $BASE"
    head=$(sed -n 2p <<<"$parents")
    [[ "$head" =~ ^[0-9a-f]{40}$ ]] || full "the checkout is not a merge of the PR"
    files=$(gh api "repos/$GH_REPO/compare/$BASE...$head" 2>/dev/null | bash "$(dirname "$0")/kskill-pr-files.sh") ||
      full "the PR's files are unreadable"
    if [ -z "$files" ] || grep -qvE '^(notes|version)'$'\t' <<<"$files"; then
      full "the release PR changes more than release notes and versions"
    fi
    lookup=$(gh api "repos/$GH_REPO/git/commits/$BASE" --jq .tree.sha 2>/dev/null) || full "the base's tree is unreadable"
    [[ "$lookup" =~ ^[0-9a-f]{40}$ ]] || full "the base's tree is unreadable"
    what="its base's tree (the release PR changes release notes and versions only)" ;;
  *) full "a ${EVENT_NAME:-?} run never reuses a PR run" ;;
esac
ids=$(gh api "repos/$GH_REPO/actions/artifacts?name=kskill-tested-tree-$lookup&per_page=30" \
  --jq '[.artifacts[] | select(.expired | not) | .workflow_run.id] | unique | reverse | .[]' 2>/dev/null) ||
  full "the artifacts are unreadable"
[ -n "$ids" ] || full "no Kheona Skill · PR run tested tree $lookup"
for id in $ids; do
  [[ "$id" =~ ^[0-9]+$ ]] || continue
  run=$(gh api "repos/$GH_REPO/actions/runs/$id" \
    --jq '{event, path, repo: .head_repository.full_name, url: .html_url, pr: (.pull_requests[0].number // "")}' 2>/dev/null) || continue
  [ "$(jq -r .event <<<"$run")" = pull_request ] || continue
  [ "$(jq -r .path <<<"$run")" = .github/workflows/kskill-pr.yml ] || continue
  [ "$(jq -r .repo <<<"$run")" = "$GH_REPO" ] || continue
  ci=$(gh api "repos/$GH_REPO/actions/runs/$id/jobs?per_page=100" \
    --jq '[.jobs[] | select(.name | test("^([^/]+ / )?CI / "))]
      | if length > 0 and all(.status == "completed" and (.conclusion == "success" or .conclusion == "skipped"))
          and any(.conclusion == "success") then "green" else "not green" end' 2>/dev/null) || continue
  [ "$ci" = green ] || continue
  url=$(jq -r .url <<<"$run"); pr=$(jq -r .pr <<<"$run")
  { echo "reused=true"; echo "run=$url"; echo "pr=$pr"; } >> "$out"
  from="Kheona Skill · PR run $url"; [ -z "$pr" ] || from="$from (PR #$pr)"
  echo "Reused: $from passed CI on $what ($lookup): the rest of this gate is skipped." | tee -a "$summary"
  exit 0
done
full "no green Kheona Skill · PR run among those that tested tree $lookup"
