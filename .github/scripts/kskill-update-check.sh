#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# A kheona-skill update (branch renovate/kheona-skill) checked without Claude, for a repository that follows a canary
# (scripts/kskill-canary-rules.sh). Every line must hold, else the reason is printed and Claude reviews as before:
#   - the PR body names the version the canary of this stack merged, and the callers name that same version, newer than
#     the base's, from the same repository;
#   - the commit they pin is that version's tag, and the commit this very workflow runs from;
#   - the PR's tree is, to the byte and the file mode, its base with nothing but: the callers and renovate.json's preset
#     written by this version's generator, and the `kheona-skill` npm entry of package.json and package-lock.json moved
#     from the old version and commit to the new.
# Nothing of the PR runs: its files are read as git objects.
# Usage: kskill-update-check.sh <base ref> <head ref>, from the repository's clone, both refs present with their history
# Env: GH_TOKEN, GH_REPO, NUMBER, KSKILL_REPO; RUNNING (tests only): the commit this version of kheona-skill runs at, else the
#      name of its directory, where the runner downloaded it (_actions/owner/repo/<sha>).
# Writes result=<the review's JSON, verdict ok> and version=<vX.Y.Z> to $GITHUB_OUTPUT when it holds. Always exits 0.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/../.." && pwd)
out=${GITHUB_OUTPUT:-/dev/stdout}
RUNNING=${RUNNING:-$(basename "$HERE")}
review() { echo "Not checked by rule, Claude reviews: $1." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT

proven=$(gh pr view "$NUMBER" --json body --jq .body 2>/dev/null | tr -d '\r' | sed -nE 's/^Canary: (v[0-9]+\.[0-9]+\.[0-9]+) .*/\1/p' | head -n 1)
[ -n "$proven" ] || review "no canary merged this version"
base=$(git merge-base "$1" "$2" 2>/dev/null) || review "no common base"

pr=.github/workflows/kskill-pr.yml
pin() { git show "$1:$pr" 2>/dev/null | sed -nE 's|^ +uses: ([^/ ]+/[^/ ]+)/\.github/workflows/kskill-pr\.yml@([0-9a-f]{40}) # (v[0-9]+\.[0-9]+\.[0-9]+)$|\1 \2 \3|p' | head -n 1; }
read -r old_self old_sha old <<<"$(pin "$base")"
read -r self sha version <<<"$(pin "$2")"
[ -n "${old:-}" ] && [ -n "${version:-}" ] || review "the version is unreadable on one side"
[ "$self" = "$old_self" ] && [ "$self" = "${KSKILL_REPO:-}" ] || review "the callers call another repository"
[ "$version" = "$proven" ] || review "the canary merged $proven, this PR moves to $version"
{ [ "$old" != "$version" ] && [ "$(printf '%s\n%s\n' "$old" "$version" | sort -V | head -n 1)" = "$old" ]; } || review "$version is not newer than $old"
tagged=$(gh api "repos/$self/commits/tags/$version" --jq .sha 2>/dev/null) || tagged=""
[ "$sha" = "$tagged" ] || review "$version is commit ${tagged:-unknown}, the callers pin $sha"
[ "$sha" = "$RUNNING" ] || review "this workflow runs from $RUNNING, not $sha"

# The expected tree, built in an index and a folder of its own.
export GIT_INDEX_FILE="$T/index"
mkdir "$T/tree"
{ git read-tree "$base" && git checkout-index --all --prefix="$T/tree/"; } || review "the base is unreadable"
node "$HERE/scripts/kskill-callers.mjs" write --repo "$T/tree" --self "$self" --sha "$sha" --version "$version" > /dev/null || review "the generator failed"
SELF=$self OLD=$old NEW=$version OLD_SHA=$old_sha SHA=$sha DIR="$T/tree" node -e '
  const { existsSync, readFileSync, writeFileSync } = require("node:fs");
  const { SELF, OLD, NEW, OLD_SHA, SHA, DIR } = process.env;
  for (const f of ["package.json", "package-lock.json"]) {
    const p = `${DIR}/${f}`;
    if (!existsSync(p)) continue;
    // The first reference is the root one (npm writes packages[""] first); a library folder may name one too, and keeps it.
    writeFileSync(p, readFileSync(p, "utf8")
      .replace(`"kheona-skill": "github:${SELF}#${OLD}"`, `"kheona-skill": "github:${SELF}#${NEW}"`)
      .replace(/^    "node_modules\/kheona-skill": \{\n[^}]*/m, (e) => e.replace(`github.com/${SELF}.git#${OLD_SHA}"`, `github.com/${SELF}.git#${SHA}"`)));
  }' || review "the npm entry could not be moved"
for f in .github/workflows renovate.json package.json package-lock.json; do
  [ ! -e "$T/tree/$f" ] || git --work-tree="$T/tree" add --force --all -- ":(top)$f" || review "the expected tree could not be written"
done
want=$(git write-tree) || review "the expected tree could not be written"
if [ "$want" != "$(git rev-parse "$2^{tree}")" ]; then
  review "it differs from what $version generates ($(git diff --name-only "$want" "$2" | head -n 5 | paste -sd, - | sed 's/,/, /g'))"
fi
echo "Checked by rule: $self $old → $version, its tag's commit, the callers as it generates them, nothing else changed." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
{ echo "version=$version"; echo 'result={"verdict":"ok","findings":[]}'; } >> "$out"
