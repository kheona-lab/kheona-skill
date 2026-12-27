// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// The token broker: exchanges a GitHub Actions OIDC identity for a short-lived GitHub App token, so no App key reaches a
// repository. It copies nothing and stores nothing: it verifies, decides from POLICY, and mints.
//
// POST /token   Authorization: Bearer <OIDC token>, body {repository?, shared?, permissions?}  -> {token, expiresAt}
// POST /tokens  Authorization: Bearer <OIDC token>  -> {tokens: {"<owner>": "<token>"}}  (one per installation, policy.acrossOwners only)
//               body {own: true}: only the asking repository's own owner, contents: write at most, every repository of
//               that installation (policy.ownOwner or acrossOwners): a library fork's release notice to its organisation
// GET  /healthcheck -> 200 {ok: true} when the App key signs a JWT GitHub accepts (GET /app), else 503 {ok: false, error}.
//               No identity needed and nothing minted: the doctor polls it.
//
// Env: POLICY (JSON, below), KSKILL_APP_ID, KSKILL_APP_PRIVATE_KEY (PKCS#8 PEM, a Worker secret, never in Terraform).
// POLICY: {
//   "workflowRepositories": ["owner/kheona-skill"],   a token only for a job running one of these repositories' workflows
//   "owners": ["owner"],                              repositories asking must belong to one of these
//   "audience": "kskill-token-broker",
//   "maxPermissions": {"contents": "write", ...},     the ceiling; WORKFLOWS below narrows it per workflow file
//   "shared": {"owner": ["owner/library"]},           read-only repositories per asking owner
//   "acrossOwners": ["owner/runner"]                  repositories allowed to ask POST /tokens
//   "ownOwner": ["owner/library-fork"]                repositories allowed to ask POST /tokens {own: true}
// }
const ISSUER = 'https://token.actions.githubusercontent.com';
const API = 'https://api.github.com';
const LEVELS = { read: 1, write: 2, admin: 3 };

// What each shared workflow may ask for, by the file the job runs from (its OIDC job_workflow_ref): the ceiling for
// POST /token under policy.maxPermissions, and whether it may ask POST /tokens. A file absent here is refused. An empty
// ceiling leaves only the read-only `shared` token: the CI and delivery files run the repository's own code and its
// dependencies' in the job that holds the identity, so no write token may be reachable from them. A workflow that
// starts asking the broker is added here first (the tests compare this list with the workflow files).
const READ_ONLY = { permissions: {} };
export const WORKFLOWS = {
  'kskill-ci-flutter.yml': READ_ONLY,
  'kskill-ci-infra.yml': READ_ONLY,
  'kskill-ci-node.yml': READ_ONLY,
  'kskill-ci-packages.yml': READ_ONLY,
  'kskill-ci-python.yml': READ_ONLY,
  'kskill-deliver-flutter.yml': READ_ONLY,
  'kskill-claude.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read' } },
  // actions: write starts another workflow of the repository (a repair, a small release).
  'kskill-deploy.yml': { permissions: { contents: 'write', actions: 'write' } },
  'kskill-guard.yml': { permissions: {}, tokens: true },
  'kskill-inbox-bump-lib.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read', workflows: 'write' } },
  'kskill-inbox-mutation.yml': READ_ONLY,
  'kskill-inbox-refresh-flutter.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read', workflows: 'write' } },
  'kskill-inbox-repair.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'write' } },
  'kskill-inbox-sync-upstream.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read', workflows: 'write' }, tokens: true },
  'kskill-inbox.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read', workflows: 'write' }, tokens: true },
  'kskill-main.yml': { permissions: { actions: 'write' } },
  'kskill-pr.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'write', checks: 'read', workflows: 'write' } },
  'kskill-release-please.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'write', checks: 'read', workflows: 'write' }, tokens: true },
  'kskill-renovate.yml': { permissions: {}, tokens: true },
  'kskill-sentry-triage.yml': { permissions: { contents: 'write', pull_requests: 'write', issues: 'write', actions: 'read', checks: 'read' } },
  // A library fork pushes its parent's release tags; the commits they name may differ in their workflow files.
  'kskill-sync-upstream.yml': { permissions: { contents: 'write', workflows: 'write' }, tokens: true },
};
// Files that asked in a release still in use somewhere: before v2.28.0 every inbox job ran from kskill-inbox.yml. Remove
// the entry above, and this one, once every caller has moved.
export const FORMER = ['kskill-inbox.yml'];
const lower = (level, max) => (LEVELS[level] > LEVELS[max] ? max : level);

