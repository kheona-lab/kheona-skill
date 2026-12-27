// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// A failed run, repaired at once (kskill-inbox-repair.yml): this script decides what may be done about it and does every
// write; Claude, between the two, reads the logs and the code with no access to GitHub and leaves a proposal.
//
//   node kskill-repair.mjs collect --run ID --out DIR    the failed run -> DIR/repair.json: what to do (`mode`) and the
//                                 end of each failed job's log. Runs a transient failure again, once, and stops there
//   node kskill-repair.mjs publish --dir DIR [--repo-dir .]   DIR/proposal.json + DIR/fix.patch -> the write `mode` allows
//
// mode, from the run alone:
//   push     an automation's PR (Renovate, a library or SDK bump, doctor/, claude/): a commit on its branch, twice at
//            most; the PR's own CI, then Claude's review, judge it. Without a fix, a comment
//   comment  a person's PR, not a draft: one comment, updated in place, three times at most. Its branch is never touched
//   pr       the default branch or a version tag: a doctor/repair- PR, two in three days at most; without a fix, one issue per workflow
//   none     nothing to do: `why` says it (superseded, a fork, a release PR, the limit reached...)
// Env: GH_REPO, KSKILL_BOT, DEFAULT_BRANCH, and gh signed in as the App.
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { jobLog, tail } from './kskill-job-log.mjs';
import { clean, isTest, protectedPath } from './kskill-sentry-fix.mjs';

export const MAX_PUSHES = 2;
export const MAX_COMMENTS = 3;
const MAX_FILES = 20;
const MAX_LINES = 800;
const TRAILER = 'Kskill-Repair';
const MARK = /<!-- kskill-repair: (\d+) ([0-9a-f]{40}) -->/;
const WORKFLOWS = ['kskill-pr.yml', 'kskill-main.yml', 'kskill-deploy.yml'];
const AUTOMATION = /^(renovate\/|doctor\/|claude\/|chore\/bump-lib|chore\/refresh-)/;
// Dependencies, on an automation's PR only: what such a PR is about.
const MANIFEST = /(^|\/)(package(-lock)?\.json|pubspec\.(yaml|lock)|Pipfile(\.lock)?|pyproject\.toml|requirements[^/]*\.txt)$/;
const LOCK = /(^|\/)(package-lock\.json|pubspec\.lock|Pipfile\.lock)$/;
// The machine or the network, never the code. Only what no code defect prints.
const TRANSIENT = /lost communication with the server|The runner has received a shutdown signal|\b(ECONNRESET|ETIMEDOUT|EAI_AGAIN)\b|TLS handshake timeout|(502 Bad Gateway|503 Service Unavailable|504 Gateway Time-?out)|toomanyrequests|No space left on device/i;

const oneLine = (s, max) => String(s ?? '').replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);
export const transient = (log) => TRANSIENT.test(log);

// What may be done about a failed run. Pure: `run` is GitHub's workflow run, `pr` the open PR of its branch or null,
// `state` { fork, defaultBranch, head (of the default branch), bot, pushes, comments, said (sha), openRepair }.
export function decide(run, pr, state) {
  const none = (why) => ({ mode: 'none', why });
  const file = String(run.path || '').split('/').pop().split('@')[0];
  if (!WORKFLOWS.includes(file)) return none(`${file || 'that run'} is not a workflow this repairs`);
  if (state.fork) return none('a fork: its code is repaired in the parent');
  if (run.head_repository?.full_name !== state.repo) return none('from another repository');
  if (run.conclusion !== 'failure') return none(`the run ended ${run.conclusion || run.status}`);
  if (file === 'kskill-pr.yml') {
    if (run.event !== 'pull_request' || !pr) return none('no open pull request');
    if (pr.head !== run.head_sha) return none('the pull request moved on');
    if (/^release-please--/.test(pr.branch)) return none('release-please\'s own pull request');
    if (/^fix\/sentry-/.test(pr.branch)) return { mode: 'sentry', why: 'the Sentry triage repairs its own fixes' };
    if (pr.branch === 'chore/sync-upstream') return none('an upstream sync');
    if (AUTOMATION.test(pr.branch) && pr.author === state.bot) {
      return state.pushes >= MAX_PUSHES ? none(`${MAX_PUSHES} repairs did not pass: left for the doctor or a person`) : { mode: 'push', attempt: state.pushes + 1 };
    }
    if (pr.draft) return none('a draft');
    if (state.said === run.head_sha) return none('already explained');
    return state.comments >= MAX_COMMENTS ? none(`${MAX_COMMENTS} comments already`) : { mode: 'comment', attempt: state.comments + 1 };
  }
  const tag = file === 'kskill-deploy.yml';
  if (!tag && run.head_branch !== state.defaultBranch) return none('not the default branch');
  if (!tag && run.head_sha !== state.head) return none('a later commit is on the default branch: its own run decides');
  if (state.openRepair) return none(`a repair is already open: ${state.openRepair}`);
  return { mode: 'pr', attempt: (state.merged || 0) + 1 };
}

