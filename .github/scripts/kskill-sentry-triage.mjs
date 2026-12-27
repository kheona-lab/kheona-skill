// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// the deterministic half of the inbox's sentry-triage job (.github/workflows/kskill-inbox.yml): reads
// this repository's own Sentry project with its own token, keeps Sentry in step with GitHub, and decides nothing a
// model should.
//
//   node kskill-sentry-triage.mjs collect --out DIR/sentry.json   every unresolved issue of the project (90 days, all
//                                 pages), each with the GitHub issues and PRs already naming it, and the latest event
//                                 of every new one; then Sentry follows GitHub (below)
//   node kskill-sentry-triage.mjs result --dir DIR [--run-url U]  DIR/sentry.json + DIR/triage.json (Claude's) ->
//                                 DIR/result.json, the run's outcome the Kheona doctor reads; printed as a summary
//
// collect reads SENTRY_ORG, SENTRY_PROJECT, SENTRY_URL (default https://sentry.io), SENTRY_AUTH_TOKEN, GITHUB_REPOSITORY,
// and GH_TOKEN for `gh` (this repository's issues and PRs, and its parent's when it is a fork). Its `status`:
//   collected        the list is there (`issues`, `priority`: the new ones by users affected, then events)
//   token-error      Sentry refused the token (401/403: a token without event:read, event:write, project:read, org:read, such as
//                    an org auth token made for symbol uploads): {"error": "token cannot read issues", "httpStatus": 403}
//   not-configured   a variable or the token is missing (`missing` names them, never a value)
//   error            Sentry unreachable or another HTTP error (`error`)
// It always exits 0 with the file written, so the run stays green and the doctor reports the status per repository.
// Never prints the token.
//
// Sentry follows GitHub . An unresolved Sentry issue whose
// every GitHub issue naming it is closed (and at least one names it) is updated in Sentry, with a comment linking it:
//   closed as fixed, and a merged PR names it    resolved in the next release (main ships at the next prod release)
//   closed as fixed, no PR (config, infra, data) resolved
//   closed as noise (label sentry-noise) or not planned   ignored until it escalates
// Sentry reopens a resolved issue itself when it comes back (`substatus: regressed`) and an ignored one when it
// escalates: only then is the issue `regressed` here, and its GitHub issue reopened by the triage (noise: only when it
// escalates; a regressed noise issue is ignored again). `reconciled` lists
// each update; a token Sentry refuses to write with (it needs event:write) stops them: `writeStatus: token-cannot-write`.
// `fixQueue`: open GitHub issues labelled `sentry: fix deferred`, a real issue whose fix PR a run had no room for.
//
// Quiet issues close themselves. An open GitHub issue with the line `Waiting on: no recurrence in <k> releases, then
// close` (a one-off the triage could not tie to the code) is closed as completed, with the evidence, once <k> releases
// of the project were created after its Sentry issue was last seen. Completed, not "not planned": if the error comes
// back, Sentry reopens it as regressed and the triage reopens the GitHub issue. `quiet` lists each one.
// `Waiting on: no recurrence in <d> days, then close` (a cause fixed outside the code: configuration, a secret,
// infrastructure, data) closes the same way once the Sentry issue has gone <d> days without an event: such a fix lands
// without a release or a PR, so nothing else would close the issue.
// Recurring UNVERIFIED issues get looked at again. An open GitHub issue whose root cause says UNVERIFIED, with no open PR
// naming it, whose Sentry event count is above the one its Sentry line recorded, is `recurring` (by growth, at most
// MAX_INVESTIGATE, default 2, each with its latest event): the triage investigates it in the code this run.
// `repair`: the triage's own fix PRs that CI or the review stopped, with why, for another version (MAX_ATTEMPTS in all,
// default 3), then a person's.
// Every Sentry issue is a bug. Each open GitHub issue of this repository that names a Sentry issue carries the label
// `bug` (created if missing, never edited): the triage files it so, and collect adds it where it is missing. One whose
// body opens with a `Waiting on:` line (no code fix: the action a person must take) carries `waiting` too, the label
// the map's "Needs you" reads with that line. `labelled` lists each label added.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { PERSON, REFUSED } from './kskill-sentry-fix.mjs';

