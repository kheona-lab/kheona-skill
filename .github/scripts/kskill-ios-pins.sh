# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Commits the Swift package pins Xcode wrote (a patch the iOS packages job uploaded) to an automation PR's branch and
# pushes it. Usage: kskill-ios-pins.sh <patch>, in a clone of the branch whose origin may push. Env: HEAD_SHA (the commit
# CI tested), HEAD_REF (the branch). Refuses a patch touching anything but a Package.resolved file: it was made in a job
# that ran the PR's code. Stops when the branch moved, or when its last commit already is one of these (Xcode then
# writes different pins each time: a loop, for the doctor to read).
set -euo pipefail

patch=$1
subject="chore(ios): Swift package pins for the dependency update"
if [ "$(git rev-parse HEAD)" != "$HEAD_SHA" ]; then echo "The branch moved since CI ran: the next run decides."; exit 0; fi
if [ "$(git log -1 --format=%s)" = "$subject" ]; then
  echo "::error::Xcode rewrote the pins committed a run ago: the resolution is not stable, nothing pushed."; exit 1
fi
files=$(git apply --numstat -z "$patch" | tr '\0' '\n' | cut -f3)
[ -n "$files" ] || { echo "::error::The patch changes nothing."; exit 1; }
while IFS= read -r f; do
  case "$f" in
    ios/*/Package.resolved | macos/*/Package.resolved) ;;
    *) echo "::error::The patch touches $f, not a Package.resolved file: refused."; exit 1 ;;
  esac
  [ "$(git ls-files -s -- "$f" | cut -d' ' -f1)" = 100644 ] || { echo "::error::$f is not a tracked regular file: refused."; exit 1; }
done <<<"$files"
git apply --index "$patch"
# The author Renovate ignores (gitIgnoredAuthors, renovate/default.json): the branch stays Renovate's to update.
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git commit --quiet -m "$subject"
git push origin "HEAD:$HEAD_REF"
