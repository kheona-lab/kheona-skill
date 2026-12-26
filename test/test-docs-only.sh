#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Offline tests of a documentation PR: what .github/scripts/kskill-docs-only.mjs calls documentation, and what each gate
# still runs on one (kskill-node-config.sh, the workflows' own conditions).
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <actual> <expected>
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "ok   $1"; else failn=$((failn+1)); echo "FAIL $1: got '$2', want '$3'"; fi
}
repo() { rm -rf "$T/r"; mkdir -p "$T/r"; git -C "$T/r" init -q; add README.md '# x'; add package.json '{"scripts":{"build":"tsc"}}'; }
add() { mkdir -p "$T/r/$(dirname "$1")"; printf '%s\n' "$2" > "$T/r/$1"; git -C "$T/r" add "$1"; }
only() { # only <changed file>...: "docs", or why not
  local json; json=$(printf '%s\n' "$@" | jq -Rnc '{files: [inputs | split("<") | {filename: .[0], previous_filename: .[1]}]}')
  (cd "$T/r" && out=$(node "$HERE/.github/scripts/kskill-docs-only.mjs" <<<"$json" 2>&1) && echo docs || echo "$out")
}
repo
check "the README, a page under docs/, a root page"  "$(only README.md docs/a/b.md CLAUDE.md)" docs
check "Markdown elsewhere"                           "$(only lib/content/about.md)" 'lib/content/about.md is not documentation'
check "a site's page"                                "$(only content/index.md)" 'content/index.md is not documentation'
check "MDX is code"                                  "$(only docs/a.mdx)" 'docs/a.mdx is not documentation'
check "an image under docs/"                         "$(only docs/a.png)" 'docs/a.png is not documentation'
check "a licence"                                    "$(only LICENSE)" 'LICENSE is not documentation'
check "a page moved out of the code"                 "$(only 'docs/a.md<lib/a.md')" 'lib/a.md is not documentation'
check "no file listed"                               "$(cd "$T/r" && node "$HERE/.github/scripts/kskill-docs-only.mjs" <<<'{"files":[]}')" 'no changed file is listed'
check "300 files: the list is incomplete"            "$(cd "$T/r" && jq -nc '{files: [range(300) | {filename: "docs/\(.).md"}]}' | node "$HERE/.github/scripts/kskill-docs-only.mjs")" '300 files or more: the list is incomplete'

