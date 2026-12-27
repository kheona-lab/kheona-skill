<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# `.kheona.json`

Each shared workflow's header comment lists the keys it reads, their types and defaults. The main ones:

| Key | Default | Meaning |
|---|---|---|
| `role` | `project` | `project`, `library`, `template` or `infra` |
| `phase` | `established` | `bootstrap` refuses the first release and reports the coverage floor without enforcing it |
| `workflows.automerge.enabled` | `true` | `false` stops merging automation PRs |
| `workflows.canary` | `false` | `true`: this repository takes each kheona-skill release first (Tuesday, full gate, Claude's review); the others of its stack follow on the next Renovate run after it merged, checked by rule instead of by Claude. One per stack (with several, the slowest decides), one whose update merges by itself. A stack with no canary: each of its repositories weekly |
| `workflows.ci.skip.<check>` | none | Turns a check off; the value is the reason |
| `workflows.ci.checks` | `[]` | Flutter: repository commands run after analyze, each must exit 0. A command, or `{"run", "paths"}`: with `paths` (bash patterns, `*` crossing `/`), a pull request runs it only when it changes a matching file; every other run, or a PR whose files cannot be listed, runs it |
| `workflows.ci.coverageReport` | `false` | Flutter: `flutter test --coverage` and the `coverage-lcov` artifact (which files no test imports). Never a gate; off by default, it nearly doubles the suite's time |
| `workflows.ci.packages` | `[]` | Packages verified on their own: `"path"` or `{"path", "failUnder", "formatPaths", "checks"}`. Next to an app at the root, checked in its gate; with no project at the root, the stack `packages`: one CI job per package, its stack read from its folder (`pubspec.yaml`: Flutter or Dart; `package.json`: Node, not supported yet). The release PR carries each listed package's (and the root's) `pubspec.lock` with its `path:` dependencies at their new version |
| `workflows.ci.privatePackages` | `false` | Node: `package.json` names private GitHub repositories. `npm ci` reads them with the token broker's shared read-only token, so the broker's policy lists them under `shared`; each commits its build |
| `workflows.ci.tauri` | none | Node: the folder of a Tauri app (holding `src-tauri/`), checked on Linux in the gate: `cargo fmt`, `clippy`, `test` ([stacks/tauri.md](../stacks/tauri.md)) |
| `workflows.cd.target` | `eks` | `custom`: the repository's own workflow deploys, after the release check and the gate |
| `workflows.cd.custom.workflow` | `deploy.yml` | That workflow (`on: workflow_call`, inputs `environment` and `version`) |
| `workflows.cd.<env>` | none | `staging` (from `main`) or `prod` (from a version tag): `ecrRepository`, `region`, `cluster`, `namespace`, `deployments`, `cronjobs`, `buildArgs`, `awsRoleArn`; `false` = none. In a Flutter app, an object here also deploys the web build: the repository's `Dockerfile` as an image, next to the store delivery (staging from `main`, `prod` from the same version tag) |
| `KSKILL_CD` (an Actions variable, not a key) | none | In a fork: its `workflows.cd` keys, laid over the file's, so the fork commits nothing of its own (`docs/secrets.md`, Variables) |
| `workflows.local.<file>` | none | A workflow of the repository's own; the value is the reason |
| `workflows.library.package` | none | The npm name of a library submodule, for the `.env` rule of its services |
| `workflows.releasePlease.notify` | none | `{"topic", "event"}`: after a release, `repository_dispatch` `<event>` (payload `tag`, `repository`) to each repository of this owner with the topic whose `.gitmodules` points here (a relative URL resolved against that repository) or whose `package.json` names this repository by a commit, one per released tag (`<component>-vX.Y.Z` too); never across owners: a library fork mirrors the tags and sends the same notice to its own owner (`docs/library-forks.md`). With `lib-released`, a Node service's bump-lib or a Flutter app's bump-lib-flutter moves its submodule, and bump-lib-package the commit in `package.json` |
| `workflows.releasePlease.merge` | `person`; `gate` in a library | Who merges the release PR. `small` (not in a library): a release of fixes and dependency updates merges itself once `main` passed, staging included; anything else waits for a person, and the PR says why. `gate` and `daily` are for a library only |

## The skill's hooks (`enforce.sh`)

Read by `enforce.sh` only (SKILL.md, Enforcement); CI ignores them, `phase` excepted. Write a key only where it differs from its
default: `"blocking": false` or a `tiers` set to `true` changes nothing.

| Key | Default | Meaning |
|---|---|---|
| `blocking` | `false` | `true` denies `git commit` / `git push` on a finding; set it only once `gate` passes |
| `coverage` | none | The line-coverage floor `full` enforces (Python: pytest-cov; Node: `c8 check-coverage` over the `coverage` script). Refused on Flutter |
| `tiers.fast`, `tiers.gate`, `tiers.full` | `true` | `false` switches that tier off |
| `designSystem.allow.<check>` | none | Globs of the files that define a primitive (`button`, `dropdown`, `dialog`, `color`, `shadow`, `element`, `inline-style`, `arbitrary`). No `designSystem` block: no design-system check |
| `designSystem.invariants` | `[]` | Extra checks: `{"name", "pattern", "allow": [globs], "message"}` |
