#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Tests for the Claude Code skill at this repository's root: SKILL.md's frontmatter, every relative link of the skill's
# markdown, and enforce.sh's tiers against throwaway git repositories (offline: no stack tool is needed).
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
ENFORCE="$HERE/enforce.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
bad() { failn=$((failn+1)); echo "FAIL $1"; [ -z "${2:-}" ] || printf '     %s\n' "${2//$'\n'/$'\n'     }"; }
check() { # check <name> <output> <grep -E pattern> [absent]
  if { [ "${4:-}" = absent ] && ! grep -qE -- "$3" <<<"$2"; } || { [ "${4:-}" != absent ] && grep -qE -- "$3" <<<"$2"; }; then ok "$1"
  else bad "$1 (pattern $3 ${4:-})" "$2"; fi
}
newrepo() { rm -rf "$T/r"; mkdir -p "$T/r"; git -C "$T/r" init -q; }
in_repo() { (cd "$T/r" && bash "$ENFORCE" "$@" 2>&1); }

# --- SKILL.md and its links ---------------------------------------------------------------------------------------
bash -n "$ENFORCE" && ok "enforce.sh parses (bash -n)" || bad "enforce.sh parses (bash -n)"
fm=$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$HERE/SKILL.md")
check "SKILL.md frontmatter: name kheona" "$fm" '^name: kheona$'
check "SKILL.md frontmatter: a description" "$fm" '^description: .{40,}'
broken=""
for md in "$HERE/SKILL.md" "$HERE"/rules/*.md "$HERE"/stacks/*.md "$HERE"/docs/*.md "$HERE/README.md"; do
  dir=$(dirname "$md")
  while IFS= read -r link; do
    target=${link%%#*}
    [ -n "$target" ] || continue
    [ -e "$dir/$target" ] || broken="$broken${md#"$HERE"/} -> $link"$'\n'
  done < <(grep -oE '\]\([^)]+\)' "$md" | sed -E 's/^\]\((.*)\)$/\1/' | grep -vE '^(https?:|mailto:|#|<)')
done
[ -z "$broken" ] && ok "every relative markdown link resolves" || bad "every relative markdown link resolves" "$broken"
for f in "$HERE"/stacks/*.md; do
  check "stack file names a K-section: ${f##*/}" "$(cat "$f")" '^## K1'
done

# SKILL.md is loaded whole at each use, so it holds an index only: the rules' text is in rules/, read when needed.
size=$(wc -c < "$HERE/SKILL.md" | tr -d ' ')
[ "$size" -le 15000 ] && ok "SKILL.md stays a core (under 5,000 tokens)" || bad "SKILL.md stays a core: $size bytes, at most 15000 (move text to rules/)"
for n in 1 2 3 4 5 6 7 8; do
  index=$(grep -oE "^- \*\*K$n\.[0-9]+a?\*\*" "$HERE/SKILL.md" | tr -d -- '-* ')
  text=$(grep -oE "^- \*\*K$n\.[0-9]+a? " "$HERE/rules/k$n.md" | tr -d -- '-* ')
  [ -n "$text" ] && [ "$index" = "$text" ] && ok "K$n: the index and rules/k$n.md list the same rules" \
    || bad "K$n: the index and rules/k$n.md list the same rules" "$(diff <(echo "$index") <(echo "$text"))"
done

# --- enforce.sh ---------------------------------------------------------------------------------------------------
newrepo
out=$(in_repo rules); code=$?
[ "$code" = 0 ] && [ -z "$out" ] && ok "rules: no stack, silent" || bad "rules: no stack, silent (exit $code)" "$out"
out=$(in_repo gate); check "gate: no stack, silent" "$out" '.' absent

echo '{"name":"x","scripts":{}}' > "$T/r/package.json"
out=$(in_repo nonsense); check "an unknown tier: usage" "$out" '^usage: enforce\.sh'
out=$(in_repo rules)
if jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | test("stack: node"))' <<<"$out" >/dev/null 2>&1
then ok "rules: node, a SessionStart context naming the stack"; else bad "rules: node, a SessionStart context naming the stack" "$out"; fi
check "rules: advisory by default" "$out" 'Advisory in this repo'
echo '{"blocking": true, "coverage": 80}' > "$T/r/.kheona.json"
out=$(in_repo rules)
check "rules: blocking and the floor are announced" "$out" 'Enforced, not advisory.*coverage below the floor'
check "rules: the floor's number" "$out" 'floor 80%'
echo '{"phase": "bootstrap"}' > "$T/r/.kheona.json"
check "rules: the bootstrap phase" "$(in_repo rules)" 'K4 bootstrap phase'
rm "$T/r/.kheona.json"

