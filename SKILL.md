---
name: kheona
description: Use when scaffolding a new repository, auditing an existing one, or preparing a release — Flutter, Node/TypeScript, Python, Terraform or static web — and you need the standing bar for pinned toolchains, CI gating, unit tests with ≥90% coverage, secrets hygiene, tracker state, documentation currency and release readiness, wired through kheona-skill's shared workflows (production from version tags) — or when triaging production errors from Sentry into GitHub issues and PRs.
---

<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# The Kheona standard

**A rule that is not a command is not a rule.** Every item below is settled by running its command and reading the
output, never inferred from a `CLAUDE.md`, a README, a previous session or "we always do that". A repository passes an
item only when its command passes today.

**Running an app means build, launch, report in words, stop.** No screenshot unless the user asks for one in that turn;
when a check needs screen contents, use the accessibility tree or the app's logs. If only a screenshot could settle it,
stop and hand the check to the person watching the screen.

## When to use

- **Day one of a repository**: this is the setup contract. K1, K2.1, K3.1, K4 (in its bootstrap phase), and K3.3 when the
  repository renders a UI: the design system is the one item that cannot be retrofitted cheaply. Wire the shared
  workflows the same day ([docs/adoption.md](docs/adoption.md)).
- **Before a release**: a full pass (`report` to check without changing anything).
- **Inheriting or resuming a repository** not touched recently.
- **Triaging production errors** ("list the Sentry issues", "work on the crashes"):
  [rules/sentry-triage.md](rules/sentry-triage.md), end to end.
- **CI broke for no visible reason**: usually K1 (an unpinned toolchain moved) or K2.4 (an unpinned action moved).

Not for reviewing one diff (`/code-review`) or debugging one failure.

## Modes: two, the default unless `report` is asked for

| Mode | Behaviour |
|---|---|
| default | Audit, land every mechanical, low-risk fix (one commit per section), open one GitHub issue per FAIL left ([template](rules/issues-and-prs.md)), then report. Stop and ask on judgement calls. What the doctor does on every repository. |
| `report` | Audit and report only: change nothing, file nothing. For a repository you do not own, or a check before a release. |

State the mode up front. `/kheona` alone is the default; `/kheona report` is the other.

Every item is **PASS**, **FAIL** or **UNVERIFIED** (only a person, a device or a console can settle it: say what
would). In the K4 bootstrap phase the K4 items read **DEFERRED (bootstrap)**. Items are independent; one failure never
stops the pass. Group by section, FAILs first. Never round up: "mostly passing" is a FAIL with a note.

## Stack files

The rules are stack-agnostic. The command for each item is in the stack file: **read the one that applies before
running anything.**

| Stack | File |
|---|---|
| Flutter / Dart | [stacks/flutter.md](stacks/flutter.md) |
| Node / TypeScript (incl. Next.js) | [stacks/node-ts.md](stacks/node-ts.md) |
| Python | [stacks/python.md](stacks/python.md) |
| Terraform / infra | [stacks/terraform.md](stacks/terraform.md) |
| Static web / Cloudflare Workers | [stacks/static-web.md](stacks/static-web.md) |
| Tauri desktop app (next to a Node project) | [stacks/tauri.md](stacks/tauri.md) |

A stack with no file still gets audited with its idiomatic equivalents, and the pass writes its stack file.

## What this repository provides

The skill and the automation are one repository. A repository does not build its own pipeline: it keeps a few
generated caller files and one `.kheona.json`, and calls the shared workflows here, pinned by commit SHA (the
production callers by their immutable version tag).

