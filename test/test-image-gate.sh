#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# When the Node and Python gates build the Docker image: also on a push whose tree a green PR run tested, since no pull
# request builds it. Offline: each gate's own configuration step runs on a small repository, then the `docker` job's
# `if:` is evaluated on the first job's outputs.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { # check <name> <actual> <expected>
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "ok   $1"; else failn=$((failn+1)); echo "FAIL $1: got '$2', want '$3'"; fi
}
cat > "$T/gate.mjs" <<'JS'
// gate.mjs <gate.json> <first job> <configuration step id> <reused> <event> <image>: whether each job starts
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
const [file, first, config, reused, event_name, image] = process.argv.slice(2);
const { jobs } = JSON.parse(readFileSync(file, 'utf8'));
const github = { event_name, ref: 'refs/heads/main' };
const inputs = { image: JSON.parse(image), called: true };
const steps = { reuse: { outputs: { reused } }, phase: { outputs: { phase: 'established' } }, tauri: { outputs: {} } };
// The expressions used here read the same in JavaScript, except a name holding a dash (none is used).
const evaluate = (text, needs) => new Function('github', 'inputs', 'steps', 'needs', 'toJSON', `return (${text})`)(
  github, inputs, steps, needs, (v) => JSON.stringify(v));
const fill = (text) => String(text).replace(/\$\{\{(.*?)\}\}/g, (_, e) => evaluate(e, {}) ?? '');
for (const id of [config, 'go']) {
  const step = jobs[first].steps.find((s) => s.id === id);
  if (!step) continue;
  const env = Object.fromEntries(Object.entries(step.env ?? {}).map(([k, v]) => [k, fill(v)]));
  const out = `${process.env.WORK}/out`;
  writeFileSync(out, '');
  execFileSync('bash', ['-eo', 'pipefail', '-c', step.run], { stdio: ['ignore', 'ignore', 'inherit'],
    env: { ...process.env, ...env, GITHUB_OUTPUT: out, GITHUB_ENV: '/dev/null', GITHUB_STEP_SUMMARY: '/dev/null' } });
  steps[id] = { outputs: Object.fromEntries(readFileSync(out, 'utf8').split('\n').filter((l) => /^[\w-]+=/.test(l))
    .map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)])) };
}
const outputs = Object.fromEntries(Object.entries(jobs[first].outputs).filter(([, v]) => !/\.[\w]+-/.test(v)).map(([k, v]) => [k, fill(v)]));
const starts = evaluate(jobs.docker.if, { [first]: { outputs } });
console.log(starts === true ? 'built' : 'not built');
JS
for g in node python; do
  ruby -ryaml -rjson -e 'puts JSON.generate(YAML.parse_file(ARGV[0]).to_ruby)' "$HERE/.github/workflows/kskill-ci-$g.yml" > "$T/$g.json"
done
repo() { # repo <node|python> <Dockerfile: yes|no>
  rm -rf "$T/r"; mkdir -p "$T/r/app"
  if [ "$1" = node ]; then
    printf '%s' '{"name":"x","engines":{"node":"24.0.0"},"scripts":{"lint":"eslint . --max-warnings=0","build":"b","typecheck":"t","format:check":"f","depcruise":"d","knip":"k","coverage":"c","coverage:check":"cc"}}' > "$T/r/package.json"
    echo '{"role":"project"}' > "$T/r/.kheona.json"; : > "$T/r/package-lock.json"
  else
    echo '{"role":"project","workflows":{"ci":{"package":"app"}}}' > "$T/r/.kheona.json"
    echo 3.13.1 > "$T/r/.python-version"; : > "$T/r/Pipfile.lock"
  fi
  [ "$2" = no ] || echo 'FROM scratch' > "$T/r/Dockerfile"
}
image() { # image <node|python> <reused> <event> <image input>
  local first=checks config=config
  [ "$1" = node ] || { first="check"; config="read"; }
  (cd "$T/r" && WORK="$T" KSKILL_HOME="$HERE" node "$T/gate.mjs" "$T/$1.json" "$first" "$config" "$2" "$3" "$4" 2>&1)
}
for g in node python; do
  repo "$g" yes
  check "$g: a push whose tree a PR run tested, no deploy following: built" "$(image "$g" true push true)" built
  check "$g: a push of an untested tree: built"                             "$(image "$g" false push true)" built
  check "$g: a dispatch: built"                                             "$(image "$g" false workflow_dispatch true)" built
  check "$g: a pull request: not built"                                     "$(image "$g" false pull_request true)" 'not built'
  check "$g: a release PR reusing its base's run: not built"                "$(image "$g" true pull_request true)" 'not built'
  check "$g: a deploy builds it (image: false): not built"                  "$(image "$g" true push false)" 'not built'
  repo "$g" no
  check "$g: no Dockerfile, a reused tree: not built"                       "$(image "$g" true push true)" 'not built'
done

echo "$pass passed, $failn failed"
[ "$failn" -eq 0 ]