const b64url = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const fromB64url = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
class Refused extends Error { constructor(status, message) { super(message); this.status = status; } }

export async function verifyOidc(token, audience, now, fetchImpl) {
  const parts = token.split('.');
  if (parts.length !== 3) throw new Refused(401, 'not a JWT');
  const header = JSON.parse(new TextDecoder().decode(fromB64url(parts[0])));
  const claims = JSON.parse(new TextDecoder().decode(fromB64url(parts[1])));
  if (header.alg !== 'RS256') throw new Refused(401, 'unexpected algorithm');
  const { keys } = await (await fetchImpl(`${ISSUER}/.well-known/jwks`)).json();
  const jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk) throw new Refused(401, 'unknown key');
  const key = await crypto.subtle.importKey('jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  const ok = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, fromB64url(parts[2]), new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  if (!ok) throw new Refused(401, 'bad signature');
  if (claims.iss !== ISSUER) throw new Refused(401, 'wrong issuer');
  if (claims.aud !== audience) throw new Refused(401, 'wrong audience');
  if (!(claims.exp > now) || claims.nbf > now + 60) throw new Refused(401, 'expired');
  return claims;
}

export function decide(claims, body, policy) {
  const owner = String(claims.repository_owner || '').toLowerCase();
  if (!(policy.owners || []).map((o) => o.toLowerCase()).includes(owner)) throw new Refused(403, 'owner not allowed');
  const runs = String(claims.job_workflow_ref || '').toLowerCase();
  if (!(policy.workflowRepositories || []).some((r) => runs.startsWith(`${r.toLowerCase()}/.github/workflows/`))) throw new Refused(403, 'not a shared workflow');
  const file = runs.split('/.github/workflows/')[1].split('@')[0];
  if (!Object.hasOwn(WORKFLOWS, file)) throw new Refused(403, `workflow ${file} not known to the broker`);
  const workflow = WORKFLOWS[file];
  if (body.tokens) {
    if (!workflow.tokens) throw new Refused(403, `${file} may not work across repositories`);
    return null;
  }
  if (body.shared) {
    const repositories = policy.shared?.[owner] ?? policy.shared?.[claims.repository_owner] ?? [];
    if (!repositories.length) throw new Refused(403, 'nothing shared with this owner');
    return { repositories, permissions: { contents: 'read' } };
  }
  // The workflow's ceiling, itself never above the policy's.
  const ceiling = {};
  for (const [k, v] of Object.entries(workflow.permissions)) {
    const max = policy.maxPermissions?.[k];
    if (LEVELS[max]) ceiling[k] = lower(v, max);
  }
  const permissions = {};
  for (const [k, v] of Object.entries(body.permissions || ceiling)) {
    if (!ceiling[k] || !LEVELS[v]) throw new Refused(403, `permission ${k} not allowed`);
    permissions[k] = lower(v, ceiling[k]);
  }
  // GitHub reads an empty set as "everything the App has".
  if (!Object.keys(permissions).length) throw new Refused(403, `${file} may ask for the shared token only`);
  return { repositories: [body.repository || claims.repository], permissions, parentOf: body.repository && body.repository.toLowerCase() !== claims.repository.toLowerCase() ? claims.repository : null };
}

