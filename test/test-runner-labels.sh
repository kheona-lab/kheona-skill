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

# The short jobs go to KSKILL_RUNNER_LINUX_SMALL, else where every Linux job goes; the ones that build or test never do.
W="$HERE/.github/workflows"
for j in pr:title pr:checks pr:review pr:dist-commit pr:merge ci:stack main:stack main:repair main:release pr:repair deploy:repair inbox-repair:collect inbox-repair:publish deploy:plan deploy:image deploy:custom deliver-flutter:config release-please:release \
  inbox-bump-lib:bump-lib-plan inbox-sync-upstream:sync-upstream inbox-mutation:mutation-setup inbox-refresh-flutter:refresh-flutter-plan sentry-triage:collect sentry-triage:publish guard:recheck renovate:plan ci-packages:plan ci-flutter:ios-plan; do
  check "small runner: $j" "$(y "$W/kskill-${j%%:*}.yml" "w['jobs']['${j##*:}']['runs-on']")" "KSKILL_RUNNER_LINUX_SMALL \\|\\| vars.KSKILL_RUNNER_LINUX \\|\\| 'ubuntu-26.04'"
done
for j in ci-node:checks ci-node:tauri ci-flutter:verify inbox-bump-lib:bump-lib inbox-mutation:mutation pr:dist-build; do
  check "never the small runner: $j" "$(y "$W/kskill-${j%%:*}.yml" "w['jobs']['${j##*:}']['runs-on']")" "^\\$\\{\\{ vars.KSKILL_RUNNER_LINUX \\|\\|"
done

# A library bump: installed as the gate installs, and its PR ready (or a draft) before the push whose run merges it.
for j in bump-lib bump-lib-flutter; do
  s=$(y "$W/kskill-inbox-bump-lib.yml" "w['jobs']['$j']['steps'].map{|x| x['run'].to_s}.find{|r| r.include?('gh pr ready')}")
  check "$j: ready before the push" "$(grep -nE 'gh pr ready|push --force' <<<"$s" | head -1)" 'gh pr ready'
done
check "bump-lib: npm ci before the build" "$(y "$W/kskill-inbox-bump-lib.yml" "w['jobs']['bump-lib']['steps'].find{|x| x['id']=='verify'}['run']")" 'npm ci && npm run build'

echo "$pass passed, $failed failed"; [ "$failed" = 0 ]
