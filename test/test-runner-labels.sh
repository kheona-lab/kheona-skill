#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Which jobs a self-hosted runner may take: the iOS check may leave GitHub's Mac, the iOS delivery never does.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); cd "$HERE" || exit 64
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
y() { ruby -ryaml -e 'w = YAML.load_file(ARGV[0]); puts eval(ARGV[1])' "$1" "$2"; }
CI=.github/workflows/kskill-ci-flutter.yml DELIVER=.github/workflows/kskill-deliver-flutter.yml

check "iOS packages: KSKILL_RUNNER_MACOS, else macos-26" "$(y $CI 'w["jobs"]["ios-packages"]["runs-on"]')" \
  "^\\\$\{\{ vars\.KSKILL_RUNNER_MACOS \|\| 'macos-[0-9]+' \}\}$"
xcode=$(y $CI 'w["jobs"]["ios-packages"]["steps"].find { |s| s["name"] == "Select Xcode" }["run"]')
check "iOS packages: Xcode through DEVELOPER_DIR" "$xcode" 'DEVELOPER_DIR=.*>> "\$GITHUB_ENV"'
check "iOS packages: no sudo (a self-hosted Mac has none to give)" "$(grep -c sudo <<<"$xcode")" '^0$'
check "iOS delivery: never on a self-hosted runner" "$(y $DELIVER 'w["jobs"]["ios"]["runs-on"]' | grep -c 'vars\.')" '^0$'
check "only the iOS check reads KSKILL_RUNNER_MACOS" \
  "$(grep -l KSKILL_RUNNER_MACOS .github/workflows/*.yml | tr '\n' ' ')" '^\.github/workflows/kskill-ci-flutter\.yml $'

echo "$pass passed, $failed failed"; [ "$failed" = 0 ]