async function appJwt(env, now) {
  const pem = env.KSKILL_APP_PRIVATE_KEY || '';
  if (!pem.includes('BEGIN PRIVATE KEY')) throw new Refused(500, 'the App key must be PKCS#8');
  const der = fromB64url(pem.replace(/-----[^-]+-----/g, '').replace(/\s/g, '').replace(/\+/g, '-').replace(/\//g, '_'));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const enc = (o) => b64url(new TextEncoder().encode(JSON.stringify(o)));
  const unsigned = `${enc({ alg: 'RS256', typ: 'JWT' })}.${enc({ iat: now - 60, exp: now + 540, iss: env.KSKILL_APP_ID })}`;
  return `${unsigned}.${b64url(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned)))}`;
}

async function gh(fetchImpl, path, token, init = {}) {
  const r = await fetchImpl(`${API}${path}`, { ...init, headers: { accept: 'application/vnd.github+json', authorization: `Bearer ${token}`, 'user-agent': 'kskill-token-broker', 'x-github-api-version': '2022-11-28' } });
  if (!r.ok) throw new Refused(r.status === 404 ? 403 : 502, `GitHub ${r.status} on ${init.method || 'GET'} ${path.split('?')[0]}`);
  return r.json();
}

export async function handle(request, env, fetchImpl = fetch, now = Math.floor(Date.now() / 1000)) {
  try {
    const { pathname } = new URL(request.url);
    if (request.method === 'GET' && pathname === '/healthcheck') {
      try {
        await gh(fetchImpl, '/app', await appJwt(env, now));
        return json(200, { ok: true });
      } catch (e) {
        return json(503, { ok: false, error: e.status ? e.message : 'internal error' });
      }
    }
    if (request.method !== 'POST' || !['/token', '/tokens'].includes(pathname)) return json(404, { error: 'not found' });
    const policy = JSON.parse(env.POLICY);
    const bearer = (request.headers.get('authorization') || '').replace(/^Bearer /, '');
    if (!bearer) throw new Refused(401, 'no identity');
    const claims = await verifyOidc(bearer, policy.audience || 'kskill-token-broker', now, fetchImpl);
    const jwt = await appJwt(env, now);
    if (pathname === '/tokens') {
      decide(claims, { tokens: true }, policy);
      const asked = await request.json().catch(() => ({}));
      if (asked?.own === true) {
        const allowed = [...(policy.ownOwner || []), ...(policy.acrossOwners || [])].map((r) => r.toLowerCase());
        if (!allowed.includes(claims.repository.toLowerCase())) throw new Refused(403, 'this repository may not work across its owner');
        const max = policy.maxPermissions?.contents;
        if (!LEVELS[max]) throw new Refused(403, 'permission contents not allowed');
        const installation = await gh(fetchImpl, `/repos/${claims.repository}/installation`, jwt);
        const minted = await gh(fetchImpl, `/app/installations/${installation.id}/access_tokens`, jwt, { method: 'POST', body: JSON.stringify({ permissions: { contents: LEVELS[max] > LEVELS.write ? 'write' : max } }) });
        return json(200, { tokens: { [String(claims.repository_owner).toLowerCase()]: minted.token } });
      }
      if (!(policy.acrossOwners || []).map((r) => r.toLowerCase()).includes(claims.repository.toLowerCase())) throw new Refused(403, 'this repository may not work across owners');
      const tokens = {};
      for (const i of await gh(fetchImpl, '/app/installations?per_page=100', jwt)) {
        tokens[i.account.login.toLowerCase()] = (await gh(fetchImpl, `/app/installations/${i.id}/access_tokens`, jwt, { method: 'POST' })).token;
      }
      return json(200, { tokens });
    }
    const body = await request.json().catch(() => ({}));
    const grant = decide(claims, body, policy);
    if (grant.parentOf) {
      const asking = await gh(fetchImpl, `/repos/${grant.parentOf}/installation`, jwt);
      const own = await gh(fetchImpl, `/app/installations/${asking.id}/access_tokens`, jwt, { method: 'POST', body: JSON.stringify({ repositories: [grant.parentOf.split('/')[1]], permissions: { metadata: 'read' } }) });
      const repo = await gh(fetchImpl, `/repos/${grant.parentOf}`, own.token);
      if ((repo.parent?.full_name || '').toLowerCase() !== grant.repositories[0].toLowerCase()) throw new Refused(403, 'not this repository\'s parent');
    }
    const [target] = grant.repositories;
    const installation = await gh(fetchImpl, `/repos/${target}/installation`, jwt);
    const minted = await gh(fetchImpl, `/app/installations/${installation.id}/access_tokens`, jwt, { method: 'POST', body: JSON.stringify({ repositories: grant.repositories.map((r) => r.split('/')[1]), permissions: grant.permissions }) });
    return json(200, { token: minted.token, expiresAt: minted.expires_at });
  } catch (e) {
    return json(e.status || 500, { error: e.status ? e.message : 'internal error' });
  }
}

export default { fetch: (request, env) => handle(request, env) };
