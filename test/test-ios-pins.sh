#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-ios-pins.sh against a real clone: the pins Xcode wrote reach the branch;
# anything else in the patch, a branch that moved and a second rewrite in a row push nothing.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); S="$HERE/.github/scripts/kskill-ios-pins.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.com; git config --global init.defaultBranch main
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
PINS=ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved
fresh() { # a new origin and its clone on branch renovate/x, in $T/$1
  git init -q --bare "$T/$1.git"; git init -q "$T/$1"; cd "$T/$1" || exit 1
  mkdir -p "$(dirname $PINS)" lib; echo '{"version":"1.0.0"}' > $PINS; echo 'code' > lib/main.dart
  git add -A; git commit -qm init; git switch -qc renovate/x; git remote add origin "$T/$1.git"; git push -q origin renovate/x
}
run() { HEAD_REF=renovate/x HEAD_SHA=${1:-$(git rev-parse HEAD)} bash "$S" "$T/p.patch" 2>&1; echo "rc=$?"; }
remote() { git -C "$T/$1.git" log -1 --format='%s|%ae' renovate/x; }

fresh ok; echo '{"version":"2.0.0"}' > $PINS; git diff --binary > "$T/p.patch"; git checkout -q -- .
check "the pins are committed" "$(run)" 'rc=0'
check "... and pushed as the author Renovate ignores" "$(remote ok)" '^chore\(ios\): Swift package pins.*github-actions\[bot\]@'
check "... with what Xcode wrote" "$(git -C "$T/ok.git" show renovate/x:$PINS)" '2\.0\.0'
echo '{"version":"3.0.0"}' > $PINS; git diff --binary > "$T/p.patch"; git checkout -q -- .
check "a second rewrite in a row is a loop: refused" "$(run)" 'not stable.*rc=1'
check "... nothing pushed" "$(git -C "$T/ok.git" show renovate/x:$PINS)" '2\.0\.0'

fresh other; echo evil > lib/main.dart; echo '{"version":"2.0.0"}' > $PINS; git diff --binary > "$T/p.patch"; git checkout -q -- .
check "a patch touching the code is refused" "$(run)" 'touches lib/main\.dart.*rc=1'
check "... nothing pushed" "$(remote other)" '^init'

fresh added; mkdir -p ios/x; ln -s /etc/hosts ios/x/Package.resolved; git add -A; git diff --cached --binary > "$T/p.patch"; git reset -q --hard
check "a file the branch does not track is refused" "$(run)" 'not a tracked regular file.*rc=1'

fresh moved; echo '{"version":"2.0.0"}' > $PINS; git diff --binary > "$T/p.patch"; git checkout -q -- .
check "a branch that moved since CI: nothing to do" "$(run 0000000000000000000000000000000000000000)" 'moved since CI.*rc=0'
check "... nothing pushed" "$(remote moved)" '^init'
echo "ios-pins: $pass passed, $failed failed"; [ "$failed" = 0 ]
