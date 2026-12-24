# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Whether the Node gate checks the repository's Tauri app (.kheona.json workflows.ci.tauri, its folder): compiling it
# takes minutes, so a pull request does it only when it changes a file of that folder. Any other event, or a pull
# request whose files cannot be listed, always does.
#
# Usage, from the repository root: bash .github/scripts/kskill-tauri-plan.sh <folder>   prints run=true|false
# Environment: EVENT_NAME, GH_TOKEN, GH_REPO, BASE, HEAD, KSKILL_HOME.
set -euo pipefail

folder="${1:?usage: kskill-tauri-plan.sh <folder>}"
run=true
if [ "${EVENT_NAME:-}" = pull_request ]; then
  if files=$(gh api "repos/$GH_REPO/compare/$BASE...$HEAD" | bash "$KSKILL_HOME/.github/scripts/kskill-pr-files.sh"); then
    run=false
    while IFS=$'\t' read -r kind file; do
      if [ "$kind" = MANY ] || [[ "$file" == "$folder"/* ]]; then run=true; fi
    done <<<"$files"
  else
    echo "::warning::Could not list the PR's files: checking the Tauri app anyway." >&2
  fi
fi
echo "run=$run"
