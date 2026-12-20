# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Runs a Flutter app's repository checks (.kheona.json workflows.ci.checks), from the repository's root. Each entry is a
# command, or {"run": "<command>", "paths": ["<pattern>", ...]}: with `paths`, a pull request runs it only when it
# changes a file matching one of them (bash patterns, `*` crossing `/`: "web/*", "pubspec.lock", "lib/**/web_*.dart").
# Any other event, a PR of 300 files or more, or a file list GitHub would not give: every check runs (never "unsure →
# skip"). Exits 1 when a check that ran failed, after running them all.
# Env: CHECKS (the JSON array), EVENT_NAME, and on a pull request GH_REPO, BASE, HEAD (gh calls GitHub's compare),
# KSKILL_HOME. Used by kskill-ci-flutter.yml.
set -uo pipefail

jq -e 'type == "array" and all(.[]; type == "string" or (type == "object" and (.run | type) == "string" and ((.paths // []) | type == "array" and all(.[]; type == "string"))))' <<<"$CHECKS" >/dev/null || {
  echo "::error file=.kheona.json::workflows.ci.checks: each entry is a command or {\"run\": \"<command>\", \"paths\": [\"<pattern>\"]}."
  exit 1
}

files="" listed=false
if [ "${EVENT_NAME:-}" = pull_request ] && jq -e 'any(.[]; type == "object" and has("paths"))' <<<"$CHECKS" >/dev/null; then
  if files=$(gh api "repos/$GH_REPO/compare/$BASE...$HEAD" | bash "$KSKILL_HOME/.github/scripts/kskill-pr-files.sh") && ! grep -qx MANY <<<"$files"; then
    files=$(cut -f2 <<<"$files"); listed=true
  else
    echo "::warning::Could not list the PR's files: every repository check runs."
  fi
fi

matches() { # matches <check JSON>: does a changed file match one of its paths?
  local pattern f
  while IFS= read -r pattern; do
    while IFS= read -r f; do
      # shellcheck disable=SC2053 # why: $pattern is a glob on purpose
      [ -n "$f" ] && [[ $f == $pattern ]] && return 0
    done <<<"$files"
  done < <(jq -r '.paths[]' <<<"$1")
  return 1
}

status=0
while IFS= read -r check; do
  cmd=$(jq -r 'if type == "object" then .run else . end' <<<"$check")
  if [ "$listed" = true ] && [ "$(jq -r 'type == "object" and has("paths")' <<<"$check")" = true ] && ! matches "$check"; then
    echo "Skipped, no changed file matches its paths: $cmd"
    continue
  fi
  echo "::group::$cmd"
  bash -c "$cmd" || { echo "::error::Repository check failed: $cmd"; status=1; }
  echo "::endgroup::"
done < <(jq -c '.[]' <<<"$CHECKS")
exit "$status"
