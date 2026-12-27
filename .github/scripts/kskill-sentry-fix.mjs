// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// What stands between Claude's Sentry triage and the repository. A Sentry event is text anyone can send (an app ships
// its DSN), so the job that reads it holds no token that writes: it leaves a proposal (proposal.json and patches), and
// this script decides what of it is published.
//
//   node kskill-sentry-fix.mjs check --dir DIR [--repo-dir .]     DIR/proposal.json + DIR/fixes/*.patch -> DIR/plan.json:
//                                 each entry matched with sentry.json (what was not listed there is refused), each patch
//                                 accepted or refused with its reason. Runs no code of the repository
//   node kskill-sentry-fix.mjs prove --dir DIR --stack S [--gate FILE]   DIR/plan.json -> DIR/proof.json: for each
//                                 accepted patch, its tests alone must FAIL, then pass with the fix. Runs the
//                                 repository's code: only in a job without a token
//   node kskill-sentry-fix.mjs publish --dir DIR                  files the issues, opens or updates the PRs of the
//                                 proven fixes, writes DIR/triage.json (what `kskill-sentry-triage.mjs result` reads).
//                                 Checks everything again first; runs no code of the repository
//   node kskill-sentry-fix.mjs paths                              paths on stdin -> the protected ones (exit 3 if any)
//
// proposal.json, Claude's (every key it does not know is ignored):
//   { "handled": [{ "shortId", "bucket": "real|noise|unverified", "title", "body", "why",
//       "waitingOn": "<action a person must take>" | null, "quiet": "3 releases" | "7 days" | null,
//       "deferFix": true|false, "files": ["<file of the root cause>"], "shared": { "title", "body" } | null,
//       "fix": { "slug", "title", "body" } | null }],                 its patch: fixes/<slug>.patch
//     "deferred": ["<shortId>"] }
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const MAX_FILES = 12;
export const MAX_LINES = 600;
export const ATTEMPT = /<!-- kskill-heal-attempt: (\d+) -->/;
// The line of an issue that counts the fixes the checks refused, with the last reason: the collect step reads it back.
export const REFUSED = /^A fix was proposed and refused by the checks \((\d+) of \d+\): (.*)$/m;
// Who a `Waiting on:` line names when a person must act: the map's "Needs you" reads these words.
export const PERSON = 'a person';
const DEFERRED = 'sentry: fix deferred';
const LABELS = {
  kheona: ['5319E7', 'Filed by the Kheona automation'],
  bug: ['d73a4a', "Something isn't working"],
  waiting: ['FBCA04', 'Waiting on something outside this repo — the issue says what'],
  'sentry-noise': ['CCCCCC', 'A Sentry event that is no defect'],
  [DEFERRED]: ['FBCA04', 'A real Sentry issue whose fix PR comes in a later run'],
};

// What an automatic fix never touches: the automation and its rules, what a build or an image installs, deployments,
// data migrations, credentials, and the configuration of the checks that judge it.
const PROTECTED = [
  /^\.(github|claude|husky|gitlab)\//, /(^|\/)(CLAUDE|AGENTS)\.md$/i, /^\.kheona\.json$/, /(^|\/)\.git[^/]*$/, /^submodules\//,
  /(^|\/)(renovate\.json5?|release-please-config\.json|\.release-please-manifest\.json|CHANGELOG\.md|CODEOWNERS)$/i,
  /(^|\/)(package(-lock)?\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml|\.npmrc|\.nvmrc|pubspec\.(yaml|lock)|Pipfile(\.lock)?|pyproject\.toml|requirements[^/]*\.txt|Podfile(\.lock)?|Package\.resolved|\.python-version)$/,
  /(^|\/)(Dockerfile[^/]*|docker-compose[^/]*|wrangler\.[^/]+|[^/]+\.tf(vars)?)$/i,
  /(^|\/)(k8s|kubernetes|helm|manifests|terraform|deploy|deployments?|nginx|migrations?)\//i, /(^|[/._-])prod([/._-]|$)/i,
  /(^|\/)\.env[^/]*$/, /(^|\/)secrets?\//i, /secret[^/]*\.(ya?ml|json|txt)$|\.secret$/i, /\.(pem|p8|p12|key|jks|keystore|mobileprovision|entitlements)$/i,
  /(^|\/)(key\.properties|google-services\.json|GoogleService-Info\.plist)$/,
  /(^|\/)(analysis_options\.yaml|\.?(eslint|oxlint|oxfmt|prettier|knip|dependency-cruiser|gitleaks)[^/]*|tsconfig[^/]*\.json|ruff\.toml|mypy\.ini|stryker[^/]*)$/i,
];
export const protectedPath = (p) => PROTECTED.some((re) => re.test(p));
export const isTest = (p) => /(^|\/)(tests?|__tests__|integration_test)\//.test(p) || /(_test\.dart|\.(test|spec)\.[cm]?[jt]sx?|(^|\/)test_[^/]+\.py|_test\.py)$/.test(p);

