// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// A job's log as text, for the scripts that read why a check failed (kskill-repair.mjs, kskill-sentry-triage.mjs).
// Recent versions of gh refuse to print a body with terminal colours, which nearly every job log has, unless asked to;
// older ones do not know the option and print it. Throws when neither reads it.
import { execFileSync } from 'node:child_process';

export function jobLog(repo, id) {
  const read = (...more) => execFileSync('gh', ['api', ...more, `repos/${repo}/actions/jobs/${id}/logs`], { encoding: 'utf8', maxBuffer: 256 << 20, stdio: ['ignore', 'pipe', 'pipe'] });
  try { return read('--allow-escape-sequences'); } catch { return read(); }
}

// Its end, without timestamps and colours: up to the last error GitHub marked, not the clean-up steps that follow it.
export function tail(log, lines = 250, chars = 20_000) {
  const all = String(log).split('\n').map((l) => l.replace(/^\uFEFF?\d{4}-\d\d-\d\dT[\d:.]+Z /, '').replace(/\u001b\[[0-9;]*[A-Za-z]/g, ''));
  const last = all.findLastIndex((l) => l.startsWith('##[error]'));
  return (last < 0 ? all : all.slice(0, last + 1)).slice(-lines).join('\n').slice(-chars);
}