mkdir -p "$T/r/src"
printf 'console.log("token", token);\n' > "$T/r/src/a.ts"
out=$(in_repo fast "$T/r/src/a.ts")
check "fast: a secret in a log statement" "$out" 'K5\.2'
check "fast: a PostToolUse context" "$out" '"hookEventName":"PostToolUse"'
printf '// @ts-ignore\nexport const x = 1;\n' > "$T/r/src/b.ts"
check "fast: a ts suppression without a reason" "$(in_repo fast "$T/r/src/b.ts")" 'K3\.2'
printf '// @ts-ignore why: the vendor type is wrong\nexport const x = 1;\n' > "$T/r/src/b.ts"
check "fast: ... with a reason, nothing" "$(in_repo fast "$T/r/src/b.ts")" '.' absent
printf 'export const C = () => <button>x</button>;\n' > "$T/r/src/c.tsx"
check "fast: no designSystem block, no design-system check" "$(in_repo fast "$T/r/src/c.tsx")" '.' absent
echo '{"designSystem":{"allow":{"element":["src/ui/*"]}}}' > "$T/r/.kheona.json"
check "fast: designSystem declared, a raw <button>" "$(in_repo fast "$T/r/src/c.tsx")" 'K3\.6 .*raw <button>'
mkdir -p "$T/r/src/ui"; cp "$T/r/src/c.tsx" "$T/r/src/ui/button.tsx"
check "fast: ... allowed in the file that defines it" "$(in_repo fast "$T/r/src/ui/button.tsx")" '.' absent
rm "$T/r/.kheona.json"
printf 'FROM node:24-alpine AS build\nUSER 1000\nFROM node:24-alpine\nCMD ["node","x"]\n' > "$T/r/Dockerfile"
check "fast: a Dockerfile whose final stage runs as root" "$(in_repo fast "$T/r/Dockerfile")" 'K5\.10 .*runs as root'
printf 'FROM node:24-alpine\nUSER node\n' > "$T/r/Dockerfile"
check "fast: ... a USER by name" "$(in_repo fast "$T/r/Dockerfile")" 'K5\.10 .*a name'
printf 'FROM node:24-alpine\nUSER 1000:1000\n' > "$T/r/Dockerfile"
check "fast: ... a numeric non-root USER, nothing" "$(in_repo fast "$T/r/Dockerfile")" '.' absent
rm "$T/r/Dockerfile"
echo '{"tiers":{"fast":false}}' > "$T/r/.kheona.json"
check "fast: switched off with tiers.fast false" "$(in_repo fast "$T/r/src/a.ts")" '.' absent
rm "$T/r/.kheona.json"

mkdir -p "$T/r/.github/workflows"; echo 'name: x' > "$T/r/.github/workflows/kskill-pr.yml"
check "fast: an edited caller" "$(in_repo fast "$T/r/.github/workflows/kskill-pr.yml")" 'K2\.10 .*generated caller'
mkdir -p "$T/r/scripts"; : > "$T/r/scripts/kskill-callers.mjs"
check "fast: ... not in kheona-skill itself" "$(in_repo fast "$T/r/.github/workflows/kskill-pr.yml")" '.' absent

newrepo; mkdir -p "$T/r/lib/features" "$T/r/lib/core/config"; echo 'name: app' > "$T/r/pubspec.yaml"
printf "const e = String.fromEnvironment('X');\n" > "$T/r/lib/features/a.dart"
check "fast: flutter, a build define outside lib/core/config" "$(in_repo fast "$T/r/lib/features/a.dart")" 'K3\.6 .*lib/core/config'
cp "$T/r/lib/features/a.dart" "$T/r/lib/core/config/app_config.dart"
check "fast: ... inside it, nothing" "$(in_repo fast "$T/r/lib/core/config/app_config.dart")" '.' absent

