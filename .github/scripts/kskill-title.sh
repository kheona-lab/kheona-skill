#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# A pull request titled fix:, perf: or feat: whose files are all tests, docs or tooling ships nothing, yet its merge
# would open a release: its type is corrected to test:, docs: or chore:. Never a breaking change's (`!`).
# Env: GH_TOKEN (pull requests write), GH_REPO, NUMBER.
set -euo pipefail
title=$(gh api "repos/$GH_REPO/pulls/$NUMBER" --jq .title)
[[ "$title" =~ ^(fix|perf|feat)(\([A-Za-z0-9._/-]+\))?:\ (.+)$ ]] || exit 0
scope=${BASH_REMATCH[2]}; what=${BASH_REMATCH[3]}
[ "$scope" != "(deps)" ] || exit 0
files=$(gh api --paginate "repos/$GH_REPO/pulls/$NUMBER/files?per_page=100" --jq '.[].filename')
[ -n "$files" ] || exit 0
# GitHub lists 3,000 files at most: past that, unknown.
[ "$(wc -l <<<"$files")" -lt 3000 ] || exit 0
tests='(^|/)(tests?|__tests__|integration_test)/|(_test\.dart|\.(test|spec)\.[cm]?[jt]sx?|(^|/)test_[^/]+\.py|_test\.py)$'
docs='^docs/|(^|/)(README|CLAUDE|AGENTS|HISTORY|CONTRIBUTING|SECURITY)\.md$'
tools='^\.(github|claude|husky|vscode)/|(^|/)(stryker|\.?eslint|\.?oxlint|\.?prettier|knip)[^/]*\.(mjs|cjs|js|json)$|^\.gitleaks[^/]*$'
if grep -qvE "$tests|$docs|$tools" <<<"$files"; then exit 0; fi
if grep -qE "$tests" <<<"$files"; then type="test"; elif ! grep -qvE "$docs" <<<"$files"; then type=docs; else type=chore; fi
gh api -X PATCH "repos/$GH_REPO/pulls/$NUMBER" -f title="$type$scope: $what" --jq .title > /dev/null
echo "::notice::Title corrected to $type$scope: this change ships nothing, so it releases nothing."
