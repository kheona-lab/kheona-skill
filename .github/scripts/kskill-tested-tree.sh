# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# The gate runs once per tree: a run whose tree a green `Kheona Skill · PR` run already tested skips the rest of
# its CI. Run by every kskill-ci-* copy's first job, from the repository root.
#   record  (a pull_request run, and a push to the default branch): writes tree=<the checked-out tree>, file=<a small
#           file naming it> and
#           key=kskill-tested-tree-<tree>-<run id>-<attempt> to $GITHUB_OUTPUT; the job saves that file under that key in
#           the Actions cache (free per repository; the artifact quota is the organisation's, and once reached it stored
#           nothing). Only the key is ever read. The PR run's checkout is the PR merged into its base: the tree it tests.
#   find    (every run): writes reused=true|false, and with true run=<url> and pr=<number> (and docs=true for a
#           documentation PR, whose caller still runs the checks that read documentation). Reuses only when every
#           condition holds, else runs the gate in full ("never skip when unsure"). The tree looked up:
#           - a push (a called run's event is its caller's) to the default branch: the checked-out tree;
#           - a push of a version tag (v<digit>...) whose commit is on the default branch: the checked-out tree. A
#             release commit is the squash of its release PR, so its tree is the one that PR's run tested;
#           - a pull_request from release-please (head branch release-please--*) whose checkout is the PR merged into
#             BASE and whose files are release notes and `version` lines only (kskill-pr-files.sh): BASE's tree. The
#             rest of the release PR is the default branch, already tested; a version bump changes no behaviour;
#           - any other pull_request, merged into BASE the same way, that changes only Markdown nothing in the repository
#             reads (kskill-docs-only.mjs): BASE's tree;
#           - anything else (a dispatch, another branch, another PR): none, the gate runs.
#           Then, in a fork's push to its default branch: the entry may also come from the sync that pushed it (`parent`
#           below), a run of .github/workflows/kskill-inbox.yml on the default branch with its sync job. Otherwise:
#           an entry of that tree names a `pull_request` run of .github/workflows/kskill-pr.yml
#           from this repository, and that run's CI jobs (`CI / ...`, `call / CI / ...` as a caller's `call` job
#           names them) are all completed, each success or skipped, one at least a success. A push run of
#           .github/workflows/kskill-main.yml on the default branch counts the same: it runs the same gate on the same
#           tree, every repository check included. All it leaves out is a Flutter app's iOS packages job, which a PR runs
#           when it changes what that job reads: neither a release PR nor a documentation PR does, and a tag's delivery
#           resolves the packages itself. Any API error: the gate runs.
#   parent <ref>  (a fork's upstream sync, before it pushes the parent's commits): the same lookup in the PARENT, with
#           GH_REPO the parent and GH_TOKEN one that reads its actions, for <ref>'s tree; reused=true comes with tree=,
#           file= and key= as `record` writes them, and the sync saves them: the same commit is not tested once per fork.
# A squash merge of an up-to-date PR has the tree its PR run tested; a PR behind its base does not, and runs in full.
# Env (find): GH_TOKEN (actions: read, contents: read), GH_REPO, EVENT_NAME, GITHUB_REF, GITHUB_SHA, DEFAULT_BRANCH;
# for a pull_request, BASE (the base commit) and HEAD_REF (the head branch) too (the PR head is the merge's 2nd parent). Never writes to GitHub.
set -uo pipefail

mode=${1:?usage: kskill-tested-tree.sh record|find|parent <ref>}
out=${GITHUB_OUTPUT:-/dev/stdout}
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
ref=HEAD; [ "$mode" != parent ] || ref=${2:?usage: kskill-tested-tree.sh parent <ref>}
tree=$(git rev-parse "$ref^{tree}" 2>/dev/null) || tree=""
record() { # the file that names a tested tree and the cache key to save it under
  local file="${RUNNER_TEMP:-/tmp}/kskill-tested-tree.txt"
  printf 'tree %s\ncommit %s\n' "$tree" "$(git rev-parse "$ref")" > "$file"
  { echo "tree=$tree"; echo "file=$file"; echo "key=kskill-tested-tree-$tree-${GITHUB_RUN_ID:-0}-${GITHUB_RUN_ATTEMPT:-1}"; } >> "$out"
}

if [ "$mode" = record ]; then
  [ -n "$tree" ] || { echo "::error::No checked-out tree to record."; exit 1; }
  record
  echo "Tested tree $tree."
  exit 0
fi
[ "$mode" = find ] || [ "$mode" = parent ] || { echo "::error::usage: kskill-tested-tree.sh record|find|parent <ref>" >&2; exit 64; }

