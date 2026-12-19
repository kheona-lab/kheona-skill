# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Decides whether a Flutter app's macOS iOS-packages job runs (macOS bills at 10x). Run from the repository's root (a
# sparse checkout will do: ios/ is looked up in the commit's tree). Prints `run=true|false` and `xcode=<version>`, for
# $GITHUB_OUTPUT. Runs only on a pull request that changes pubspec.lock, ios/, or pubspec.yaml beyond its version
# line (kskill-pr-files.sh), in an app with ios/ (or .kheona.json workflows.ci.iosPackages true). Any other event:
# false (a tag is covered by the delivery's own iOS lane). Then skipped when a green iOS-packages job already resolved
# the same inputs (kskill-ios-key.sh: an Actions cache entry under that key, which the job saves): a PR that changed
# pubspec.lock once pays for macOS once, not on every later push. Listing the caches needs actions: read.
# Env: EVENT_NAME, and on a pull request GH_REPO, BASE, HEAD (gh calls GitHub's compare), KSKILL_HOME.
# Used by kskill-pr.yml's first job and kskill-ci-flutter.yml's iOS plan (a caller that decided nothing).
set -euo pipefail

cfg='{}'
if [ -f .kheona.json ]; then
  cfg=$(jq -c . .kheona.json) || { echo "::error file=.kheona.json::not valid JSON" >&2; exit 1; }
fi
# not `// null`: jq's `//` treats false as missing.
enabled=$(jq -r '.workflows.ci.iosPackages | if . == null then "null" else tostring end' <<<"$cfg")
if [ "$enabled" = null ]; then
  if [ -d ios ] || git ls-tree -d --name-only HEAD ios 2>/dev/null | grep -qx ios; then enabled=true; else enabled=false; fi
fi
xcode=$(jq -r '.workflows.cd.ios.xcode // ""' <<<"$cfg")
[[ -z "$xcode" || "$xcode" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "::error file=.kheona.json::workflows.cd.ios.xcode must be a version, got '$xcode'." >&2; exit 1; }
run=false
if [ "$enabled" != true ]; then
  echo "iOS packages: off (no ios/ or workflows.ci.iosPackages is false)." >&2
elif [ "${EVENT_NAME:-}" != pull_request ]; then
  echo "iOS packages: pull requests only (the delivery resolves on a tag)." >&2
else
  # A pubspec.yaml whose only change is its `version:` line (release-please's release PR) resolves no package.
  if files=$(gh api "repos/$GH_REPO/compare/$BASE...$HEAD" | bash "$KSKILL_HOME/.github/scripts/kskill-pr-files.sh"); then
    if grep -qx MANY <<<"$files" || grep -qE $'^(code\tpubspec\\.yaml|[a-z]+\t(pubspec\\.lock|ios/.*))$' <<<"$files"; then run=true; fi
  else
    echo "::warning::Could not list the PR's files: resolving anyway." >&2; run=true
  fi
  [ "$run" = true ] || echo "iOS packages: this PR changes no pubspec.lock or ios/ file, nor pubspec.yaml beyond its version." >&2
  if [ "$run" = true ]; then
    key=$(bash "$KSKILL_HOME/.github/scripts/kskill-ios-key.sh")
    if n=$(gh api "repos/$GH_REPO/actions/caches?key=$key" --jq '.total_count'); then
      if [ "${n:-0}" -gt 0 ]; then
        run=false; echo "iOS packages: these iOS inputs already resolved green ($key): skipped." >&2
      fi
    else
      echo "::warning::Could not look up earlier iOS packages results: resolving anyway." >&2
    fi
  fi
fi
echo "run=$run"
echo "xcode=$xcode"
