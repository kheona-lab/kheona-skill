<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Sentry triage: production errors to reviewed PRs

Unattended, the inbox's sentry-triage job does steps 1–4 every day and settles Sentry from GitHub's state (K8.5, [k8.md](k8.md)). In a
session, read Sentry from the session through the Sentry MCP; never ask a person to copy from its UI.

1. **List.** `search_issues(query='is:unresolved', period='90d')`: a table (short ID linked, title, users/events, last
   seen), split into **Real** (a defect that reached a user, or could) and **Noise** (smoke tests, probes, debug-only
   asserts from a simulator, store pre-launch emulators, an event a merged PR already fixed). Classify from the event
   (environment, release, device, timestamp against the fix commit), never the title; unsettled is UNVERIFIED and
   stays Real.
2. **Dispatch one agent per Real issue, in parallel** (`isolation: "worktree"`, in the background, all in one message).
   Each pulls the issue and its events, finds the root cause with `path:line` (or says what would settle it and opens
   no PR), proves an event predates a merged fix (then reports it as noise), files the GitHub issue, fixes on
   `fix/sentry-<slug>` with a test that fails without the fix, runs the gate, and opens a PR. **Never merges** (unattended, `kskill-pr.yml` does, K8.5), never
   changes Sentry. One Sentry issue, one GitHub issue, at most one PR. A judgement call is filed as options.
3. **GitHub issue**, labelled `bug`, Sentry on its first line (second under a `Waiting on:` line, label `waiting`,
   when a person must act: no code fix):
   `Sentry: [<SHORT-ID>](<url>) — <users> users / <events> events, last seen <date>, <platform/release>.`
   then What's wrong, Evidence, Root cause (`path:line` or UNVERIFIED), What "done" looks like.
4. **PR**, the issue and Sentry on its first two lines: `Fixes #<n>.` then `Sentry: [<SHORT-ID>](<url>)`.
5. **Close the loop in Sentry**: `link_issue` to the GitHub issue, then to the PR (without Sentry's GitHub integration
   it fails: `add_issue_note` with both URLs instead). Resolve only once the PR is **merged**, as
   `resolvedInNextRelease`: `main` ships nothing until the next version tag (K2.8). "Merge #<pr>" on a linked chain
   covers it all: retarget stacked PRs to `main`, merge with checks green, confirm the issue closed, resolve in Sentry.
6. **Noise**, once a person confirms the bucket: resolved with the reason; recurring noise filtered or ignored.
7. **Report**: one table, Sentry ID → bucket → GitHub issue → PR → Sentry state, then every UNVERIFIED item and
   decision waiting on a person.
