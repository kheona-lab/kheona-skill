#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-pipenv-fresh.sh: a virtualenv another Python made is removed, one this
# Python made is kept, and a project without one is left alone. pipenv and python are recorders.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/venv"
printf '#!/usr/bin/env bash\ncase "$1" in --venv) [ -n "${VENV:-}" ] && echo "$VENV" ;; --rm) echo removed ;; esac\n' > "$T/bin/pipenv"
printf '#!/usr/bin/env bash\necho 3.15.3\n' > "$T/bin/python"; chmod +x "$T/bin/"*
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
run() { PATH="$T/bin:$PATH" VENV=$1 bash "$HERE/.github/scripts/kskill-pipenv-fresh.sh" 2>&1; echo "rc=$?"; }
echo 'version_info = 3.15.2.final.0' > "$T/venv/pyvenv.cfg"
check "made by another patch version: removed" "$(run "$T/venv")" $'made by Python 3\\.15\\.2, this job runs 3\\.15\\.3.*removed\nrc=0'
echo 'version = 3.15.2' > "$T/venv/pyvenv.cfg"
check "the standard library's key is read too" "$(run "$T/venv")" $'\nremoved\nrc=0'
echo 'version_info = 3.15.3.final.0' > "$T/venv/pyvenv.cfg"
check "the same version: kept" "$(run "$T/venv")" '^rc=0$'
check "no virtualenv: nothing to do" "$(run "")" '^rc=0$'
echo "pipenv-fresh: $pass passed, $failed failed"; [ "$failed" = 0 ]
