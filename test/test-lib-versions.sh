#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests for .github/scripts/kskill-check-lib-versions.mjs: registry packages lib declares must be locked at
# lib's version; a package lib takes from git, a URL or a path has no registry version and is not compared.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); S="$HERE/.github/scripts/kskill-check-lib-versions.mjs"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failed=0
check() { if [[ $2 =~ $3 ]]; then pass=$((pass+1)); echo "ok   $1"; else failed=$((failed+1)); echo "FAIL $1 (got: $2)"; fi; }
lock() { jq -n --argjson p "$1" '{packages: ($p | with_entries(.key |= "node_modules/" + .) | map_values({version: .}))}'; }
mkdir -p "$T/submodules/lib"
echo '{"name":"lib","dependencies":{"express":"^5.0.0"},"devDependencies":{"kheona-skill":"github:owner/kheona-skill#aaaa","tools":"owner/tools#v1"}}' > "$T/submodules/lib/package.json"
lock '{"express":"5.3.0","kheona-skill":"1.0.3","tools":"2.0.0"}' > "$T/submodules/lib/package-lock.json"
run() { (cd "$T" && node "$S" 2>&1; echo "rc=$?"); }
lock '{"express":"5.3.0","kheona-skill":"1.0.4","tools":"9.9.9"}' > "$T/package-lock.json"
check "git and owner/repo dependencies are not compared" "$(run)" 'OK: 1 packages.*rc=0'
lock '{"express":"5.2.0","kheona-skill":"1.0.3"}' > "$T/package-lock.json"
check "a registry package at another version fails" "$(run)" 'express: this project 5\.2\.0, lib 5\.3\.0.*rc=1'
lock '{"kheona-skill":"1.0.3"}' > "$T/package-lock.json"
check "only git dependencies shared: nothing compared, refused" "$(run)" 'nothing was compared.*rc=2'
mv "$T/submodules/lib" "$T/submodules/keel"
lock '{"express":"5.2.0","kheona-skill":"1.0.3"}' > "$T/package-lock.json"
check "submodules/keel is the default when it exists" "$(run)" 'express: this project 5\.2\.0, lib 5\.3\.0.*rc=1'
# A development tool of lib's (typescript) never loads beside it: the project keeps its own major; within one, and for
# every runtime package, lib's version is required.
echo '{"name":"lib","dependencies":{"express":"^5.0.0"},"peerDependencies":{"mongodb":"^7.0.0"},"devDependencies":{"typescript":"7.1.2","knip":"^6.0.0","mongodb":"^7.0.0"}}' > "$T/submodules/keel/package.json"
lock '{"express":"5.3.0","mongodb":"7.10.1","typescript":"7.1.2","knip":"6.57.0"}' > "$T/submodules/keel/package-lock.json"
lock '{"express":"5.3.0","mongodb":"7.10.1","typescript":"6.0.3","knip":"6.57.0"}' > "$T/package-lock.json"
check "another major of a development tool passes" "$(run)" 'OK: .*rc=0'
lock '{"express":"5.3.0","mongodb":"7.10.1","typescript":"6.0.3","knip":"6.50.0"}' > "$T/package-lock.json"
check "a development tool in the same major is still aligned" "$(run)" 'knip: this project 6\.50\.0.*rc=1'
lock '{"express":"4.0.0","mongodb":"7.10.1","typescript":"6.0.3"}' > "$T/package-lock.json"
check "another major of a runtime package fails" "$(run)" 'express: this project 4\.0\.0.*rc=1'
lock '{"express":"5.3.0","mongodb":"6.0.0","typescript":"6.0.3"}' > "$T/package-lock.json"
check "another major of a peer lib also develops with fails" "$(run)" 'mongodb: this project 6\.0\.0.*rc=1'
# The bump itself (kskill-align-lib-versions.mjs), npm replaced by a recorder.
mkdir -p "$T/bin"; printf '#!/usr/bin/env bash\necho "npm $*"\n' > "$T/bin/npm"; chmod +x "$T/bin/npm"
echo '{"name":"app","dependencies":{"express":"5.2.0"},"devDependencies":{"typescript":"6.0.3","knip":"6.50.0"}}' > "$T/package.json"
lock '{"express":"5.2.0","mongodb":"7.10.1","typescript":"6.0.3","knip":"6.50.0"}' > "$T/package-lock.json"
out=$(cd "$T" && PATH="$T/bin:$PATH" node "$HERE/.github/scripts/kskill-align-lib-versions.mjs" 2>&1)
check "the bump installs lib's runtime version" "$out" 'npm install --save-exact express@5\.3\.0'
check "... the tool within its major, never typescript 7" "$out" $'npm install --save-dev --save-exact knip@6\\.57\\.0\n'
# mongodb reaches the project only through lib: its override moves, and the lock entry it contradicts goes, else npm
# keeps it (lib's mongodb 8 stayed at 7.10.1).
echo '{"name":"lib","dependencies":{"express":"^5.0.0","mongodb":"^8.0.0"}}' > "$T/submodules/keel/package.json"
lock '{"express":"5.3.0","mongodb":"8.0.0"}' > "$T/submodules/keel/package-lock.json"
echo '{"name":"app","dependencies":{"express":"5.3.0"},"overrides":{"mongodb":"7.10.1"}}' > "$T/package.json"
jq -n '{packages: {"node_modules/express": {version: "5.3.0"}, "node_modules/mongodb": {version: "7.10.1"}, "node_modules/x/node_modules/mongodb": {version: "7.10.1"}, "node_modules/x": {version: "1.0.0"}}}' > "$T/package-lock.json"
(cd "$T" && PATH="$T/bin:$PATH" node "$HERE/.github/scripts/kskill-align-lib-versions.mjs" >/dev/null 2>&1)
check "a transitive package's override follows lib" "$(jq -c .overrides "$T/package.json")" '^\{"mongodb":"8\.0\.0"\}$'
check "... and its contradicted lock entries are dropped, the rest kept" "$(jq -c '.packages | keys' "$T/package-lock.json")" '^\["node_modules/express","node_modules/x"\]$'
echo "lib-versions: $pass passed, $failed failed"; [ "$failed" = 0 ]
