# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# `npm ci`, for a repository whose package.json names private GitHub repositories (.kheona.json
# workflows.ci.privatePackages). PACKAGES_TOKEN, the broker's shared read-only token, reaches git through GIT_CONFIG_*
# variables of one command only: never a file, never printed. Empty: a plain `npm ci`.
# In two steps, so that no package's install script ever runs with the token in its environment: everything is
# downloaded with --ignore-scripts, then the scripts run without it. A private package must therefore commit its build
# (its `prepare` does not run).
#
# Usage, from the folder of package.json: PACKAGES_TOKEN=... bash .github/scripts/kskill-npm-ci.sh
set -euo pipefail

token="${PACKAGES_TOKEN:-}"; unset PACKAGES_TOKEN
if [ -z "$token" ]; then exec npm ci; fi

base="url.https://x-access-token:${token}@github.com/.insteadOf"
# As kskill-checkout-submodules.sh: every form of github.com, no credential helper, no global configuration.
env GIT_CONFIG_COUNT=4 \
  GIT_CONFIG_KEY_0="$base" GIT_CONFIG_VALUE_0='git@github.com:' \
  GIT_CONFIG_KEY_1="$base" GIT_CONFIG_VALUE_1='ssh://git@github.com/' \
  GIT_CONFIG_KEY_2="$base" GIT_CONFIG_VALUE_2='https://github.com/' \
  GIT_CONFIG_KEY_3=credential.helper GIT_CONFIG_VALUE_3= \
  GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
  npm ci --ignore-scripts
npm rebuild
npm run prepare --if-present
