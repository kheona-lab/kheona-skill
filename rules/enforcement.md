<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Enforcement: the rules run without anyone invoking this skill

`enforce.sh`, at this repository's root, is the same rules as Claude Code hooks:

| When | Tier | Checks |
|---|---|---|
| Session start | `rules` | injects the K-rule digest and what this repository's `full` tier really runs |
| After every `Write`/`Edit` | `fast` | on the file just touched: K3.6 design-system invariants (from the repository's declared allow-list), K3.2 unjustified suppressions, K5.2 secrets in log statements, K5.10 a Dockerfile whose final stage runs as root, an edit to a generated caller |
| Before `git commit` | `gate` | K3.1 format, K3.1/K3.2 lint and typecheck, across the repository |
| Before `git push` | `full` | `gate`, plus the K4.1 suite always and the K4.2 floor where the stack can enforce one |

It detects the stack (`pubspec.yaml` flutter, `Pipfile`/`pyproject.toml` python, `package.json` node, `*.tf`
terraform, `wrangler.*` static) and exits silently where there is none, so one hook config is safe anywhere. Its
`.kheona.json` keys (`blocking`, `coverage`, `tiers`, `designSystem`, `phase`) are in
[docs/kheona-json.md](../docs/kheona-json.md). Wire it in each repository's `.claude/settings.json` (settings are not
inherited from a parent directory):

```json
{
  "hooks": {
    "SessionStart": [{ "hooks": [{ "type": "command", "command": "bash \"$HOME/.claude/skills/kheona/enforce.sh\" rules" }] }],
    "PostToolUse": [{ "matcher": "Write|Edit", "hooks": [{ "type": "command",
      "command": "bash \"$HOME/.claude/skills/kheona/enforce.sh\" fast \"$(jq -r '.tool_input.file_path')\"" }] }],
    "PreToolUse": [{ "matcher": "Bash", "hooks": [
      { "type": "command", "if": "Bash(git commit*)", "command": "bash \"$HOME/.claude/skills/kheona/enforce.sh\" gate" },
      { "type": "command", "if": "Bash(git push*)", "command": "bash \"$HOME/.claude/skills/kheona/enforce.sh\" full" }] }]
  }
}
```

- **A repository with no `designSystem` block gets no design-system checks**, and `gate` says so once. A built-in
  allow-list of one repository's file names passes there and fails everywhere else; declaring the block *is* the
  repository stating which files are its design system.
- **`coverage` is only the threshold.** Absent means no floor, never no tests: `full` runs the suite either way. A floor
  the stack cannot enforce is refused loudly (Flutter has none, K4.2; Node needs a `coverage` script under c8).
- **`blocking: true` only once `gate` already passes.** A blocking gate over a non-compliant repository denies every
  commit, and the next thing anyone does is delete the hook.
- **Hooks bind Claude in this harness and nothing else.** Not a person's `git commit`, not another machine. The only
  enforcement that binds everyone is CI (K2.1).

This repository is gated the same way: `bash test/run-all.sh` (every test, shellcheck, actionlint), run by CI on every
PR, and the Guard on every PR and push.

**Periodic jobs have no `schedule:`.** The inbox (`kskill-inbox.yml`: Sentry triage, mutation testing, the Flutter SDK
refresh, the security scan, a library bump, a fork's upstream sync) is started by a notice from another repository or by
a dispatch, `gh workflow run kskill-inbox.yml -f job=<job>`, from the owner's own scheduler at the cadence each job
states. Its repair job is started by the run that failed. Which jobs a repository needs: `scripts/kskill-repo-check.sh --json`, key `jobs`.
