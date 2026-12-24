#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests: workflows.ci.tauri and privatePackages (kskill-node-config.sh), when a pull request checks the Tauri app
# (kskill-tauri-plan.sh), and that no install script sees the packages token (kskill-npm-ci.sh).
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); S="$HERE/.github/scripts"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }

# --- the configuration
mkdir -p "$T/r/desktop/src-tauri"; cd "$T/r" || exit 64
echo '{"name":"x","engines":{"node":"24.0.0"},"scripts":{"lint":"x --max-warnings=0","build":"x","typecheck":"x","format:check":"x","depcruise":"x","knip":"x","coverage":"x","coverage:check":"x"}}' > package.json
config() { printf '%s' "$1" > .kheona.json; : > "$T/out"; GITHUB_OUTPUT="$T/out" GITHUB_STEP_SUMMARY=/dev/null bash "$S/kskill-node-config.sh" ci 2>&1; cat "$T/out"; }
check "neither key: off" "$(config '{}' | grep -E '^(tauri|private_packages)=' | tr '\n' ' ')" '^private_packages=false tauri= $'
APP='{"workflows":{"ci":{"tauri":"desktop/","privatePackages":true}}}'
check "a file of the app is missing" "$(config "$APP")" 'desktop/src-tauri/tauri.conf.json is missing'
touch desktop/src-tauri/{tauri.conf.json,Cargo.toml,Cargo.lock}
echo 'channel = "stable"' > desktop/src-tauri/rust-toolchain.toml
check "a channel is not a version" "$(config "$APP")" 'one exact version'
echo 'channel = "1.2.3"' > desktop/src-tauri/rust-toolchain.toml
check "both keys: on" "$(config "$APP" | grep -E '^(tauri|private_packages)=' | tr '\n' ' ')" '^private_packages=true tauri=desktop $'
check "outside the repository: refused" "$(config '{"workflows":{"ci":{"tauri":"../x"}}}')" 'relative path inside'

# --- when a pull request checks it
mkdir -p "$T/bin"
printf '#!/usr/bin/env bash\n[ -n "${FILES:-}" ] || exit 1\njq -Rn "{files: [inputs | {filename: ., status: \\"modified\\", patch: \\"@@ -1 +1 @@\\\\n-a\\\\n+b\\"}]}" <<<"$FILES"\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"
plan() { PATH="$T/bin:$PATH" FILES="$2" EVENT_NAME="$1" GH_REPO=owner/repo BASE=a HEAD=b KSKILL_HOME="$HERE" bash "$S/kskill-tauri-plan.sh" desktop 2>/dev/null; }
check "a pull request that changes the app" "$(plan pull_request $'src/a.ts\ndesktop/src-tauri/src/main.rs')" '^run=true$'
check "a pull request that does not" "$(plan pull_request $'src/a.ts\ndesktop-notes.md')" '^run=false$'
check "a pull request whose files cannot be listed" "$(plan pull_request '')" '^run=true$'
check "a push" "$(plan push 'src/a.ts')" '^run=true$'

# --- the packages token
printf '#!/usr/bin/env bash\nn=$(env | grep -c s3cret); echo "npm $* token=$([ "$n" -gt 0 ] && echo yes || echo no)" >> "$LOG"\n' > "$T/bin/npm"; chmod +x "$T/bin/npm"
install() { : > "$T/log"; PATH="$T/bin:$PATH" LOG="$T/log" PACKAGES_TOKEN="$1" bash "$S/kskill-npm-ci.sh"; tr '\n' '|' < "$T/log"; }
check "no token: a plain npm ci" "$(install '')" '^npm ci token=no\|$'
check "a token: only the download has it, without scripts" "$(install s3cret)" \
  '^npm ci --ignore-scripts token=yes\|npm rebuild token=no\|npm run prepare --if-present token=no\|$'

echo "tauri: $pass passed, $failed failed"; [ "$failed" = 0 ]
