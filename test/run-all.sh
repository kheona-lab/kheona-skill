#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Every test of this repository, several at a time (KSKILL_TEST_JOBS, default one per CPU, at most 8), each with its own
# log; reported in order. Exit 1 when any fails.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); cd "$HERE" || exit 64
LOGS=$(mktemp -d); export LOGS; trap 'rm -rf "$LOGS"' EXIT
rc=0
cpus=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2); [ "$cpus" -le 8 ] || cpus=8
# A test that never reports counts as failed: its .ok file is what passes it.
# shellcheck disable=SC2016 # why: expanded by the inner bash, one per test
printf '%s\n' test/test-*.sh | xargs -P "${KSKILL_TEST_JOBS:-$cpus}" -I{} bash -c '
  log="$LOGS/$(basename "$1")"; if bash "$1" </dev/null > "$log" 2>&1; then : > "$log.ok"; fi' _ {}
for t in test/test-*.sh; do
  log="$LOGS/$(basename "$t")"
  echo "== $t"
  [ -e "$log.ok" ] || { rc=1; echo "FAILED"; grep -E '^FAIL|rror' "$log" | head -20; }
  tail -n 1 "$log"
done
echo "== token broker"; node --test terraform/token-broker/worker/test/*.test.mjs > "$LOGS/node" 2>&1 || rc=1; grep -E '(pass|fail) [0-9]+$' "$LOGS/node"
echo "== shellcheck"; { find .github/scripts scripts test -name '*.sh' -print0; printf 'enforce.sh\0'; } | xargs -0 shellcheck -S warning || rc=1
if command -v actionlint >/dev/null; then echo "== actionlint"; actionlint -ignore 'specifying action "\$/' .github/workflows/*.yml || rc=1; fi
exit "$rc"