| Need | Where |
|---|---|
| Adopting it (once per owner, then per repository) | [docs/adoption.md](docs/adoption.md) |
| Every `.kheona.json` key | [docs/kheona-json.md](docs/kheona-json.md) |
| Variables and secrets | [docs/secrets.md](docs/secrets.md) |
| What runs when (PR, `main`, release, tag) | [README](README.md#releases-and-deploys) |
| Free-plan constraints | [docs/free-plan.md](docs/free-plan.md) |
| The token broker (App tokens from a job's OIDC identity) | [terraform/token-broker/README.md](terraform/token-broker/README.md) |
| Generate or check a repository's callers | `node scripts/kskill-callers.mjs write\|check --repo <dir>` |
| What a repository must carry, and its local rules | `bash scripts/kskill-repo-check.sh <repo> <this clone>` |
| Repository settings | `bash scripts/kskill-repo-settings.sh owner/repo [--apply]` |
| Remote version audit (K1.5) | `bash scripts/kskill-versions.sh [--machine]` |
| Secret scan (K5.1) | `bash scripts/kskill-secret-scan.sh <repo>` |

From a repository, this clone is `~/.claude/skills/kheona`: `bash ~/.claude/skills/kheona/scripts/kskill-repo-check.sh . ~/.claude/skills/kheona`.

## Enforcement: the rules run without anyone invoking this skill

`enforce.sh`, at this repository's root, runs the same rules as Claude Code hooks: `rules` at session start, `fast` after
every edit, `gate` (format, lint, typecheck) before a commit, `full` (`gate` and the tests) before a push. It is advisory
unless `.kheona.json` says `"blocking": true`, and it binds Claude alone: only CI binds everyone (K2.1). To wire it into a
repository, or before changing its keys, and for the periodic jobs: [rules/enforcement.md](rules/enforcement.md).

## The rules: K1–K8, one line each

**A line here is a pointer, not the rule.** Its conditions, exceptions and Pass criteria are in the section's file: read
that file before auditing, applying or quoting a rule of the section. A full pass reads all eight.

## K1: the toolchain is pinned and derived, not chosen

Full text: [rules/k1.md](rules/k1.md)

- **K1.1** One exact runtime version, stated in one place, the same locally, in CI and in the docs.
- **K1.2** A lockfile is committed and CI installs from it.
- **K1.3** Derived versions are read off the toolchain, never picked.
- **K1.4** Dependencies are current (direct, then the whole graph), and only then automated (Renovate).
- **K1.5** The framework, SDK, runner image and language level are still supported (`scripts/kskill-versions.sh`).
- **K1.6** Evolution is automated end to end: each link that applies exists and has run once.

## K2: CI/CD is a gate, least-privilege, pinned, and released deliberately

Full text: [rules/k2.md](rules/k2.md)

- **K2.1** A gate runs on every PR; a required check where the plan allows one.
- **K2.2** Deploy and publish jobs need the gate and never run from a pull request.
- **K2.3** Signing and deploy credentials are inventoried: where, expiry, how to regenerate; OIDC preferred.
- **K2.4** The pipeline is pinned and bounded: SHAs, exact versions, permissions, timeouts, concurrency.
- **K2.5** Failures name themselves.
- **K2.6** What shipped is reported back, read out of the built artifact.
- **K2.7** Every project ships from CI to a real destination, never from a laptop (infrastructure: a person applies).
- **K2.8** Production comes from a version tag, never from a merge to `main`.
- **K2.9** An image names its commit, and the cluster runs exactly the digest that was pushed.
- **K2.10** Shared workflows are called through generated callers, never copied or edited.
- **K2.11** Repository settings are declared once and applied by one script.

## K3: code health

Full text: [rules/k3.md](rules/k3.md)

- **K3.1** Lint and format are configured, shared, strict and clean.
- **K3.2** Static analysis and typecheck are clean; each suppression says why.
- **K3.3** A repository that renders a UI has a design system, its only source of UI primitives.
- **K3.4** Reuse first; something new goes into the system, not the screen.
- **K3.5** Every shared component is registered in the component index and `CLAUDE.md`.
- **K3.6** Project invariants are commands that return nothing.
- **K3.7** No dead weight: dependencies, files, exports, assets, commented-out blocks.
- **K3.8** The working tree is clean and nothing sits unpushed.
- **K3.9** No hardcoded business rule values.
- **K3.10** No hardcoded user-facing strings.
- **K3.11** Data from outside the process is validated where it enters, never cast.
- **K3.12** Layering rules are a command over the import graph.

## K4: tests and coverage ≥ 90 %

Full text: [rules/k4.md](rules/k4.md), with the **bootstrap phase** (`"phase": "bootstrap"`: K4 items are DEFERRED until
the first production release).

- **K4.1** A real test suite exists and passes.
- **K4.2** Line coverage ≥ 90 % over the whole app, generated code out, files nothing imports counted.
- **K4.3** The threshold is enforced in CI, on every stack except Flutter.
- **K4.3a** Every stack uploads the raw coverage report. **Flutter has no coverage target: never quote a percentage.**
- **K4.4** Coverage is a ratchet from today's number, never a cliff, never lowered.
- **K4.5** Cover the expensive logic first: money, validators, auth, mappers, state machines.
- **K4.6** Tests are deterministic.
- **K4.7** Mutation testing shows the tests fail when the code is wrong; a report, never the PR gate.
- **K4.8** Arithmetic and parsing get property-based tests.
- **K4.9** One boot test runs against state shaped like the deployed one.

## K5: secrets, privacy, supply chain

Full text: [rules/k5.md](rules/k5.md)

- **K5.1** No credential in the repository or its history.
- **K5.2** Sensitive values are never logged in non-debug builds.
- **K5.3** Every declared permission, scope and data-collection claim can be defended, on the merged manifest.
- **K5.4** No known-vulnerable dependency ships without a tracked exception.
- **K5.5** A disabled user gets 403 on every route of an API that stores users.
- **K5.6** Every backend logs each request's real client IP and where it read it.
- **K5.7** Every client names itself in its `User-Agent`.
- **K5.8** An infra repository carries a current posture audit, one open issue.
- **K5.9** Every domain has its DNS in code and its email security strict.
- **K5.10** Every container runs as a non-root user, image and workload.

## K6: review and tracker hygiene

Full text: [rules/k6.md](rules/k6.md), with what `@claude` and the automatic review do.

- **K6.1** No stale open PRs.
- **K6.2** Every open issue is triaged.
- **K6.3** A full review of the current branch, nothing surviving verification.
- **K6.4** Issues and PRs are written for a fresh Claude session; the PR names its issue on its first line.
- **K6.5** Sentry and GitHub point at each other.

## K7: documentation is current

Full text: [rules/k7.md](rules/k7.md)

- **K7.1** `CLAUDE.md` and README describe the code as it is now.
- **K7.2** Narrative goes to `HISTORY.md`, current state to `CLAUDE.md`; a fact lives in one file.
- **K7.3** Anything not confirmed live is marked UNVERIFIED.
- **K7.4** A fresh clone can be brought up from the documented steps alone.
- **K7.5** Project knowledge lives in the project's `CLAUDE.md`, never in assistant memory.

## K8: release and deploy readiness

Full text: [rules/k8.md](rules/k8.md)

- **K8.1** Identity (identifiers, names, versions) is consistent across files and consoles.
- **K8.2** Rollback is defined in one sentence.
- **K8.3** A smoke test passes on every target; the interactive pass is a person's.
- **K8.4** Errors reach somewhere a person looks: one Sentry project per application, release builds only, symbols uploaded.
- **K8.5** Monitoring comes with its triage, in the repository; Claude proposes a fix, scripts prove and merge it.
- **K8.6** A store-delivered app can be told to update, from its first release.

## Writing issues and PRs

**Before writing any issue or PR, read [rules/issues-and-prs.md](rules/issues-and-prs.md)**: the style, the parked and
waiting conventions, the issue template and the PR body template. The first line says it all; a PR's names its issue.

## Sentry triage: production errors to reviewed PRs

Asked to list or work on production errors: read [rules/sentry-triage.md](rules/sentry-triage.md) and follow it end to
end. A session never merges.

## Common mistakes

Before reporting a pass, check it against [rules/common-mistakes.md](rules/common-mistakes.md).
