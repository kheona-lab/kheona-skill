# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Prints the key of what the macOS iOS-packages job resolves: `kskill-ios-packages-<git object id>` of the HEAD commit's
# pubspec.yaml (without its version line), pubspec.lock, the Flutter pin (.fvmrc, .fvm/fvm_config.json), every file
# under ios/, the submodules' commits, and the configured Xcode (workflows.cd.ios.xcode, "default" when unset).
# Reads the commit's tree, not the working tree: a sparse checkout will do. Run from the repository's root.
# A green iOS-packages job saves an empty cache entry under this key (kskill-ci-flutter.yml); kskill-ios-plan.sh skips
# the job when that entry exists, so a PR pays for macOS once per set of iOS inputs, not on every push.
# Used by kskill-ios-plan.sh and kskill-ci-flutter.yml's iOS packages job.
set -euo pipefail

xcode=default
if [ -f .kheona.json ]; then xcode=$(jq -r '.workflows.cd.ios.xcode // "default"' .kheona.json); fi
{
  echo "xcode $xcode"
  if git cat-file -e HEAD:pubspec.yaml 2>/dev/null; then
    echo "pubspec.yaml $(git show HEAD:pubspec.yaml | grep -v '^version:' | git hash-object --stdin)"
  fi
  # Blobs and gitlinks (submodules) with their paths; absent paths print nothing.
  git ls-tree -r HEAD -- pubspec.lock .fvmrc .fvm/fvm_config.json ios
  git ls-tree -r HEAD | awk '$2 == "commit"'
} | git hash-object --stdin | sed "s/^/kskill-ios-packages-/"
