# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Classifies a pull request's files from GitHub's compare JSON (`gh api repos/<repo>/compare/<base>...<head>`) on
# stdin. One line per file, `<kind><TAB><path>`:
#   notes    the release notes release-please writes: any CHANGELOG.md, .release-please-manifest.json
#   version  every changed line sets a `version` key and nothing else (`version: 1.2.3+4`, `"version": "1.2.3",`):
#            the bump release-please makes in pubspec.yaml, package.json, package-lock.json's root
#   code     anything else, a file GitHub shows no patch for included (binary, too large): never "unsure → version"
# A compare listing 300 files or more (GitHub's cap) prints the single line `MANY`: the list is incomplete.
# Used by kskill-tested-tree.sh (a release PR reuses its base's green run) and kskill-ci-flutter.yml's iOS plan (a
# version bump in pubspec.yaml resolves no Swift package, kskill-ios-plan.sh). Reads stdin only; never calls GitHub.
set -euo pipefail
jq -r '
  def version_only:
    . != null and
    ([splits("\n") | select(test("^[+-]")) | select(test("^(\\+\\+\\+|---) ") | not)] as $lines
      | ($lines | length) > 0
        and all($lines[]; test("^[+-][[:space:]]*\"?version\"?[[:space:]]*:[[:space:]]*\"?[0-9][0-9A-Za-z.+-]*\"?,?[[:space:]]*$")));
  (.files // []) as $f
  | if ($f | length) >= 300 then "MANY"
    else $f[]
      | (if (.filename | test("(^|/)CHANGELOG\\.md$")) or .filename == ".release-please-manifest.json" then "notes"
         elif (.patch | version_only) then "version"
         else "code" end) + "\t" + .filename
    end'