# gate: the linter is the one configured. A stand-in for npx says what it was asked to run, and fails for a linter.
mkdir -p "$T/bin"; printf '#!/usr/bin/env bash\necho "ran $*"; [ "$2" = tsc ]\n' > "$T/bin/npx"; chmod +x "$T/bin/npx"
gate() { (cd "$T/r" && PATH="$T/bin:$PATH" bash "$ENFORCE" gate 2>&1); }
newrepo; echo '{"name":"x"}' > "$T/r/package.json"
check "gate: node, no linter configured" "$(gate)" 'K3\.1 .*no linter is configured'
echo '{}' > "$T/r/.oxlintrc.json"; out=$(gate)
check "gate: .oxlintrc.json, oxlint runs" "$out" 'ran --no-install oxlint \. --max-warnings=0'
check "gate: ... and eslint does not" "$out" 'eslint' absent
echo 'export default [];' > "$T/r/eslint.config.mjs"; out=$(gate)
check "gate: both configured, oxlint runs" "$out" 'ran --no-install oxlint'
check "gate: ... and eslint too" "$out" 'ran --no-install eslint \. --max-warnings=0'
rm "$T/r/.oxlintrc.json"; out=$(gate)
check "gate: eslint alone still runs" "$out" 'ran --no-install eslint'
check "gate: ... without oxlint" "$out" 'oxlint' absent
check "the shared Oxlint rules are JSON, type-aware" "$(jq -r '.options.typeAware' "$HERE/.github/config/kskill-oxlint.json")" '^true$'

# A finding must reach Claude: one JSON object and nothing around it (text before it makes the whole output plain text,
# which a PreToolUse hook shows to nobody), with the findings in additionalContext.
is_context() { jq -se 'length == 1 and .[0].hookSpecificOutput.hookEventName == "PreToolUse" and (.[0].hookSpecificOutput.additionalContext | test("K3\\.1"))' <<<"$1" >/dev/null 2>&1; }
newrepo; echo '{"name":"x"}' > "$T/r/package.json"; out=$(gate)
is_context "$out" && ok "gate: advisory, one JSON object with the findings as context" || bad "gate: advisory, one JSON object with the findings as context" "$out"
jq -e '.hookSpecificOutput | has("permissionDecision") | not' <<<"$out" >/dev/null 2>&1 && ok "gate: ... and no decision" || bad "gate: ... and no decision" "$out"

# The repository checked is the one the edit or the command is in, not the session's folder.
mkdir -p "$T/other"; git -C "$T/other" init -q
hook() { (cd "$T/other" && jq -nc --arg c "$1" --arg d "$T/other" '{cwd: $d, tool_input: {command: $c}}' | PATH="$T/bin:$PATH" bash "$ENFORCE" gate 2>&1); }
out=$(hook "git commit -m x"); check "gate: a commit in a repository without a stack, silent" "$out" '.' absent
for c in "cd $T/r && git commit -m x" "cd ../r; git commit -m x" "git -C $T/r commit -m x" "cd \"$T/r\" && git commit -m x"; do
  out=$(hook "$c"); is_context "$out" && ok "gate: from another folder, ${c//$T/T}" || bad "gate: from another folder, ${c//$T/T}" "$out"
done
# Claude Code runs the hook without its `if` when it cannot split the command: one that commits nothing costs nothing.
for c in "cd $T/r && gh run list" "cd $T/r && curl -s https://example.com | tail -5" "cd $T/r && git log --oneline" "cd $T/r && git push"; do
  check "gate: not a commit, silent: ${c#*&& }" "$(hook "$c")" '.' absent
done
out=$(hook "cd $T/r && git -c user.name=x commit -m x"); is_context "$out" && ok "gate: git with options before commit" || bad "gate: git with options before commit" "$out"
mkdir -p "$T/r/src"; printf 'console.log("token", token);\n' > "$T/r/src/a.ts"
out=$(cd "$T/other" && bash "$ENFORCE" fast "$T/r/src/a.ts" </dev/null 2>&1)
check "fast: a file of another repository than the session's" "$out" 'K5\.2'

echo "$pass passed, $failn failed"
[ "$failn" = 0 ]
