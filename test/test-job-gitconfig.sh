#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-job-gitconfig.sh, and that every job writing the global git configuration
# runs it first: a self-hosted runner's ~/.gitconfig outlives the job, tokens included.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$HERE/.github/scripts/kskill-job-gitconfig.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
is() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "ok   $1"; else failn=$((failn+1)); echo "FAIL $1 (got \"$2\", expected \"$3\")"; fi; }
unset GIT_CONFIG_GLOBAL

# A home that already holds an earlier job's leftovers.
mkdir -p "$T/home" "$T/tmp"
printf '[credential "https://github.com"]\n\thelper = /gone/helper\n' > "$T/home/.gitconfig"
before=$(cat "$T/home/.gitconfig")
# shellcheck disable=SC1090 # the file the script just wrote
job() { # job <env file> <command>: a later step of the job, with what the script exported
  (export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1; set -a; . "$1"; set +a; cd "$T" && eval "$2")
}
RUNNER_TEMP="$T/tmp" GITHUB_ENV="$T/env1" bash "$SCRIPT"; is "exit 0" "$?" 0
job "$T/env1" 'git config --global url."https://x-access-token:tok@github.com/o/r".insteadOf https://github.com/o/r'
is "a later step reads what the job wrote" "$(job "$T/env1" 'git config --global --get-regexp insteadof')" "url.https://x-access-token:tok@github.com/o/r.insteadof https://github.com/o/r"
is "the home .gitconfig is untouched" "$(cat "$T/home/.gitconfig")" "$before"
is "an earlier job's leftovers are not read" "$(job "$T/env1" 'git config --get-all credential.https://github.com.helper')" ""
RUNNER_TEMP="$T/tmp" GITHUB_ENV="$T/env2" bash "$SCRIPT"
is "the next job starts empty" "$(job "$T/env2" 'git config --global --list')" ""
is "the file lives in RUNNER_TEMP" "$(grep -c "^GIT_CONFIG_GLOBAL=$T/tmp/" "$T/env1")" 1
(unset RUNNER_TEMP; GITHUB_ENV="$T/env3" bash "$SCRIPT") 2>/dev/null; is "no RUNNER_TEMP: refused" "$([ -s "$T/env3" ] && echo written || echo nothing)" nothing

# Every `git config --global` of a workflow job comes after the script's step (comments aside).
unscoped() { awk '
  FNR == 1 { scoped = 0 }
  /^  [A-Za-z0-9_-]+:[[:space:]]*$/ { scoped = 0; job = $1 }
  /^[[:space:]]*#/ { next }
  /kskill-job-gitconfig\.sh/ { scoped = 1 }
  /git config --global/ && !scoped { n = split(FILENAME, p, "/"); print p[n] ":" FNR " " job }' "$@"; }
is "every job writing global git config scopes it first" "$(unscoped "$HERE"/.github/workflows/*.yml)" ""
printf 'jobs:\n  a:\n    run: kskill-job-gitconfig.sh\n  b:\n    run: git config --global x.y z\n' > "$T/bad.yml"
is "... and one that does not is found" "$(unscoped "$T/bad.yml")" "bad.yml:5 b:"
is "no shared action or script writes it" "$(grep -rnE '^[^#]*git config --global' "$HERE/.github/actions" "$HERE/.github/scripts" | wc -l | tr -d ' ')" 0

echo "$pass passed, $failn failed"; [ "$failn" -eq 0 ]
