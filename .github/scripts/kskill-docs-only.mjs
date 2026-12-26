// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Does a pull request change only documentation: Markdown that no build, test, check or runtime reads? Then its gate
// may stand on its base's green run (kskill-tested-tree.sh). Reads GitHub's compare JSON on stdin; run from the root of
// the checked-out repository. Exit 0: documentation only. Exit 1: anything else, or a doubt, with the reason on stdout.
//
// Documentation is a `.md` file at the root or under docs/ (a renamed file: on both sides), and nothing in the
// repository may name it. Every tracked file that is not Markdown is searched, comments and URLs aside, for:
//   - a root file's name, with or without its extension (README, README.md, README*);
//   - the docs folder and the file's own name, for a file under docs/;
//   - what reads Markdown without naming a file: a `.md` pattern, `git ls-files`, a Markdown linter or site generator.
// One hit and the gate runs in full, so a page a program ships, imports or tests is never documentation. Not searched:
// lockfiles, ignore files, CODEOWNERS, .claude/ (no CI reads them) and .kheona.json, whose repository checks are
// weighed here instead: one that would run on these files (no `paths`, or `paths` matching one; a package's too) means the full gate.
// The formatting check of a Node repository reads Markdown whatever its name: kskill-ci-node.yml still runs it.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';

const no = (why) => { console.log(why); process.exit(1); };
const DOC = /^(docs\/(?:[^/]+\/)*)?[^/]+\.md$/;

let files;
try { files = JSON.parse(readFileSync(0, 'utf8')).files; } catch { no('the changed files are unreadable'); }
if (!Array.isArray(files) || files.length === 0) no('no changed file is listed');
if (files.length >= 300) no('300 files or more: the list is incomplete');
const names = [...new Set(files.flatMap((f) => [f.filename, f.previous_filename]).filter(Boolean))];
const other = names.find((n) => !DOC.test(n));
if (other) no(`${other} is not documentation`);

// The repository checks, matched as kskill-repo-checks.sh does: bash patterns, `*` crossing `/`.
let config = {};
if (existsSync('.kheona.json')) { try { config = JSON.parse(readFileSync('.kheona.json', 'utf8')); } catch { no('.kheona.json is unreadable'); } }
const ci = config.workflows?.ci ?? {};
const simple = (p) => typeof p === 'string' && /^[\w./ *-]+$/.test(p);
const glob = (p) => new RegExp(`^${p.replace(/[.]/g, '\\.').replace(/\*+/g, '.*')}$`);
for (const check of [ci.checks ?? []].flat()) {
  const paths = check?.paths;
  // A pattern beyond `*` is not worked out here: it may match.
  if (!Array.isArray(paths) || paths.some((p) => !simple(p) || names.some((n) => glob(p).test(n)))) {
    no(`the repository check "${check?.run ?? check}" runs on these files`);
  }
}
if ([ci.packages ?? []].flat().some((p) => p?.checks?.length)) no('a package has checks of its own');

const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const word = (s) => `(?<![\\w])${s}(?![\\w])`;
const patterns = new Set([
  String.raw`(?<![\w)\]}-])\\?\.mdx?(?!\w)`, // '.md', *.md, \.md: every Markdown file, not one by name
  String.raw`\{[\w,.*-]*\bmdx?\b[\w,.*-]*\}`, // *.{md,txt}
  String.raw`\bgit (ls-files|grep)\b`,
  String.raw`\b(markdownlint|mdformat|remark-cli|textlint|cspell|codespell|lychee|typedoc|mkdocs|docusaurus|vitepress|vuepress)`,
  String.raw`@eslint/markdown|eslint-plugin-(markdown|mdx)`,
]);
for (const n of names) {
  const base = n.split('/').pop();
  if (n.startsWith('docs/')) { patterns.add(word(escape(base))); patterns.add(String.raw`(?<![\w.@-])docs(?![\w.-])`); }
  else patterns.add(word(escape(base.slice(0, -'.md'.length))));
}
const reads = new RegExp([...patterns].join('|'));
const SKIP = /\.mdx?$|(^|\/)(package-lock\.json|npm-shrinkwrap\.json|pubspec\.lock|Pipfile\.lock|Podfile\.lock|Cargo\.lock|Package\.resolved|\.gitignore|\.dockerignore|\.prettierignore|\.npmignore|\.gitattributes|CODEOWNERS)$|^\.claude\/|^\.kheona\.json$|^LICENSE/;
// The lines a program runs: no comment (a Python file's opening docstring included), no
// URL, no text of a `description` or `comment` key. A block comment opens its
// line, since `docs/**/*.md` is no comment; a line comment needs a space after its mark, since `//go:embed docs/x.md` is code.
const blank = (m) => m.replace(/[^\n]/g, '');
const codeOf = (text, file) => (/\.(xml|html?|svg|plist)$/.test(file) ? text.replace(/<!--[\s\S]*?-->/g, blank) : text)
  .replace(/^((?:#.*\n|\s*\n)*)("{3}|'{3})[\s\S]*?\2/, (m) => (file.endsWith('.py') ? blank(m) : m))
  .replace(/^[ \t]*\/\*[\s\S]*?\*\//gm, blank)
  .replace(/\bhttps?:\/\/[^\s"'`)>]*/g, '')
  .replace(/(?<=[\w)])\[(["'])[\w-]+\1\]/g, '') // a map's key: data['docs']
  .replace(/^[ \t]*(\/\/+|#+)([ \t].*)?$/gm, '')
  .replace(/[ \t](\/\/+|#+)[ \t].*$/gm, '')
  .replace(/(["']?)\b(description|comment)\1[ \t]*:[ \t]*("[^"\n]*"|'[^'\n]*')/g, '');
let tracked;
try { tracked = execFileSync('git', ['ls-files', '-z', '--stage'], { encoding: 'utf8', maxBuffer: 1 << 28 }).split('\0').filter(Boolean); } catch { no('the tracked files are unreadable'); }
for (const entry of tracked) {
  const [, mode, file] = entry.match(/^(\d+) \S+ \d+\t([\s\S]+)$/) ?? [];
  if (!file) no('the tracked files are unreadable');
  if (mode === '160000' || (SKIP.test(file) && !/\.mdx$/.test(file))) continue; // a submodule: another repository
  let text;
  try { text = readFileSync(file); } catch { no(`${file} is unreadable`); }
  if (text.includes(0)) continue; // binary
  text = text.toString('utf8');
  if (!reads.test(text)) continue;
  const line = codeOf(text, file).split('\n').findIndex((l) => reads.test(l));
  if (line >= 0) no(`${file}:${line + 1} may read it`);
}