// A repair's patch: null when it may be used, else why not. `deps`: an automation's PR, where a manifest may change.
export function refuse(file, repoDir, deps) {
  if (!existsSync(file) || !statSync(file).size) return 'no patch';
  if (statSync(file).size > 3_000_000) return 'the patch is over 3 MB';
  const text = readFileSync(file, 'utf8');
  if (/^GIT binary patch|^Binary files /m.test(text)) return 'a binary change';
  if (/^(old|new) mode |^(new|deleted) file mode (?!100644$)/m.test(text)) return 'a file mode, a link or a submodule';
  if (/^(rename|copy) (from|to) /m.test(text)) return 'a rename or a copy';
  const r = spawnSync('git', ['-C', repoDir, 'apply', '--numstat', '-z', resolve(file)], { encoding: 'utf8' });
  if (r.status !== 0) return `not a patch git reads: ${oneLine(r.stderr, 160)}`;
  const rows = r.stdout.split('\0').filter(Boolean).map((l) => l.split('\t'));
  const files = rows.map((x) => x[2]);
  if (!files.length) return 'an empty patch';
  if (files.some((p) => p.startsWith('/') || p.split('/').some((s) => s === '..' || s.toLowerCase() === '.git'))) return 'a path outside the repository';
  const kept = files.filter((p) => protectedPath(p) && !(deps && MANIFEST.test(p)));
  if (kept.length) return `touches ${kept.join(', ')}, which a person changes`;
  const lines = rows.filter((x) => !LOCK.test(x[2])).reduce((n, x) => n + Number(x[0]) + Number(x[1]), 0);
  if (files.length > MAX_FILES || lines > MAX_LINES) return `${files.length} files, ${lines} lines: not a small repair`;
  // A test that is in the way is a person's to remove; one that only loses lines is the same thing.
  const lost = rows.filter((x) => isTest(x[2]) && Number(x[1]) > Number(x[0])).map((x) => x[2]);
  if (lost.length) return `takes lines away from ${lost.join(', ')}`;
  if (/^\+(?!\+\+).*(\b(it|test|describe)\.(skip|todo|only)\b|\bskip:\s*(true|['"])|@pytest\.mark\.(skip|xfail)|# (noqa|type: ignore|pylint: disable)|eslint-disable|oxlint-disable|@ts-(ignore|expect-error|nocheck)|\/\/ ignore(_for_file)?:)/m.test(text)) return 'skips a test or silences a check';
  const dry = spawnSync('git', ['-C', repoDir, 'apply', '--check', resolve(file)], { encoding: 'utf8' });
  return dry.status === 0 ? null : `does not apply: ${oneLine(dry.stderr, 160)}`;
}

const gh = (args, input) => execFileSync('gh', args, { encoding: 'utf8', maxBuffer: 64 << 20, stdio: ['pipe', 'pipe', 'inherit'], input: input ?? '' }).trim();
const api = (path, jq) => gh(['api', path, ...(jq ? ['--jq', jq] : [])]);
const git = (cwd, ...a) => execFileSync('git', ['-c', 'core.hooksPath=/dev/null', '-C', cwd, ...a], { encoding: 'utf8' }).trim();
const [cmd, ...rest] = process.argv.slice(2);
const opt = (name, dflt) => { const i = rest.indexOf(name); return i >= 0 ? rest[i + 1] : dflt; };
const repo = process.env.GH_REPO;
const bot = `app/${String(process.env.KSKILL_BOT || '').replace(/\[bot\]$/, '')}`;
const pause = (s) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, s * 1000);
const commentOf = (n) => JSON.parse(api(`repos/${repo}/issues/${n}/comments?per_page=100`)).filter((c) => c.user?.login === process.env.KSKILL_BOT && MARK.test(c.body || '')).pop() || null;

function collect() {
  const id = opt('--run', '');
  if (!/^[1-9]\d*$/.test(id)) throw new Error(`not a run id: "${id}"`);
  const dir = opt('--out', '.');
  mkdirSync(dir, { recursive: true });
  // The job that asked for this repair is part of the run: it ends in a moment.
  let run = JSON.parse(api(`repos/${repo}/actions/runs/${id}`));
  const every = Number(process.env.KSKILL_REPAIR_INTERVAL ?? 15);
  for (let i = 0; run.status !== 'completed' && i < 40; i += 1) { pause(every); run = JSON.parse(api(`repos/${repo}/actions/runs/${id}`)); }
  const main = process.env.DEFAULT_BRANCH || 'main';
  const state = { repo, bot, defaultBranch: main, fork: api(`repos/${repo}`, '.fork') === 'true', head: api(`repos/${repo}/commits/${main}`, '.sha'), pushes: 0, comments: 0, said: null, openRepair: null, merged: 0 };
  let pr = null;
  if (run.event === 'pull_request') {
    const p = JSON.parse(gh(['pr', 'list', '-R', repo, '--state', 'open', '--head', run.head_branch, '--json', 'number,author,headRefName,headRefOid,isDraft,isCrossRepository,commits,url']))
      .find((x) => !x.isCrossRepository);
    if (p) {
      pr = { n: p.number, url: p.url, author: p.author.login, branch: p.headRefName, head: p.headRefOid, draft: p.isDraft };
      state.pushes = p.commits.filter((c) => new RegExp(`^${TRAILER}:`, 'm').test(c.messageBody || '')).length;
      const said = commentOf(p.number)?.body.match(MARK);
      if (said) { state.comments = Number(said[1]); state.said = said[2]; }
    }
  } else {
    state.openRepair = gh(['pr', 'list', '-R', repo, '--state', 'open', '--limit', '100', '--json', 'headRefName,url', '--jq', '[.[] | select(.headRefName | startswith("doctor/repair-")) | .url][0] // ""']) || null;
    // Repairs merged in the last three days that did not settle it: past the limit, a person's.
    const since = new Date(Date.now() - 3 * 864e5).toISOString();
    state.merged = Number(gh(['pr', 'list', '-R', repo, '--state', 'merged', '--limit', '50', '--json', 'headRefName,mergedAt', '--jq', `[.[] | select((.headRefName | startswith("doctor/repair-")) and .mergedAt > "${since}")] | length`])) || 0;
  }
  let what = decide(run, pr, state);
  const failures = [];
  if (!['none', 'sentry'].includes(what.mode)) {
    const jobs = JSON.parse(api(`repos/${repo}/actions/runs/${id}/jobs?filter=latest&per_page=100`)).jobs.filter((j) => j.conclusion === 'failure');
    for (const j of jobs.slice(0, 5)) {
      let log = '';
      try { log = tail(jobLog(repo, j.id)); } catch (e) { log = '(the log could not be read)'; console.log(`::warning::The log of "${oneLine(j.name, 80)}" could not be read (${oneLine(e.stderr || e.message, 120)}).`); }
      failures.push({ job: j.name, url: j.html_url, step: j.steps?.find((s) => s.conclusion === 'failure')?.name || null, log });
    }
    if (!failures.length) what = { mode: 'none', why: 'no failed job in the run' };
    else if (run.run_attempt === 1 && failures.every((f) => transient(f.log))) {
      gh(['run', 'rerun', id, '-R', repo, '--failed']);
      what = { mode: 'none', why: 'the machine or the network failed, not the code: its failed jobs run again' };
    }
  }
  if (what.mode === 'sentry') {
    gh(['workflow', 'run', 'kskill-inbox.yml', '-R', repo, '--ref', main, '-f', 'job=sentry-triage']);
    what = { mode: 'none', why: `${what.why}: started` };
  }
  const out = { ...what, repo, run: { id, url: run.html_url, name: run.name, sha: run.head_sha, ref: run.head_branch }, pr, failures };
  writeFileSync(join(dir, 'repair.json'), JSON.stringify(out, null, 2));
  console.log(`${run.name} (${run.html_url}): ${out.mode === 'none' ? `nothing to repair here, ${out.why}` : `${out.mode}, attempt ${out.attempt}`}.`);
  if (process.env.GITHUB_OUTPUT) writeFileSync(process.env.GITHUB_OUTPUT, `mode=${out.mode}\nsha=${run.head_sha}\n`, { flag: 'a' });
}

function publish() {
  const dir = resolve(opt('--dir', '.'));
  const root = resolve(opt('--repo-dir', '.'));
  const r = JSON.parse(readFileSync(join(dir, 'repair.json'), 'utf8'));
  const p = (() => { try { return JSON.parse(readFileSync(join(dir, 'proposal.json'), 'utf8')); } catch { return null; } })();
  const say = (s) => console.log(s);
  if (!p) { say('No proposal: the investigation did not finish. The doctor looks at the failure on its next run.'); process.exitCode = 1; return; }
  const cause = clean(p.cause, 1500) || 'Not found.';
  const where = oneLine(clean(p.where, 300), 200).replace(/`/g, '');
  const action = oneLine(clean(p.action, 600), 300);
  const what = `${cause}${where ? `\n\nWhere: \`${where}\`` : ''}`;
  const from = `[${oneLine(r.run.name, 80)}](${r.run.url})`;
  const patch = join(dir, 'fix.patch');
  let refused = r.mode === 'comment' || !p.fix ? 'none proposed' : refuse(patch, root, r.mode === 'push');
  const title = (() => { const t = oneLine(clean(p.fix?.title, 200), 100); return /^(fix|test|chore|ci|build|refactor)(\([A-Za-z0-9._/-]+\))?: \S/.test(t) ? t : `fix: ${t || 'the failing checks'}`; })();
  const commit = () => {
    git(root, 'apply', '--index', patch);
    // Not the author Renovate ignores or its own: Renovate leaves a branch someone else committed to alone.
    git(root, '-c', 'user.name=Kheona repair', '-c', 'user.email=repair@kheona-skill.invalid', 'commit', '--quiet', '-m', title, '-m', `${TRAILER}: ${r.run.url}`);
  };
  const label = (n, color, text) => { try { gh(['label', 'create', n, '-R', repo, '--color', color, '--description', text]); } catch { /* there already */ } };
  const comment = (n, body) => {
    const now = commentOf(n);
    // The App's own comment naming @claude starts it (kskill-claude.yml): never from here, whatever a log or a proposal says.
    const text = `<!-- kskill-repair: ${Number(now?.body.match(MARK)[1] || 0) + 1} ${r.run.sha} -->\n${body}`.replace(/@(?=claude)/gi, '@\u200b');
    if (now) gh(['api', '-X', 'PATCH', `repos/${repo}/issues/comments/${now.id}`, '-F', 'body=@-'], text);
    else gh(['pr', 'comment', String(n), '-R', repo, '--body-file', '-'], text);
  };
  if (r.pr && api(`repos/${repo}/pulls/${r.pr.n}`, '"\\(.state) \\(.head.sha)"') !== `open ${r.run.sha}`) { say(`PR #${r.pr.n} moved on: nothing published.`); return; }

  if (r.mode === 'comment') {
    const raw = String(p.suggestion || '').replace(/\r/g, '').slice(0, 4000);
    const fence = '`'.repeat(Math.max(3, ...[...raw.matchAll(/`+/g)].map((m) => m[0].length + 1)));
    const suggestion = raw.trim() ? `\n\n**Suggested fix**\n\n${fence}\n${raw}\n${fence}` : action ? `\n\n**Suggested fix:** ${action}` : '';
    comment(r.pr.n, `**Why the checks failed** (${r.run.sha.slice(0, 7)}, ${from})\n\n${what}${suggestion}\n\n_Your branch is untouched. To have it fixed here, mention Claude (its name after an @) and say what you want._`);
    say(`PR #${r.pr.n}: the cause and a suggestion, in its comment.`);
    return;
  }
  if (r.mode === 'push') {
    if (!refused) {
      git(root, 'checkout', '--quiet', '--detach', r.run.sha);
      commit();
      // Labelled before the push: the run it starts merges nothing marked so without a clean review.
      label('repaired', '1D76DB', 'Carries a repair Claude wrote: merges only on a clean review');
      gh(['pr', 'edit', String(r.pr.n), '-R', repo, '--add-label', 'repaired']);
      git(root, 'push', '--quiet', `--force-with-lease=refs/heads/${r.pr.branch}:${r.run.sha}`, `https://github.com/${repo}.git`, `HEAD:refs/heads/${r.pr.branch}`);
      say(`PR #${r.pr.n}: repair ${r.attempt} of ${MAX_PUSHES} pushed, its checks run again.`);
    } else {
      comment(r.pr.n, `**Why the checks failed** (${r.run.sha.slice(0, 7)}, ${from})\n\n${what}\n\nNot repaired: ${p.fix ? oneLine(clean(refused, 400), 300) : 'no safe small fix'}.${action ? `\n\nNext: ${action}` : ''}`);
      say(`PR #${r.pr.n}: explained, not repaired (${refused}).`);
    }
    return;
  }
  // The default branch, or a release.
  if (!refused && r.attempt > MAX_PUSHES) refused = `${MAX_PUSHES} repairs merged in three days did not settle it`;
  const base = process.env.DEFAULT_BRANCH || 'main';
  if (!refused) {
    git(root, 'checkout', '--quiet', '--detach', `origin/${base}`);
    refused = refuse(patch, root, false);
  }
  if (!refused) {
    commit();
    const name = `doctor/repair-${r.run.sha.slice(0, 7)}-${r.run.id}`;
    git(root, 'push', '--quiet', `--force-with-lease=refs/heads/${name}:`, `https://github.com/${repo}.git`, `HEAD:refs/heads/${name}`);
    label('kheona', '5319E7', 'Filed by the Kheona automation');
    const url = gh(['pr', 'create', '-R', repo, '--head', name, '--base', base, '--title', title, '--label', 'kheona', '--body-file', '-'],
      `Repairs ${from}, which failed on ${r.run.sha.slice(0, 7)}.\n\n${what}\n\n${clean(p.fix.body, 3000)}\n\nOpened by the Kheona doctor's repair.`).split('\n').pop();
    say(`Repair opened: ${url}`);
    return;
  }
  // The doctor closes this issue once the workflow is green again: its last line and the run's link are what it reads.
  const heading = `Workflow failing: ${oneLine(r.run.name, 80)}`;
  const body = `Waiting on: a person (${(action || 'read the cause below and decide').replace(/[()]/g, '')})\n\n${from} failed on ${r.run.sha.slice(0, 7)} (${r.failures.map((f) => oneLine(f.job, 80)).join(', ')}).\n\n## Cause\n${what}\n\n## Not repaired\n${p.fix ? oneLine(clean(refused, 400), 300) : 'No safe small fix in this repository.'}\n\nOpened by the Kheona doctor's repair (kskill-rules.workflows.default-branch-green).`;
  const open = JSON.parse(gh(['issue', 'list', '-R', repo, '--state', 'open', '--limit', '200', '--json', 'number,title,author'])).find((i) => i.title === heading && i.author?.login === bot);
  if (open) { gh(['issue', 'edit', String(open.number), '-R', repo, '--body-file', '-'], body); say(`Issue #${open.number} updated.`); return; }
  label('kheona', '5319E7', 'Filed by the Kheona automation'); label('bug', 'd73a4a', "Something isn't working"); label('waiting', 'FBCA04', 'Waiting on something outside this repo — the issue says what');
  say(`Issue filed: ${gh(['issue', 'create', '-R', repo, '--title', heading, '--label', 'kheona', '--label', 'bug', '--label', 'waiting', '--body-file', '-'], body).split('\n').pop()}`);
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  if (cmd === 'collect') collect();
  else if (cmd === 'publish') publish();
  else { console.error('usage: kskill-repair.mjs collect --run ID --out DIR | publish --dir DIR'); process.exit(64); }
}