const [cmd, ...rest] = process.argv.slice(2);
const opt = (name, dflt) => { const i = rest.indexOf(name); return i >= 0 ? rest[i + 1] : dflt; };
const PAGE = 100;
const MAX_PAGES = 20;
const DEFERRED = 'sentry: fix deferred';
const BUG = { name: 'bug', color: 'd73a4a', description: "Something isn't working" };
const WAITING = { name: 'waiting', color: 'FBCA04', description: 'Waiting on something outside this repo — the issue says what' };
// `Waiting on: no recurrence in 3 releases, then close` on a line of its own.
// `Waiting on: no recurrence in 3 releases, then close` or `... in 7 days, then close` on a line of its own.
const QUIET = /^\s*Waiting on: no recurrence in (\d+) (releases?|days?), then close\.?\s*$/im;
const DAY = 86400000;
// The triage's Sentry line: "Sentry: [<shortId>](<url>) — <users> users / <events> events, ...", the body's first line,
// or its second under a `Waiting on:` line.
const COUNTS = /(\d+) users? \/ (\d+) events?/;
const UNVERIFIED = /root cause[^A-Za-z0-9]{0,12}UNVERIFIED/i;
// `text` is the title, then the body.
const sentryLine = (text) => text.split('\n').slice(1).find((l) => /^\s*Sentry:/.test(l)) || '';
const waitsFirst = (text) => /^\s*(?:\*\*)?Waiting on:/i.test(text.split('\n').slice(1).find((l) => l.trim()) || '');
const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'));

class SentryError extends Error { constructor(status, path) { super(`Sentry answered HTTP ${status} for ${path}`); this.status = status; } }
async function sentryRaw(base, token, path, { method = 'GET', body } = {}) {
  const res = await fetch(`${base.replace(/\/$/, '')}/api/0/${path}`, { method,
    headers: { Authorization: `Bearer ${token}`, ...(body ? { 'content-type': 'application/json' } : {}) }, ...(body ? { body: JSON.stringify(body) } : {}) });
  if (!res.ok) throw new SentryError(res.status, path.split('?')[0]);
  return res;
}
const sentry = async (base, token, path, o) => (await sentryRaw(base, token, path, o)).json();
// Every page of a list: Sentry's Link header carries `rel="next"; results="true"; cursor="..."` while more remain.
async function sentryAll(base, token, path) {
  const all = [];
  let cursor = null;
  for (let page = 0; page < MAX_PAGES; page++) {
    const res = await sentryRaw(base, token, `${path}${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`);
    all.push(...(await res.json()));
    const next = (res.headers.get('link') || '').split(',').find((l) => /rel="next"/.test(l) && /results="true"/.test(l));
    cursor = next?.match(/cursor="([^"]+)"/)?.[1] || null;
    if (!cursor) break;
  }
  return all;
}

// The latest event, reduced to what classifies it (environment, release, device) and locates the cause: the app's own
// contexts and the breadcrumbs' data included, where a deliberate report keeps its evidence.
function trimEvent(e) {
  const tag = (k) => (e.tags || []).find((t) => t.key === k)?.value ?? null;
  const exc = (e.entries || []).find((x) => x.type === 'exception')?.data?.values || [];
  const last = exc.at(-1);
  const frames = (last?.stacktrace?.frames || []).filter((f) => f.inApp).slice(-6).reverse()
    .map((f) => `${f.filename || f.module || '?'}:${f.lineNo ?? '?'} ${f.function || ''}`.trim());
  const crumbs = (e.entries || []).find((x) => x.type === 'breadcrumbs')?.data?.values?.slice(-15) || [];
  return { at: e.dateCreated || null, environment: tag('environment'), release: tag('release') ?? e.release?.version ?? null,
    osBuild: tag('os.build'), device: tag('device') ?? e.contexts?.device?.model ?? null, os: tag('os') ?? e.contexts?.os?.name ?? null,
    user: !!e.user, exception: last ? `${last.type || ''}: ${last.value || ''}`.trim() : (e.title || null), frames,
    stack: exc.map((v) => ({ type: v.type, value: v.value,
      frames: (v.stacktrace?.frames || []).slice(-15).map((f) => ({ file: f.filename, line: f.lineNo, fn: f.function, inApp: f.inApp })) })),
    contexts: appContexts(e.contexts),
    breadcrumbs: crumbs.map((b) => ({ at: b.timestamp, category: b.category, message: b.message, level: b.level,
      ...(crumbData(b.data) && { data: crumbData(b.data) }) })) };
}

// The contexts the app set itself (a reported error's own details), not the ones every SDK sends: scalar values only,
// each cut to 300 characters.
const SDK_CONTEXTS = new Set(['app', 'browser', 'culture', 'device', 'os', 'runtime', 'trace', 'gpu', 'response',
  'state', 'flutter_context', 'dart_context', 'missing_instrumentation', 'profile', 'replay', 'feedback', 'user']);
