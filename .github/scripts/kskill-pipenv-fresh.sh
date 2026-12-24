# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# Removes this project's Pipenv virtualenv when another Python version made it, so `pipenv install` makes a new one.
# A self-hosted runner keeps its disk: after a Python patch update the old virtualenv was reused, its 3.x.2 interpreter
# loading 3.x.3's library ("ImportError: math: incompatible internal ABI"). The version is read from pyvenv.cfg: the
# broken interpreter itself reports the new one. No virtualenv, or the same version: nothing to do.
set -euo pipefail

venv=$(pipenv --venv 2>/dev/null) || exit 0
[ -f "$venv/pyvenv.cfg" ] || exit 0
made=$(sed -nE 's/^version(_info)? *= *([0-9]+\.[0-9]+\.[0-9]+).*/\2/p' "$venv/pyvenv.cfg" | head -1)
now=$(python -c 'import platform; print(platform.python_version())')
[ "$made" != "$now" ] || exit 0
echo "The virtualenv was made by Python ${made:-unknown}, this job runs $now: removed."
pipenv --rm