const [cmd, ...rest] = process.argv.slice(2);
const opt = (name, dflt) => { const i = rest.indexOf(name); return i >= 0 ? rest[i + 1] : dflt; };
const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'));
const oneLine = (s, max) => String(s ?? '').replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);

// Claude's text as GitHub may show it: nobody is mentioned (nor @claude started), no issue is closed or linked by a
// keyword, no marker a workflow reads and no line the triage gives a meaning to.
export function clean(text, max = 6000) {
  return String(text ?? '').replace(/\r/g, '').replace(/[\u0000-\u0008\u000b-\u001f\u007f\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g, '')
    .replace(/<!--/g, '&lt;!--').replace(/@(?=[A-Za-z0-9])/g, '@\u200b')
    .replace(/\b(close[sd]?|fix(?:e[sd])?|resolve[sd]?)(:?\s+)(?=(?:[\w.-]+\/[\w.-]+)?#\d|https:\/\/github\.com\/)/gi, '$1$2issue ')
    .replace(/^(\s*(?:\*\*)?)(Waiting on:|Sentry:)/gim, '$1- $2').slice(0, max).trim();
}

// A patch, judged from its text and git's own reading of it. Returns { files, tests, lines } or { refused }.
export function judgePatch(file, repoDir) {
  if (!existsSync(file)) return { refused: 'no patch file' };
  if (statSync(file).size > 200_000) return { refused: 'the patch is over 200 kB' };
  const text = readFileSync(file, 'utf8');
  if (/^GIT binary patch|^Binary files /m.test(text)) return { refused: 'a binary change' };
  if (/^(old|new) mode |^(new|deleted) file mode (?!100644$)/m.test(text)) return { refused: 'a file mode, a link or a submodule' };
  if (/^(rename|copy) (from|to) /m.test(text)) return { refused: 'a rename or a copy' };
  const r = spawnSync('git', ['-C', repoDir, 'apply', '--numstat', '-z', resolve(file)], { encoding: 'utf8' });
  if (r.status !== 0) return { refused: `not a patch git reads: ${oneLine(r.stderr, 160)}` };
  const rows = r.stdout.split('\0').filter(Boolean).map((l) => l.split('\t'));
  const files = rows.map((x) => x[2]);
  const lines = rows.reduce((n, x) => n + Number(x[0]) + Number(x[1]), 0);
  if (!files.length) return { refused: 'an empty patch' };
  if (files.some((p) => p.startsWith('/') || p.split('/').some((s) => s === '..' || s.toLowerCase() === '.git'))) return { refused: 'a path outside the repository' };
  const kept = files.filter(protectedPath);
  if (kept.length) return { refused: `touches ${kept.join(', ')}, which a person changes`, person: true };
  if (files.length > MAX_FILES || lines > MAX_LINES) return { refused: `${files.length} files, ${lines} lines: over ${MAX_FILES} files or ${MAX_LINES} lines` };
  const tests = files.filter(isTest);
  if (!tests.length) return { refused: 'no test' };
  if (tests.length === files.length) return { refused: 'tests only, no fix' };
  if (/^deleted file mode /m.test(text) && text.split(/^diff --git /m).some((d) => /^deleted file mode /m.test(d) && isTest(d.split('\n')[0].split(' b/').pop()))) return { refused: 'deletes a test' };
  const dry = spawnSync('git', ['-C', repoDir, 'apply', '--check', resolve(file)], { encoding: 'utf8' });
  if (dry.status !== 0) return { refused: `does not apply: ${oneLine(dry.stderr, 160)}` };
  return { files, tests, lines };
}

// The proposal against what the collect step listed. Pure but for the patches it reads.
export function planOf(sentry, proposal, dir, repoDir, maxPrs) {
  const plan = { entries: [], refused: [], deferred: [] };
  const by = (list) => new Map((list || []).map((x) => [x.shortId, x]));
  const [priority, queue, recurring, repair, issues] = [sentry.priority, sentry.fixQueue, sentry.recurring, sentry.repair, sentry.issues].map(by);
  const seen = new Set();
  let prs = 0;
  // Repairs first, then the fixes a run before had no room for, then the new ones in the list's order.
  const rank = (h) => (repair.has(h.shortId) ? 0 : queue.has(h.shortId) ? 1 : 2);
  const handled = (Array.isArray(proposal?.handled) ? proposal.handled : []).filter((h) => h && typeof h === 'object');
  for (const h of [...handled].sort((a, b) => rank(a) - rank(b))) {
    const id = String(h.shortId);
    const kind = repair.has(id) ? 'repair' : queue.has(id) ? 'fix' : recurring.has(id) ? 'recurring' : priority.has(id) ? (priority.get(id).regressed ? 'regressed' : 'new') : null;
    if (!kind || seen.has(id)) { plan.refused.push({ shortId: oneLine(id, 60), why: kind ? 'named twice' : 'not in the list of this run' }); continue; }
    seen.add(id);
    const issue = issues.get(id) || {};
    const listed = repair.get(id) || queue.get(id) || recurring.get(id) || {};
    const ticket = listed.issue ? { url: listed.issue, repo: listed.repo, n: listed.n }
      : (issue.known || []).filter((k) => !k.pr).map((k) => ({ url: k.url, repo: k.repo, n: k.n, state: k.state }))[0] || null;
    const bucket = ['real', 'noise', 'unverified'].includes(h.bucket) ? h.bucket : 'unverified';
    const e = { shortId: id, kind, bucket, url: issue.url || listed.url || null, users: issue.users ?? listed.users ?? 0, events: issue.events ?? listed.events ?? 0,
      lastSeen: issue.lastSeen || null, release: issue.event?.release || listed.event?.release || null, ticket, pr: repair.get(id)?.pr || null, refusedBefore: Number(queue.get(id)?.refused?.attempt || 0),
      attempt: (repair.get(id)?.attempt || 0) + 1, title: oneLine(clean(h.title, 200), 120) || oneLine(clean(issue.title, 200), 120) || id,
      body: clean(h.body), why: oneLine(clean(h.why, 400), 200), waitingOn: h.waitingOn ? oneLine(clean(h.waitingOn, 400), 160).replace(/[()]/g, '') : null,
      quiet: /^(\d{1,2}) (releases|days)$/.test(h.quiet || '') ? h.quiet : null, deferFix: h.deferFix === true,
      files: (Array.isArray(h.files) ? h.files : []).map((f) => oneLine(f, 200)).filter((f) => f && !f.startsWith('/') && !f.split('/').includes('..')).slice(0, 20),
      shared: h.shared && typeof h.shared === 'object' ? { title: oneLine(clean(h.shared.title, 200), 120), body: clean(h.shared.body) } : null, fix: null };
    if (h.fix && bucket !== 'noise') {
      const slug = String(h.fix.slug || '');
      let v;
      if (!/^[a-z0-9][a-z0-9-]{1,48}$/.test(slug)) v = { refused: 'a slug that is not lower-case words and dashes' };
      else if (prs >= maxPrs) v = { refused: `past this run's ${maxPrs} fixes`, later: true };
      else v = judgePatch(join(dir, 'fixes', `${slug}.patch`), repoDir);
      if (v.refused) { e.fixRefused = v.refused; e.fixLater = !!v.later; e.fixPerson = !!v.person; e.deferFix ||= !!v.later; } else {
        prs += 1;
        const title = oneLine(clean(h.fix.title, 200), 100);
        e.fix = { slug, title: /^fix(\([A-Za-z0-9._/-]+\))?: \S/.test(title) ? title : `fix: ${title.replace(/^[a-z]+(\([^)]*\))?!?:\s*/, '') || slug}`, body: clean(h.fix.body, 4000), ...v };
      }
    }
    plan.entries.push(e);
  }
  const all = [priority, queue, recurring, repair].flatMap((m) => [...m.keys()]);
  plan.deferred = [...new Set(all)].filter((id) => !seen.has(id));
  return plan;
}

function check() {
  const dir = opt('--dir', '.');
  const proposal = (() => { try { return readJson(join(dir, 'proposal.json')); } catch { return null; } })();
  const plan = proposal ? planOf(readJson(join(dir, 'sentry.json')), proposal, dir, opt('--repo-dir', '.'), Number(process.env.MAX_PRS || 3))
    : { entries: [], refused: [], deferred: [], error: 'Claude left no readable proposal.json' };
  writeFileSync(join(dir, 'plan.json'), JSON.stringify(plan, null, 2));
  const fixes = plan.entries.filter((e) => e.fix);
  console.log(plan.error || `${plan.entries.length} entries, ${fixes.length} fix(es) to prove, ${plan.refused.length} refused, ${plan.deferred.length} not handled`);
  for (const e of plan.entries.filter((x) => x.fixRefused)) console.log(`- ${e.shortId}: fix refused, ${e.fixRefused}`);
  if (process.env.GITHUB_OUTPUT) writeFileSync(process.env.GITHUB_OUTPUT, `fixes=${fixes.length}\n`, { flag: 'a' });
}

// The commands of a proof: `before` runs with the tests alone and must fail (with the exit code `failed`, where the
// runner tells a failed test from one that never ran), every one of `after` must pass.
export function commandsOf(stack, gate, fix) {
  if (stack === 'node') {
    const lines = gate.split('\n').map((l) => l.match(/^([\w-]+): (npm run [\w:.-]+)$/)).filter(Boolean).map((m) => ({ check: m[1], argv: m[2].split(' ') }));
    const test = lines.find((l) => l.check === 'test');
    return test ? { before: test.argv, after: [test.argv, ...lines.filter((l) => l !== test).map((l) => l.argv)] } : null;
  }
  const tests = fix.tests.filter((t) => (stack === 'flutter' ? /_test\.dart$/ : /\.py$/).test(t));
  if (!tests.length) return null;
  if (stack === 'flutter') return { before: ['flutter', 'test', ...tests], after: [['flutter', 'test', ...tests], ['flutter', 'analyze']] };
  if (stack === 'python') {
    // `python -m` puts the repository's root on the path, as a run of the whole suite does; --no-cov, since a few files
    // never reach the suite's coverage floor. pytest exits 1 when a test failed, anything else when none could run.
    const argv = ['pipenv', 'run', 'python', '-m', 'pytest', '-q', '--no-cov', ...tests];
    return { before: argv, after: [argv], failed: 1 };
  }
  return null;
}

function prove() {
  const dir = resolve(opt('--dir', '.'));
  const plan = readJson(join(dir, 'plan.json'));
  const stack = opt('--stack', 'none');
  const gateFile = opt('--gate', '');
  const gate = gateFile && existsSync(gateFile) ? readFileSync(gateFile, 'utf8') : '';
  const git = (...a) => spawnSync('git', a, { encoding: 'utf8' });
  const run = ([bin, ...args]) => spawnSync(bin, args, { stdio: 'inherit', timeout: 20 * 60_000 });
  const proof = {};
  for (const e of plan.entries.filter((x) => x.fix)) {
    const patch = join(dir, 'fixes', `${e.fix.slug}.patch`);
    const only = e.fix.tests.map((t) => `--include=${t}`);
    const c = commandsOf(stack, gate, e.fix);
    const say = (ok, why) => { proof[e.fix.slug] = { ok, why }; console.log(`${e.shortId} ${e.fix.slug}: ${ok ? 'proven' : `not proven, ${why}`}`); };
    if (!c) { say(false, `no test command for the stack ${stack}`); continue; }
    if (git('apply', ...only, patch).status !== 0) { say(false, 'its tests do not apply alone'); continue; }
    const before = run(c.before);
    if (git('apply', '-R', ...only, patch).status !== 0 || git('apply', patch).status !== 0) { say(false, 'the patch does not apply over its tests'); break; }
    let why = before.error || before.signal ? `the tests did not finish without the fix (${before.signal || before.error.code})` : before.status === 0 ? 'its tests pass without the fix'
      : c.failed && before.status !== c.failed ? `its tests could not run without the fix (exit ${before.status})` : '';
    for (const a of why ? [] : c.after) if (run(a).status !== 0) { why = `\`${a.join(' ')}\` fails with the fix`; break; }
    say(!why, why || `its tests fail without the fix and pass with it (${c.before.join(' ')})`);
    if (git('apply', '-R', patch).status !== 0) { console.log('The checkout could not be restored: the next fixes wait for the next run.'); break; }
  }
  writeFileSync(join(dir, 'proof.json'), JSON.stringify(proof, null, 2));
}

// ---- publish ---------------------------------------------------------------------------------------------------------
const gh = (args, input) => execFileSync('gh', args, { encoding: 'utf8', maxBuffer: 64 << 20, stdio: ['pipe', 'pipe', 'pipe'], input: input ?? '' }).trim();
const git = (cwd, ...a) => execFileSync('git', ['-c', 'core.hooksPath=/dev/null', '-C', cwd, ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const sentryLine = (e) => `Sentry: [${e.shortId}](${e.url}) — ${e.users} users / ${e.events} events, last seen ${(e.lastSeen || '?').slice(0, 10)}, ${oneLine(e.release, 80) || 'no release'}.`;

// The body of a GitHub issue: the lines the collect step reads (Sentry's, `Waiting on:`) are written here, never by
// Claude.
export function issueBody(e, hasFix) {
  const waits = e.bucket !== 'noise' && !hasFix && !e.deferFix && !e.quiet;
  const head = waits ? [`Waiting on: ${PERSON} (${e.waitingOn || 'read the analysis below and decide'})`, sentryLine(e)] : [sentryLine(e)];
  const tail = e.bucket === 'noise' ? '\n\nThe next triage run ignores it in Sentry until it escalates.' : e.quiet ? `\n\nWaiting on: no recurrence in ${e.quiet}, then close` : '';
  const root = e.bucket === 'unverified' && !/root cause[^A-Za-z0-9]{0,12}UNVERIFIED/i.test(e.body) ? '\n\n## Root cause\nUNVERIFIED' : '';
  return { body: `${head.join('\n')}\n\n${e.body}${root}${tail}`, waits };
}
// A fork's text may go to its parent only without a value of this organisation.
export function leaks(text, sentry, e) {
  const values = [e.shortId, sentry.org, sentry.project, sentry.repo, (sentry.repo || '').split('/')[0], e.url].filter((v) => v && v.length > 2);
  if (/sentry\.io/i.test(text)) return 'sentry.io';
  return values.find((v) => text.toLowerCase().includes(String(v).toLowerCase())) || null;
}

function publish() {
  const dir = resolve(opt('--dir', '.'));
  const root = resolve(opt('--repo-dir', '.'));
  const sentry = readJson(join(dir, 'sentry.json'));
  const repo = sentry.repo;
  const proof = existsSync(join(dir, 'proof.json')) ? readJson(join(dir, 'proof.json')) : {};
  const proposal = (() => { try { return readJson(join(dir, 'proposal.json')); } catch { return null; } })();
  // The plan again, from Claude's files, here: the one of the job before ran beside the repository's code.
  const plan = proposal ? planOf(sentry, proposal, dir, root, Number(process.env.MAX_PRS || 3)) : null;
  const done = { handled: [], deferred: plan?.deferred || [], refused: plan?.refused || [] };
  const max = Number(process.env.MAX_ATTEMPTS || 3);
  const save = () => writeFileSync(join(dir, 'triage.json'), JSON.stringify(done, null, 2));
  if (!plan) { console.log('No proposal: nothing published.'); return; }
  const branch0 = git(root, 'rev-parse', 'HEAD');
  const made = new Set();
  const label = (r, names) => { for (const n of names) if (!made.has(`${r} ${n}`)) { made.add(`${r} ${n}`); try { gh(['label', 'create', n, '-R', r, '--color', LABELS[n][0], '--description', LABELS[n][1]]); } catch { /* there already */ } } };
  const create = (r, title, body, names) => { label(r, names); return gh(['issue', 'create', '-R', r, '--title', title, '--body-file', '-', ...names.flatMap((n) => ['--label', n])], body).split('\n').pop(); };
  let parentHead = null;
  const parentRef = () => {
    if (parentHead === null) {
      const base = gh(['api', `repos/${sentry.parent}`, '--jq', '.default_branch']);
      git(root, 'fetch', '--quiet', '--no-tags', `https://github.com/${sentry.parent}.git`, base);
      parentHead = { base, sha: git(root, 'rev-parse', 'FETCH_HEAD') };
    }
    return parentHead;
  };
  // Shared code: in a fork, every file concerned is the parent's own, byte for byte.
  const isShared = (e) => {
    const files = e.fix ? e.fix.files : e.files;
    if (!sentry.parent || !e.shared?.title || !files.length || e.kind === 'repair') return false;
    const { sha } = parentRef();
    return spawnSync('git', ['-C', root, 'diff', '--quiet', branch0, sha, '--', ...files]).status === 0
      && files.some((f) => spawnSync('git', ['-C', root, 'cat-file', '-e', `${sha}:${f}`]).status === 0);
  };
  const pushFix = (e, target, base, issueRef, withSentry) => {
    const name = e.kind === 'repair' ? e.pr.branch : `fix/sentry-${e.fix.slug}`;
    git(root, 'checkout', '--quiet', '--detach', base);
    git(root, 'apply', '--index', join(dir, 'fixes', `${e.fix.slug}.patch`));
    git(root, '-c', 'user.name=github-actions[bot]', '-c', 'user.email=41898282+github-actions[bot]@users.noreply.github.com', 'commit', '--quiet', '-m', e.fix.title);
    // A new fix never overwrites a branch; a repair replaces only the commit the collect step saw.
    // Ready before the push: the PR workflow merges on the push's event, never on `ready_for_review`.
    if (e.kind === 'repair' && e.pr.draft) gh(['pr', 'ready', String(e.pr.n), '-R', target]);
    const lease = e.kind === 'repair' ? `--force-with-lease=refs/heads/${name}:${e.pr.head}` : `--force-with-lease=refs/heads/${name}:`;
    git(root, 'push', '--quiet', lease, `https://github.com/${target}.git`, `HEAD:refs/heads/${name}`);
    const body = `Fixes ${issueRef}.\n${withSentry ? `Sentry: [${e.shortId}](${e.url})\n` : ''}\n${e.fix.body}\n\nProven before this PR: ${proof[e.fix.slug].why}.\n\n<!-- kskill-heal-attempt: ${e.attempt} -->`;
    if (e.kind === 'repair') {
      gh(['pr', 'edit', String(e.pr.n), '-R', target, '--title', e.fix.title, '--body-file', '-'], body);
      return e.pr.url;
    }
    label(target, ['kheona']);
    return gh(['pr', 'create', '-R', target, '--head', name, '--base', gh(['api', `repos/${target}`, '--jq', '.default_branch']), '--title', e.fix.title, '--label', 'kheona', '--body-file', '-'], body).split('\n').pop();
  };
  for (const e of plan.entries) {
    const rec = { shortId: e.shortId, bucket: e.bucket, op: null, issue: e.ticket?.url || null, pr: null, repo, why: e.why };
    try {
      if (e.fix && proof[e.fix.slug]?.ok !== true) { e.fixRefused = proof[e.fix.slug]?.why || 'not proven'; e.fix = null; }
      if (e.fixRefused) rec.fixRefused = e.fixRefused;
      // A refused fix is tried again by the next runs, which read why, `max` times in all; then, or at once when the fix
      // is a person's to make, the issue waits on a person. One there was no room for is not a refusal.
      const counted = !!e.fixRefused && !e.fixLater && e.kind !== 'repair';
      const tries = e.refusedBefore + 1;
      const retry = counted && !e.fixPerson && tries < max && (!e.ticket || e.ticket.repo === repo);
      if (counted) e.deferFix = retry;
      const refusal = counted ? `A fix was proposed and refused by the checks (${tries} of ${max}): ${oneLine(clean(e.fixRefused, 400), 400)}` : '';
      const notTried = refusal ? `\n\n${refusal}` : e.fixRefused ? `\n\nA fix was proposed and not opened: ${oneLine(clean(e.fixRefused, 400), 400)}` : '';
      let shared = isShared(e);
      if (shared) {
        const patch = e.fix ? readFileSync(join(dir, 'fixes', `${e.fix.slug}.patch`), 'utf8') : '';
        const found = leaks([e.shared.title, e.shared.body, e.fix ? `${e.fix.title}\n${e.fix.body}\n${e.fix.slug}\n${patch}` : ''].join('\n'), sentry, e);
        if (found) { shared = false; rec.sharedRefused = 'the text for the parent names a value of this organisation'; }
      }
      let ref = e.ticket ? `#${e.ticket.n}` : null;
      let theirs = null;
      if (shared) {
        const url = create(sentry.parent, e.shared.title, e.shared.body, ['kheona', 'bug']);
        theirs = { url, ref: `#${url.split('/').pop()}` };
        rec.shared = url;
      }
      const hasFix = !!e.fix;
      if (e.kind === 'new' || (e.kind === 'regressed' && !e.ticket)) {
        const b = issueBody(shared && !hasFix ? { ...e, deferFix: true } : e, hasFix);
        const names = ['kheona', 'bug', ...(e.bucket === 'noise' ? ['sentry-noise'] : []), ...(b.waits ? ['waiting'] : []), ...(e.deferFix && !hasFix && (retry || e.bucket === 'real') ? [DEFERRED] : [])];
        rec.issue = create(repo, e.title, `${b.body}${theirs ? `\n\nTracked where the code is shared: ${theirs.url}` : ''}${notTried}`, names);
        rec.op = 'created';
        ref = `#${rec.issue.split('/').pop()}`;
        if (e.bucket === 'noise') gh(['issue', 'close', ref.slice(1), '-R', repo, '--reason', 'not planned']);
      } else {
        const where = e.ticket.repo;
        const n = String(e.ticket.n);
        if (e.kind === 'regressed') { gh(['issue', 'reopen', n, '-R', where]); rec.op = 'reopened'; } else rec.op = e.kind === 'recurring' ? 'investigated' : 'updated';
        const line = where === repo ? `${sentryLine(e)}\n\n` : '';
        if (e.kind !== 'fix' || !hasFix) gh(['issue', 'comment', n, '-R', where, '--body-file', '-'], `${line}${e.body || e.why || 'Looked at again.'}${notTried}`);
        // Out of the queue with no fix: refused for good, or Claude found none.
        const stuck = !hasFix && !e.deferFix && (counted || e.kind === 'fix');
        if (where === repo) {
          // The recorded counts move, so the next run looks again only if the error grows.
          const now = gh(['issue', 'view', n, '-R', where, '--json', 'body', '--jq', '.body']);
          let next = now.split('\n').map((l) => (/^\s*Sentry: \[/.test(l) && l.includes(`[${e.shortId}]`) ? sentryLine(e) : l))
            .filter((l, i) => !((hasFix || retry) && i === 0 && /^\s*Waiting on:/i.test(l)) && !(refusal && REFUSED.test(l))).join('\n');
          if (refusal) next = `${next.trimEnd()}\n\n${refusal}`;
          if (stuck && e.quiet) next = `${next.trimEnd()}\n\nWaiting on: no recurrence in ${e.quiet}, then close`;
          else if (stuck && !/^\s*Waiting on:/i.test(next)) next = `Waiting on: ${PERSON} (${e.waitingOn || 'read the analysis below and decide'})\n${next}`;
          if (next !== now) gh(['issue', 'edit', n, '-R', where, '--body-file', '-'], next);
        }
        const add = ['bug', ...(e.deferFix && !hasFix && e.kind !== 'repair' ? [DEFERRED] : []), ...(stuck && !e.quiet && where === repo ? ['waiting'] : [])];
        label(where, add);
        gh(['issue', 'edit', n, '-R', where, '--add-label', add.join(',')]);
        // One label at a time: gh refuses the whole edit when one is not on the repository.
        for (const l of hasFix ? [DEFERRED, 'waiting'] : retry ? ['waiting'] : stuck ? [DEFERRED] : []) try { gh(['issue', 'edit', n, '-R', where, '--remove-label', l]); } catch { /* not there */ }
      }
      // A repair that left no new version counts as one too: the collect step stops at `max` and asks a person.
      if (e.kind === 'repair' && !hasFix) {
        const now = gh(['pr', 'view', String(e.pr.n), '-R', repo, '--json', 'body', '--jq', '.body']);
        gh(['pr', 'edit', String(e.pr.n), '-R', repo, '--body-file', '-'], `${now.replace(ATTEMPT, '').trimEnd()}\n\n<!-- kskill-heal-attempt: ${e.attempt} -->`);
      }
      if (hasFix) {
        if (shared) rec.pr = pushFix(e, sentry.parent, parentRef().sha, theirs.ref, false);
        else if (e.ticket && e.ticket.repo !== repo) rec.why = `${rec.why} (its issue is the parent's: no PR here)`.trim();
        else rec.pr = pushFix(e, repo, branch0, ref, true);
      }
    } catch (err) {
      // One entry that fails (GitHub's answer, never a token) leaves the others alone.
      rec.op = rec.op || 'failed';
      rec.error = oneLine(String(err.stderr || err.message).split('\n')[0], 200);
    } finally {
      try { git(root, 'reset', '--hard', '--quiet'); git(root, 'checkout', '--quiet', '--detach', branch0); } catch { /* the next one says so */ }
    }
    done.handled.push(rec);
    save();
    console.log(`- ${rec.shortId} ${rec.bucket} ${rec.op} ${rec.issue || ''} ${rec.pr || ''}${rec.fixRefused ? ` (fix refused: ${rec.fixRefused})` : ''}${rec.error ? ` (failed: ${rec.error})` : ''}`);
  }
  save();
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  if (cmd === 'check') check();
  else if (cmd === 'prove') prove();
  else if (cmd === 'publish') publish();
  else if (cmd === 'paths') {
    const bad = readFileSync(0, 'utf8').split('\n').filter((p) => p && protectedPath(p));
    if (bad.length) { console.log(bad.join(', ')); process.exitCode = 3; }
  } else { console.error('usage: kskill-sentry-fix.mjs {check|prove|publish|paths} --dir DIR'); process.exit(64); }
}