function appContexts(contexts = {}) {
  const out = {};
  for (const [name, values] of Object.entries(contexts || {})) {
    if (SDK_CONTEXTS.has(name) || !values || typeof values !== 'object') continue;
    const kept = Object.fromEntries(Object.entries(values)
      .filter(([k, v]) => k !== 'type' && v !== null && ['string', 'number', 'boolean'].includes(typeof v))
      .map(([k, v]) => [k, typeof v === 'string' ? v.slice(0, 300) : v]));
    if (Object.keys(kept).length) out[name] = kept;
  }
  return out;
}

// What an HTTP or navigation breadcrumb says in its data, where its message is empty: method, URL without its query
// (it may carry tokens) and status.
function crumbData(data) {
  if (!data || typeof data !== 'object') return null;
  const out = {};
  for (const k of ['method', 'status_code', 'reason', 'from', 'to']) if (data[k] != null) out[k] = String(data[k]).slice(0, 120);
  if (typeof data.url === 'string') out.url = data.url.split(/[?#]/)[0].slice(0, 200);
  return Object.keys(out).length ? out : null;
}

const gh = (args) => execFileSync('gh', args, { encoding: 'utf8', maxBuffer: 256 << 20, stdio: ['ignore', 'pipe', 'pipe'] });
// The `Sentry: [<shortId>](<url>)` lines of an issue's comments, by issue: an issue filed under the wrong Sentry issue
// is often put right in a comment. Only that line counts, not a mention in passing, and only from this automation or
// someone who works on the repository: in a public one, a stranger's comment must not hide an error.
function commentLines(repo) {
  const by = new Map();
  const since = new Date(Date.now() - 180 * DAY).toISOString();
  for (const c of JSON.parse(gh(['api', '--paginate', '--slurp', `repos/${repo}/issues/comments?per_page=100&since=${since}`])).flat()) {
    if (!['OWNER', 'MEMBER', 'COLLABORATOR'].includes(c.author_association) && c.user?.login !== (process.env.KSKILL_BOT || 'none')) continue;
    const lines = (c.body || '').split('\n').filter((l) => /^\s*Sentry: \[/.test(l));
    const n = Number(String(c.issue_url || '').split('/').pop());
    if (lines.length) by.set(n, [...(by.get(n) || []), ...lines]);
  }
  return by;
}
// Every issue and PR of a repository (state all): what names a Sentry issue already. null when unreadable.
function githubTexts(repo) {
  let said = new Map();
  try { said = commentLines(repo); } catch { /* the titles and bodies still count */ }
  try {
    return JSON.parse(gh(['api', '--paginate', '--slurp', `repos/${repo}/issues?state=all&per_page=100`])).flat()
      .map((i) => ({ n: i.number, url: i.html_url, state: i.state, closedAt: i.closed_at || null, reason: i.state_reason || null,
        labels: (i.labels || []).map((l) => (typeof l === 'string' ? l : l.name)), pr: !!i.pull_request,
        merged: !!i.pull_request?.merged_at, text: `${i.title}\n${i.body || ''}`, said: i.pull_request ? '' : (said.get(i.number) || []).join('\n') }));
  } catch { return null; }
}
function parentOf(repo) {
  try { return JSON.parse(gh(['api', `repos/${repo}`])).parent?.full_name || null; } catch { return null; }
}

// What Sentry should say about an issue GitHub has closed everywhere: the Sentry update and its comment.
function follow(tickets, known) {
  const noise = tickets.some((k) => (k.labels || []).includes('sentry-noise')) || tickets.every((k) => k.reason === 'not_planned');
  const issue = tickets.find((k) => (k.labels || []).includes('sentry-noise'))?.url || tickets[0].url;
  if (noise) return { op: 'ignored', issue, body: { status: 'ignored', substatus: 'archived_until_escalating', statusDetails: {} },
    note: `Ignored until it escalates: closed on GitHub as noise or not planned, ${issue} (Kheona triage).` };
  const pr = known.find((k) => k.pr && k.merged);
  if (pr) return { op: 'resolved', issue, pr: pr.url, body: { status: 'resolved', statusDetails: { inNextRelease: true } },
    note: `Resolved in the next release: fixed by ${pr.url}, tracked in ${issue} (Kheona triage).` };
  return { op: 'resolved', issue, body: { status: 'resolved', statusDetails: {} },
    note: `Resolved: closed on GitHub as fixed without a PR, ${issue} (Kheona triage).` };
}

async function collect() {
  const file = opt('--out', 'sentry.json');
  const { SENTRY_ORG: org, SENTRY_PROJECT: project, SENTRY_AUTH_TOKEN: token, GITHUB_REPOSITORY: repo } = process.env;
  const region = process.env.SENTRY_URL || 'https://sentry.io';
  const out = { date: new Date().toISOString(), repo: repo || null, parent: null, org: org || null, project: project || null, region,
    status: 'collected', issues: [], priority: [], fixQueue: [], repair: [], reconciled: [], quiet: [], recurring: [], labelled: [] };
  const done = () => {
    // The GitHub texts served the matching; they stay out of the file Claude reads.
    for (const i of out.issues) for (const k of i.known || []) { delete k.text; delete k.said; }
    writeFileSync(file, JSON.stringify(out, null, 2));
    const n = out.priority.length;
    const done2 = (op) => out.reconciled.filter((r) => r.op === op).length;
    console.log(out.status === 'collected' ? `Sentry ${org}/${project}: ${out.issues.length} unresolved issue(s), ${n} that no GitHub issue names yet, ${out.fixQueue.length} waiting for a fix PR, ${out.repair.length} fix PR(s) to repair, ${out.recurring.length} recurring unverified, ${out.quiet.filter((q) => q.op === 'closed').length} closed as quiet, ${out.labelled.filter((l) => l.op === 'labelled' && l.label === 'bug').length} labelled bug, ${out.labelled.filter((l) => l.op === 'labelled' && l.label === 'waiting').length} waiting; in Sentry ${done2('resolved')} resolved, ${done2('ignored')} ignored${out.writeStatus ? ` (${out.writeStatus}: SENTRY_AUTH_TOKEN needs event:write)` : ''}`
      : `Sentry ${org || '?'}/${project || '?'}: ${out.status}${out.error ? `: ${out.error}` : ''}${out.missing ? ` (${out.missing.join(', ')})` : ''}`);
  };
  const missing = Object.entries({ SENTRY_ORG: org, SENTRY_PROJECT: project, SENTRY_AUTH_TOKEN: token }).filter(([, v]) => !v).map(([k]) => k);
  if (missing.length) { Object.assign(out, { status: 'not-configured', missing }); return done(); }
  out.parent = repo ? parentOf(repo) : null;
  let list;
  try {
    list = await sentryAll(region, token, `projects/${org}/${project}/issues/?query=${encodeURIComponent('is:unresolved lastSeen:-90d')}&limit=${PAGE}`);
  } catch (e) {
    if (e.status === 401 || e.status === 403) Object.assign(out, { status: 'token-error', error: 'token cannot read issues', httpStatus: e.status });
    else Object.assign(out, { status: 'error', error: e.message, ...(e.status ? { httpStatus: e.status } : {}) });
    return done();
  }
  const sources = [repo, out.parent].filter(Boolean).map((x) => ({ repo: x, items: githubTexts(x) }));
  if (sources.some((g) => g.items === null)) out.warning = 'GitHub issues unreadable: every Sentry issue is listed as new';
  for (const i of list) {
    const known = sources.flatMap((g) => (g.items || []).filter((t) => t.text.includes(i.shortId) || t.text.includes(`/issues/${i.id}/`) || (i.permalink && t.text.includes(i.permalink)) || t.said.includes(`[${i.shortId}]`))
      .map((t) => ({ repo: g.repo, n: t.n, url: t.url, state: t.state, closedAt: t.closedAt, reason: t.reason, labels: t.labels, pr: t.pr, merged: t.merged, text: t.text })));
    const issue = { id: i.id, shortId: i.shortId, url: i.permalink, title: i.title, culprit: i.culprit || null, level: i.level,
      substatus: i.substatus || null, users: Number(i.userCount || 0), events: Number(i.count || 0), firstSeen: i.firstSeen,
      lastSeen: i.lastSeen, known };
    const tickets = known.filter((k) => !k.pr);
    const closed = tickets.length > 0 && tickets.every((k) => k.state === 'closed');
    // Back after Sentry itself had it resolved or ignored: the triage reopens its GitHub issue. Noise is never back for
    // a regression (a pre-launch robot or a probe fires again by nature, and re-triaging it would loop every day): it is
    // ignored, and only an ignored one that escalates comes back.
    const noise = tickets.some((k) => (k.labels || []).includes('sentry-noise'));
    const back = closed && (issue.substatus === 'escalating' || (issue.substatus === 'regressed' && !noise));
    if (!known.length || back) {
      if (back) issue.regressed = true;
      issue.event = await sentry(region, token, `organizations/${org}/issues/${i.id}/events/latest/`).then(trimEvent, (e) => ({ error: e.message }));
    } else if (closed) issue.follow = follow(tickets, known);
    const queued = tickets.find((k) => k.state === 'open' && (k.labels || []).includes(DEFERRED));
    if (queued) {
      const m = (queued.text || '').match(REFUSED);
      issue.event ||= await sentry(region, token, `organizations/${org}/issues/${i.id}/events/latest/`).then(trimEvent, (e) => ({ error: e.message }));
      out.fixQueue.push({ shortId: i.shortId, url: i.permalink, users: issue.users, events: issue.events, issue: queued.url, repo: queued.repo, n: queued.n,
        ...(m ? { refused: { attempt: Number(m[1]), why: m[2].slice(0, 400) } } : {}) });
    }
    out.issues.push(issue);
  }
  // Sentry follows GitHub: each closed one updated once, with a comment naming what closed it.
  for (const i of out.issues.filter((x) => x.follow)) {
    const f = i.follow;
    const rec = { shortId: i.shortId, url: i.url, op: f.op, issue: f.issue, ...(f.pr ? { pr: f.pr } : {}) };
    if (out.writeStatus) { out.reconciled.push({ ...rec, op: 'skipped' }); continue; }
    try {
      await sentry(region, token, `organizations/${org}/issues/${i.id}/`, { method: 'PUT', body: f.body });
      await sentry(region, token, `organizations/${org}/issues/${i.id}/comments/`, { method: 'POST', body: { text: f.note } }).catch(() => null);
      out.reconciled.push(rec);
    } catch (e) {
      if (e.status === 401 || e.status === 403) out.writeStatus = 'token-cannot-write';
      out.reconciled.push({ ...rec, op: e.status === 401 || e.status === 403 ? 'skipped' : 'failed', error: e.message });
    }
  }
  await quiet(out, region, token, org, project);
  await recurring(out, region, token, org);
  addLabels(out);
  repairs(out);
  out.fixQueue.sort((a, b) => b.users - a.users || b.events - a.events || a.shortId.localeCompare(b.shortId));
  out.priority = out.issues.filter((i) => !i.known.length || i.regressed)
    .map((i) => ({ shortId: i.shortId, users: i.users, events: i.events, url: i.url, ...(i.regressed ? { regressed: true } : {}) }))
    .sort((a, b) => b.users - a.users || b.events - a.events || a.shortId.localeCompare(b.shortId));
  return done();
}

// Close the open GitHub issues waiting for <k> quiet releases once Sentry has seen <k> releases since the last event,
// and those waiting for <d> quiet days once the last event is <d> days old.
async function quiet(out, region, token, org, project) {
  const waiting = out.issues.flatMap((i) => (i.known || []).filter((k) => !k.pr && k.state === 'open' && QUIET.test(k.text || ''))
    .map((k) => { const m = k.text.match(QUIET); return { i, k, need: Number(m[1]), days: m[2].startsWith('day') }; }));
  if (!waiting.length) return;
  let releases = [];
  if (waiting.some((w) => !w.days)) {
    try {
      releases = await sentryAll(region, token, `projects/${org}/${project}/releases/?per_page=${PAGE}`);
    } catch (e) {
      for (const { i, k } of waiting.filter((w) => !w.days)) out.quiet.push({ shortId: i.shortId, issue: k.url, op: 'failed', error: e.message });
      releases = null;
    }
  }
  const now = Date.now();
  for (const { i, k, need, days } of waiting) {
    let rec, note;
    if (days) {
      const quietDays = Math.floor((now - new Date(i.lastSeen)) / DAY);
      rec = { shortId: i.shortId, url: i.url, issue: k.url, lastSeen: i.lastSeen, events: i.events, need, unit: 'days', daysSince: quietDays };
      if (quietDays < need) { out.quiet.push({ ...rec, op: 'waiting' }); continue; }
      note = `No recurrence: ${i.shortId} was last seen ${i.lastSeen} (${i.events} events in all), ${quietDays} days ago, ${need} asked. `
        + 'Closed by the Kheona triage; it reopens if the error comes back.';
    } else {
      if (releases === null) continue;
      const after = releases.filter((r) => new Date(r.dateCreated) > new Date(i.lastSeen)).map((r) => r.version);
      rec = { shortId: i.shortId, url: i.url, issue: k.url, lastSeen: i.lastSeen, events: i.events, need, releasesSince: after.length };
      if (after.length < need) { out.quiet.push({ ...rec, op: 'waiting' }); continue; }
      note = `No recurrence: ${i.shortId} was last seen ${i.lastSeen} (${i.events} events in all), and ${after.length} release(s) `
        + `came out since (newest: ${after.slice(0, 3).join(', ')}), ${need} asked. Closed by the Kheona triage; it reopens if the error comes back.`;
    }
    try {
      gh(['issue', 'comment', String(k.n), '-R', k.repo, '--body', note]);
      gh(['issue', 'close', String(k.n), '-R', k.repo, '--reason', 'completed']);
      out.quiet.push({ ...rec, op: 'closed' });
    } catch (e) {
      out.quiet.push({ ...rec, op: 'failed', error: String(e.stderr || e.message).trim().split('\n')[0] });
    }
  }
}

// Open UNVERIFIED issues that kept firing since they were filed: what the triage investigates in the code this run.
async function recurring(out, region, token, org) {
  const max = Number(process.env.MAX_INVESTIGATE || 2);
  const closedNow = new Set(out.quiet.filter((q) => q.op === 'closed').map((q) => q.issue));
  const found = [];
  for (const i of out.issues) {
    if ((i.known || []).some((k) => k.pr && k.state === 'open')) continue;   // a fix is under way
    for (const k of (i.known || []).filter((x) => !x.pr && x.state === 'open' && !closedNow.has(x.url))) {
      const labels = k.labels || [];
      if (labels.includes('sentry-noise') || labels.includes(DEFERRED) || !UNVERIFIED.test(k.text || '')) continue;
      const line = sentryLine(k.text || '');
      const m = line.includes(`[${i.shortId}]`) && line.match(COUNTS);
      if (!m || i.events <= Number(m[2])) continue;
      found.push({ shortId: i.shortId, url: i.url, users: i.users, events: i.events, before: Number(m[2]), issue: k.url, repo: k.repo, n: k.n, id: i.id });
      break;
    }
  }
  found.sort((a, b) => (b.events - b.before) - (a.events - a.before) || b.users - a.users || a.shortId.localeCompare(b.shortId));
  for (const r of found.slice(0, max)) {
    r.event = await sentry(region, token, `organizations/${org}/issues/${r.id}/events/latest/`).then(trimEvent, (e) => ({ error: e.message }));
    delete r.id;
    out.recurring.push(r);
  }
}

// The fix PRs this triage opened that stopped: CI failed, or Claude's review asked for a change or did not finish. Each is listed with what
// stopped it, and the triage writes a new version of the same PR, at most MAX_ATTEMPTS versions in all (the PR's
// `kskill-heal-attempt` line counts them). Past that a person takes it: its issue opens with a `Waiting on:` line and
// carries `waiting`, which the map's "Needs you" lists.
function repairs(out) {
  const max = Number(process.env.MAX_ATTEMPTS || 3);
  const bot = `app/${(process.env.KSKILL_BOT || '').replace(/\[bot\]$/, '')}`;
  for (const i of out.issues) {
    for (const k of (i.known || []).filter((x) => x.pr && x.state === 'open' && x.repo === out.repo)) {
      let p;
      try {
        p = JSON.parse(gh(['pr', 'view', String(k.n), '-R', k.repo, '--json', 'author,body,comments,headRefName,headRefOid,isDraft,statusCheckRollup,files']));
      } catch { continue; }
      if (p.author?.login !== bot || !p.headRefName?.startsWith('fix/sentry-')) continue;
      const checks = p.statusCheckRollup || [];
      if (checks.some((c) => c.status && c.status !== 'COMPLETED')) continue;   // still running: the next run looks
      const failed = checks.filter((c) => ['FAILURE', 'TIMED_OUT'].includes(c.conclusion));
      const review = (p.comments || []).filter((c) => /^github-actions(\[bot\])?$/.test(c.author?.login || '')
        && c.body.includes(`<!-- kskill-claude-review-verdict: `)).at(-1);
      const said = review?.body.match(/<!-- kskill-claude-review-verdict: ([a-z-]+) ([0-9a-f]{40}) -->/);
      const refused = said && said[2] === p.headRefOid && ['blocking', 'needs-person', 'failed'].includes(said[1]) ? said[1] : null;
      if (!failed.length && !refused) continue;
      const attempt = Number(p.body.match(/<!-- kskill-heal-attempt: (\d+) -->/)?.[1] || 1);
      const ticket = (i.known || []).find((x) => !x.pr && x.state === 'open' && x.repo === out.repo);
      if (!ticket) continue;
      if (attempt >= max) {
        if (waitsFirst(ticket.text || '')) continue;
        try {
          gh(['label', 'create', WAITING.name, '-R', out.repo, '--color', WAITING.color, '--description', WAITING.description]);
        } catch { /* already there */ }
        const op = { shortId: i.shortId, issue: ticket.url, label: WAITING.name };
        try {
          const body = (ticket.text || '').split('\n').slice(1).join('\n');
          gh(['issue', 'edit', String(ticket.n), '-R', out.repo, '--add-label', WAITING.name,
            '--body', `Waiting on: ${PERSON} (finish or close ${k.url}: ${attempt} versions did not pass)\n${body}`]);
          out.labelled.push({ ...op, op: 'labelled' });
        } catch (e) { out.labelled.push({ ...op, op: 'failed', error: String(e.stderr || e.message).trim().split('\n')[0] }); }
        continue;
      }
      out.repair.push({ shortId: i.shortId, url: i.url, users: i.users, events: i.events, issue: ticket.url, repo: out.repo, n: ticket.n, attempt,
        pr: { n: k.n, url: k.url, branch: p.headRefName, head: p.headRefOid, draft: !!p.isDraft }, review: refused ? review.body.replace(/<!--.*?-->/gs, '').trim().slice(0, 3000) : null,
        failed: failed.slice(0, 3).map((c) => ({ check: c.name, log: jobLog(out.repo, c.detailsUrl) })) });
      break;
    }
  }
}
// The end of a failed job's log, where its error is.
function jobLog(repo, url) {
  const id = String(url || '').match(/\/job\/(\d+)/)?.[1];
  if (!id) return null;
  try { return gh(['api', `repos/${repo}/actions/jobs/${id}/logs`]).split('\n').map((l) => l.replace(/^\S+Z /, '')).slice(-80).join('\n').slice(-6000); } catch { return null; }
}

// Every open issue of this repository that names a Sentry issue gets the label `bug` if it lacks it, and `waiting` when
// its body opens with a `Waiting on:` line (not the parent's: a shared fix's issue there names no Sentry issue).
function addLabels(out) {
  const closedNow = new Set(out.quiet.filter((q) => q.op === 'closed').map((q) => q.issue));
  const todo = [];
  const seen = new Set();
  for (const i of out.issues) {
    for (const k of (i.known || []).filter((x) => !x.pr && x.state === 'open' && x.repo === out.repo && !closedNow.has(x.url))) {
      for (const want of [BUG, ...(waitsFirst(k.text || '') ? [WAITING] : [])]) {
        if ((k.labels || []).includes(want.name) || seen.has(`${k.url} ${want.name}`)) continue;
        seen.add(`${k.url} ${want.name}`);
        todo.push({ shortId: i.shortId, issue: k.url, repo: k.repo, n: k.n, label: want });
      }
    }
  }
  for (const want of [BUG, WAITING].filter((w) => todo.some((t) => t.label === w))) {
    try { gh(['label', 'create', want.name, '-R', out.repo, '--color', want.color, '--description', want.description]); } catch { /* already there */ }
  }
  for (const t of todo) {
    const rec = { shortId: t.shortId, issue: t.issue, label: t.label.name };
    try {
      gh(['issue', 'edit', String(t.n), '-R', t.repo, '--add-label', t.label.name]);
      out.labelled.push({ ...rec, op: 'labelled' });
    } catch (e) {
      out.labelled.push({ ...rec, op: 'failed', error: String(e.stderr || e.message).trim().split('\n')[0] });
    }
  }
}

// The run's outcome: what the doctor reports per repository and the map shows. triage.json is what
// kskill-sentry-fix.mjs published of Claude's proposal
// ({"handled": [{shortId, bucket: real|noise|unverified, op, issue, pr, repo, why}], "deferred": [shortId]}); absent
// when no triage ran (nothing new, a token error, or Claude Code failed).
function result() {
  const dir = opt('--dir', '.');
  const s = existsSync(join(dir, 'sentry.json')) ? readJson(join(dir, 'sentry.json')) : { status: 'error', error: 'collect wrote nothing' };
  const t = (() => {
    try { return existsSync(join(dir, 'triage.json')) ? readJson(join(dir, 'triage.json')) : null; } catch { return { error: 'triage.json unreadable' }; }
  })();
  const handled = Array.isArray(t?.handled) ? t.handled : [];
  const count = (f) => handled.filter(f).length;
  const r = { date: s.date || null, repo: s.repo || process.env.GITHUB_REPOSITORY || null, parent: s.parent || null, org: s.org || null,
    project: s.project || null, region: s.region || null, runUrl: opt('--run-url', null), status: s.status,
    ...(s.error ? { error: s.error } : {}), ...(s.httpStatus ? { httpStatus: s.httpStatus } : {}), ...(s.missing ? { missing: s.missing } : {}),
    ...(s.warning ? { warning: s.warning } : {}),
    collected: (s.issues || []).length, new: (s.priority || []).length,
    triage: s.status !== 'collected' || !((s.priority || []).length + (s.fixQueue || []).length + (s.recurring || []).length + (s.repair || []).length) ? 'none' : t ? (t.error ? 'failed' : 'done') : (process.env.TRIAGE_SKIPPED || 'failed'),
    created: count((h) => h.op === 'created'), updated: count((h) => h.op === 'updated' || h.op === 'reopened'),
    noise: count((h) => h.bucket === 'noise'), prs: count((h) => !!h.pr), deferred: Array.isArray(t?.deferred) ? t.deferred.length : 0,
    fixQueue: (s.fixQueue || []).length,
    repair: (s.repair || []).length, refusedFixes: count((h) => !!h.fixRefused), failedEntries: count((h) => !!h.error),
    recurring: (s.recurring || []).length, investigated: count((h) => h.op === 'investigated'),
    quietClosed: (s.quiet || []).filter((q) => q.op === 'closed').length, quiet: s.quiet || [],
    labelled: (s.labelled || []).filter((l) => l.op === 'labelled').length,
    resolved: (s.reconciled || []).filter((x) => x.op === 'resolved').length, ignored: (s.reconciled || []).filter((x) => x.op === 'ignored').length,
    ...(s.writeStatus ? { writeStatus: s.writeStatus } : {}), reconciled: s.reconciled || [],
    handled: handled.map((h) => ({ ...h, ...(() => { const i = (s.issues || []).find((x) => x.shortId === h.shortId); return i ? { url: i.url, users: i.users, events: i.events } : {}; })() })) };
  writeFileSync(join(dir, 'result.json'), JSON.stringify(r, null, 2));
  const head = r.status === 'collected'
    ? `${r.repo}: collected ${r.collected} (${r.new} new): ${r.created} issue(s) created, ${r.updated} updated, ${r.noise} noise, ${r.prs} fix PR(s), ${r.deferred} deferred, ${r.fixQueue} waiting for a fix PR, ${r.investigated}/${r.recurring} recurring investigated, ${r.quietClosed} closed as quiet (triage ${r.triage}); Sentry: ${r.resolved} resolved, ${r.ignored} ignored${r.writeStatus ? ' (token cannot write: SENTRY_AUTH_TOKEN needs event:write)' : ''}`
    : r.status === 'token-error' ? `${r.repo}: token cannot read issues (HTTP ${r.httpStatus}): SENTRY_AUTH_TOKEN needs event:read, event:write, project:read, org:read`
      : `${r.repo}: ${r.status}${r.error ? `: ${r.error}` : ''}${r.missing ? `: ${r.missing.join(', ')} not set` : ''}`;
  console.log(head);
  for (const h of r.handled) console.log(`- ${h.shortId} ${h.bucket} ${h.op || ''} ${h.issue || ''} ${h.pr || ''}${h.why ? ` (${h.why})` : ''}`.replace(/\s+/g, ' ').trim());
  for (const q of r.quiet.filter((x) => x.op !== 'waiting')) console.log(`- ${q.shortId} quiet ${q.op} ${q.issue || ''} (${q.unit === 'days' ? `${q.daysSince}/${q.need} days` : `${q.releasesSince ?? '?'}/${q.need ?? '?'} releases`} since ${q.lastSeen || '?'})${q.error ? ` ${q.error}` : ''}`);
  for (const x of r.reconciled) console.log(`- ${x.shortId} Sentry ${x.op} ${x.issue || ''} ${x.pr || ''}${x.error ? ` (${x.error})` : ''}`.replace(/\s+/g, ' ').trim());
}

if (cmd === 'collect') await collect();
else if (cmd === 'result') result();
else { console.error('usage: kskill-sentry-triage.mjs {collect --out FILE | result --dir DIR [--run-url U]}'); process.exit(64); }