full() { echo "The gate runs in full: $1."; echo "reused=false" >> "$out"; exit 0; }
[ -n "$tree" ] || full "no checked-out tree"
lookup=$tree; what="this tree"; sync=false; docs=false
case "$([ "$mode" = parent ] && echo parent || echo "${EVENT_NAME:-}")" in
  parent) ;;
  push)
    [ -n "${DEFAULT_BRANCH:-}" ] || full "no default branch known"
    if [ "${GITHUB_REF:-}" = "refs/heads/$DEFAULT_BRANCH" ]; then sync=true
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
    [[ "${BASE:-}" =~ ^[0-9a-f]{40}$ ]] || full "no base commit known"
    parents=$(git cat-file -p HEAD 2>/dev/null | sed -n 's/^parent //p')
    [ "$(sed -n 1p <<<"$parents")" = "$BASE" ] || full "the checkout is not the PR merged into its base $BASE"
    head=$(sed -n 2p <<<"$parents")
    [[ "$head" =~ ^[0-9a-f]{40}$ ]] || full "the checkout is not a merge of the PR"
    compare=$(gh api "repos/$GH_REPO/compare/$BASE...$head" 2>/dev/null) || full "the PR's files are unreadable"
    if [[ "${HEAD_REF:-}" == release-please--* ]]; then
      files=$(bash "$(dirname "$0")/kskill-pr-files.sh" <<<"$compare") || full "the PR's files are unreadable"
      if [ -z "$files" ] || grep -qvE '^(notes|version)'$'\t' <<<"$files"; then
        full "the release PR changes more than release notes and versions"
      fi
      what="its base's tree (the release PR changes release notes and versions only)"
    else
      why=$(node "$(dirname "$0")/kskill-docs-only.mjs" <<<"$compare" 2>/dev/null) || full "not a documentation PR: ${why:-unreadable}"
      docs=true; what="its base's tree (this PR changes documentation only)"
    fi
    lookup=$(gh api "repos/$GH_REPO/git/commits/$BASE" --jq .tree.sha 2>/dev/null) || full "the base's tree is unreadable"
    [[ "$lookup" =~ ^[0-9a-f]{40}$ ]] || full "the base's tree is unreadable" ;;
  *) full "a ${EVENT_NAME:-?} run never reuses a PR run" ;;
esac
ids=$(gh api "repos/$GH_REPO/actions/caches?key=kskill-tested-tree-$lookup-&per_page=30" \
  --jq '[.actions_caches[].key | capture("^kskill-tested-tree-[0-9a-f]{40}-(?<id>[0-9]+)-[0-9]+$").id | tonumber] | unique | reverse | .[]' 2>/dev/null) ||
  full "the caches are unreadable"
[ -n "$ids" ] || full "no Kheona Skill · PR or Main run tested tree $lookup"
for id in $ids; do
  [[ "$id" =~ ^[0-9]+$ ]] && [ "$id" != "${GITHUB_RUN_ID:-}" ] || continue
  run=$(gh api "repos/$GH_REPO/actions/runs/$id" \
    --jq '{event, path, repo: .head_repository.full_name, branch: .head_branch, url: .html_url, pr: (.pull_requests[0].number // "")}' 2>/dev/null) || continue
  # The parent's result, recorded by this fork's own sync just before its push.
  if [ "$sync" = true ] && jq -e --arg r "$GH_REPO" --arg b "$DEFAULT_BRANCH" '.path == ".github/workflows/kskill-inbox.yml"
      and (.event == "repository_dispatch" or .event == "workflow_dispatch") and .repo == $r and .branch == $b' <<<"$run" >/dev/null; then
    gh api "repos/$GH_REPO/actions/runs/$id/jobs?per_page=100" \
      --jq 'any(.jobs[]; (.name | test("^([^/]+ / )*Merge the parent into the sync branch$")) and .conclusion != "skipped")' 2>/dev/null | grep -qx true || continue
    url=$(jq -r .url <<<"$run")
    { echo "reused=true"; echo "run=$url"; echo "pr="; } >> "$out"
    echo "Reused: the parent's CI passed this very tree ($lookup), as the sync $url recorded: the rest of this gate is skipped." | tee -a "$summary"
    exit 0
  fi
  case "$(jq -r '"\(.event) \(.path)"' <<<"$run")" in
    "pull_request .github/workflows/kskill-pr.yml") by="PR" ;;
    "push .github/workflows/kskill-main.yml") by="Main"; [ "$(jq -r .branch <<<"$run")" = "${DEFAULT_BRANCH:-main}" ] || continue ;;
    *) continue ;;
  esac
  [ "$(jq -r .repo <<<"$run")" = "$GH_REPO" ] || continue
  ci=$(gh api "repos/$GH_REPO/actions/runs/$id/jobs?per_page=100" \
    --jq '[.jobs[] | select(.name | test("^([^/]+ / )?CI / "))]
      | if length > 0 and all(.status == "completed" and (.conclusion == "success" or .conclusion == "skipped"))
          and any(.conclusion == "success") then "green" else "not green" end' 2>/dev/null) || continue
  [ "$ci" = green ] || continue
  url=$(jq -r .url <<<"$run"); pr=$(jq -r .pr <<<"$run")
  { echo "reused=true"; echo "run=$url"; echo "pr=$pr"; } >> "$out"
  [ "$docs" = false ] || echo "docs=true" >> "$out"
  if [ "$mode" = parent ]; then record; echo "The parent's $url passed CI on this tree ($lookup)."; exit 0; fi
  from="Kheona Skill · $by run $url"; [ -z "$pr" ] || from="$from (PR #$pr)"
  left="the rest of this gate is skipped"; [ "$docs" = false ] || left="only the checks that read documentation run"
  echo "Reused: $from passed CI on $what ($lookup): $left." | tee -a "$summary"
  exit 0
done
full "no green run among those that tested tree $lookup"
