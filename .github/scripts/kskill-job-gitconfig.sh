#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Gives the job its own global git configuration: a new empty file in RUNNER_TEMP, which the runner empties around every
# job, named by GIT_CONFIG_GLOBAL for the steps after this one. Run it before any `git config --global`: those hold
# tokens, and on a self-hosted runner ~/.gitconfig outlives the job and is read by every later one.
# Env: RUNNER_TEMP, GITHUB_ENV.
set -euo pipefail
: "${RUNNER_TEMP:?}" "${GITHUB_ENV:?}"
file=$(mktemp "$RUNNER_TEMP/kskill-gitconfig.XXXXXX")
echo "GIT_CONFIG_GLOBAL=$file" >> "$GITHUB_ENV"
