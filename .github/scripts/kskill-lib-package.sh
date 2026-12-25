#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# A library named in package.json by a GitHub repository and a commit ("github:owner/lib#<sha>", "owner/lib#<sha>",
# git+ssh or git+https), instead of a submodule. The library commits its build.
#
# Usage: kskill-lib-package.sh uses <owner/name> [package.json]   exit 0 when a dependency is that repository, else 1
#        kskill-lib-package.sh move                               from the repository root: package.json and
#            package-lock.json go to the commit of the release TAG of LIB_REPO. Writes name=, tag=, from= (the version
#            the lockfile held, else "unknown"), same_major= and current= (already there) to $GITHUB_OUTPUT.
#            Never commits. No install script runs. PACKAGES_TOKEN reaches git through this process's GIT_CONFIG_* only.
# Env (move): LIB_REPO (owner/name), TAG (vX.Y.Z or <component>-vX.Y.Z), GH_TOKEN (reads LIB_REPO), PACKAGES_TOKEN.
set -euo pipefail

# <dependency name><TAB><spec> of the dependency that is repository $1 in file $2; nothing when none.
find_dep() {
  jq -r --arg want "$1" '
    [(.dependencies // {}), (.devDependencies // {}), (.optionalDependencies // {})] | map(to_entries[]) | .[]
    | select((.value | tostring | ascii_downcase
        | capture("^(github:|git\\+ssh://git@github\\.com/|git\\+https://github\\.com/|https://github\\.com/)?(?<r>[a-z0-9-]+/[a-z0-9._-]+?)(\\.git)?(#.*)?$").r) == ($want | ascii_downcase))
    | "\(.key)\t\(.value)"' "$2" 2>/dev/null | head -n 1
}

case "${1:-}" in
  uses)
    [ -n "${2:-}" ] || { echo "kskill-lib-package.sh: uses needs owner/name" >&2; exit 64; }
    [ -n "$(find_dep "$2" "${3:-package.json}")" ]; exit ;;
  move) ;;
  *) echo "usage: kskill-lib-package.sh uses <owner/name> [package.json] | move" >&2; exit 64 ;;
esac

: "${LIB_REPO:?LIB_REPO, the library repository, is not set}" "${TAG:?TAG, the release tag, is not set}"
token=${PACKAGES_TOKEN:-}; unset PACKAGES_TOKEN
out=${GITHUB_OUTPUT:-/dev/null}
fail() { echo "::error::$1" >&2; exit 1; }
[[ "$TAG" =~ ^([A-Za-z0-9._-]+-)?v([0-9]+)\.[0-9]+\.[0-9]+$ ]] || fail "Unexpected release tag [$TAG]: vX.Y.Z or <component>-vX.Y.Z."
major=${BASH_REMATCH[2]}
[ -f package-lock.json ] || fail "No package-lock.json: this job moves it with package.json."
found=$(find_dep "$LIB_REPO" package.json)
[ -n "$found" ] || fail "No dependency of package.json is $LIB_REPO: nothing to move."
name=${found%%$'\t'*}; spec=${found#*$'\t'}
sha=$(gh api "repos/$LIB_REPO/commits/$TAG" --jq .sha) || fail "$LIB_REPO has no tag $TAG."
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || fail "$LIB_REPO $TAG: not a commit."

locked() { jq -r --arg k "node_modules/$name" ".packages[\$k].$1 // empty" package-lock.json; }
from=$(locked version); from=${from:-unknown}
same_major=false; [ "${from%%.*}" != "$major" ] || same_major=true
{ echo "name=$name"; echo "tag=$TAG"; echo "from=$from"; echo "same_major=$same_major"; } >> "$out"
if [ "${spec#*#}" = "$sha" ]; then echo "$name is already at $TAG."; echo "current=true" >> "$out"; exit 0; fi

# The one string changes, the file's formatting stays.
SPEC=$spec NEW="${spec%%#*}#$sha" node -e '
  const { readFileSync, writeFileSync } = require("node:fs");
  const parts = readFileSync("package.json", "utf8").split(JSON.stringify(process.env.SPEC));
  if (parts.length !== 2) { console.error("::error::package.json names " + process.env.SPEC + " " + (parts.length - 1) + " times: one expected."); process.exit(1); }
  writeFileSync("package.json", parts.join(JSON.stringify(process.env.NEW)));'

if [ -n "$token" ]; then
  # As kskill-npm-ci.sh: every form of github.com, no credential helper, no global configuration.
  base="url.https://x-access-token:${token}@github.com/.insteadOf"
  export GIT_CONFIG_COUNT=4 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
    GIT_CONFIG_KEY_0="$base" GIT_CONFIG_VALUE_0='git@github.com:' \
    GIT_CONFIG_KEY_1="$base" GIT_CONFIG_VALUE_1='ssh://git@github.com/' \
    GIT_CONFIG_KEY_2="$base" GIT_CONFIG_VALUE_2='https://github.com/' \
    GIT_CONFIG_KEY_3=credential.helper GIT_CONFIG_VALUE_3=
fi
npm install --package-lock-only --ignore-scripts --no-audit --no-fund
[[ "$(locked resolved)" == *"#$sha" ]] || fail "package-lock.json does not hold $name at $sha."
if [ -n "$token" ] && grep -qF "$token" package.json package-lock.json; then fail "A credential reached package.json or package-lock.json."; fi
echo "current=false" >> "$out"
echo "Moving $name ($LIB_REPO) from $from to $TAG." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