reads() { # reads <name> <file> <content> <changed file>: that content makes the changed file more than documentation
  repo; add "$2" "$3"; check "read: $1" "$(only "$4" | sed -E 's/:[0-9]+ .*//')" "$2"
}
unread() { repo; add "$2" "$3"; check "not read: $1" "$(only "$4")" docs; }
reads "imported by code"            src/a.ts        "import text from '../README.md?raw';"       README.md
reads "shipped by the image"        Dockerfile      'COPY README* ./'                            README.md
reads "an app's asset"              pubspec.yaml    '    - docs/help/'                           docs/help/a.md
reads "a folder listed"             src/a.ts        "for (const f of readdirSync('docs')) x(f);" docs/a.md
reads "a path built from the root"  tool/x.sh       'cat "$ROOT/docs/a.txt"'                     docs/a.md
reads "a path below"                src/a.ts        "read(join(root, '../docs/a'));"             docs/a.md
reads "every Markdown file"         test/links.js   "glob('**/*.md')"                            README.md
reads "by extension"                test/links.js   "if (f.endsWith('.md')) check(f);"           README.md
reads "a brace pattern"             package.json    '{"x":"glob **/*.{md,txt}"}'                 README.md
reads "every tracked file"          test/secrets.ts "execSync('git ls-files')"                   README.md
reads "a Markdown linter"           package.json    '{"scripts":{"lint":"markdownlint ."}}'      README.md
reads "a site generator"            package.json    '{"scripts":{"build":"vitepress build"}}'    CONTRIBUTING.md
reads "the package's long text"     pyproject.toml  'readme = "README.md"'                       README.md
reads "a Go embed, no comment"      a.go            '//go:embed docs/a.md'                       docs/a.md
reads "a glob, no block comment"    src/a.ts        "const g = 'docs/**/x'; /* y */"             docs/a.md
unread "a line comment"             src/a.ts        '// see docs/a.md'                           docs/a.md
unread "a trailing comment"         src/a.ts        'go(); // see README.md'                     README.md
unread "a block comment"            src/a.ts        $'/*\n ** README.md says why\n   and docs/a.md\n */\ngo();' docs/a.md
unread "a script's comment"         tool/x.sh       $'# docs/a.md\necho 1'                       docs/a.md
unread "an XML comment"             res/a.xml       $'<!-- from\n docs/a.md -->\n<x/>'           docs/a.md
unread "a Python file's docstring"  tool/x.py       $'#!/usr/bin/env python3\n"""See CLAUDE.md.\n"""\nprint(1)' CLAUDE.md
unread "a URL"                      src/a.ts        "open('https://example.com/docs/a.md');"     docs/a.md
unread "a description"              renovate.json   '{"description": "held back (CLAUDE.md)"}'   CLAUDE.md
unread "a map's key"                src/a.ts        "use(data['docs']);"                         docs/a.md
unread "another word"               src/a.ts        "openApi('api-docs'); docsCount++;"          docs/a.md
unread "another Markdown file"      docs/b.md       'see [a](a.md)'                              docs/a.md
unread "an ignore file"             .dockerignore   '*.md'                                       README.md
checks() { repo; add .kheona.json "{\"workflows\":{\"ci\":$1}}"; check "$2" "$(only docs/a.md | cut -c1-24)" "$3"; }
checks '{"checks":["./tool/x.sh"]}'                              "a repository check with no paths: full" 'the repository check "./'
checks '{"checks":[{"run":"./x","paths":["web/*","docs/*"]}]}'   "a check whose paths match: full"        'the repository check "./'
checks '{"checks":[{"run":"./x","paths":["[a-z]*"]}]}'           "a pattern not worked out: full"         'the repository check "./'
checks '{"checks":[{"run":"./x","paths":["web/*","lib/*.md"]}]}' "a check on other files"                 docs
checks '{"packages":[{"path":"a","checks":["./x"]}]}'            "a package's own check: full"            'a package has checks of '
checks '{"packages":["a"]}'                                      "a package with none"                    docs

# The Node gate on a documentation PR: the formatting check, which reads Markdown, and nothing else.
repo; add package.json '{"engines":{"node":"24.0.0"},"scripts":{"lint":"eslint . --max-warnings=0","build":"b","typecheck":"t","format:check":"f","depcruise":"d","knip":"k","coverage":"c","coverage:check":"cc"}}'
config() { (cd "$T/r" && : > "$T/out" && env "$@" GITHUB_OUTPUT="$T/out" GITHUB_STEP_SUMMARY=/dev/null bash "$HERE/.github/scripts/kskill-node-config.sh" ci && grep -E '^run(_[A-Za-z]+)?=true$' "$T/out" | cut -d= -f1 | sort | paste -sd' ' -); }
check "Node: the formatting check alone"    "$(config DOCS=true)" 'run run_format'
check "Node: any other run, every check"    "$(config DOCS= | wc -w | tr -d ' ')" 10
add .kheona.json '{"workflows":{"ci":{"skip":{"format":"no formatter"}}}}'
check "Node: no formatting check, nothing"  "$(config DOCS=true)" ''
W="$HERE/.github/workflows"
for g in node python flutter packages; do
  check "$g: the repository check and the secret scan run on one" \
    "$(grep -A1 -- '- name: Check the repository' "$W/kskill-ci-$g.yml" | grep -c "reused != 'true' || steps.reuse.outputs.docs == 'true'")" 1
  check "$g: a push to the default branch records its tree, a tag does not" \
    "$(grep -c "if: github.event_name == 'pull_request' || (github.event_name == 'push' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch))" "$W/kskill-ci-$g.yml")" 2
done
# The production deploy and the delivery hand the stack to their gate, which then starts no job to read it.
check "deploy: the plan job reads the stack"      "$(grep -c 'stack: ${{ needs.plan.outputs.stack }}' "$W/kskill-deploy.yml")" 1
check "delivery: the settings job reads the stack" "$(grep -c 'stack: ${{ needs.config.outputs.stack }}' "$W/kskill-deliver-flutter.yml")" 1

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
