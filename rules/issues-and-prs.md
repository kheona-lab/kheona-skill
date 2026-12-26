<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Writing issues and PRs

The reader is Claude in a fresh session, holding the repository and nothing else.

- No preamble, no summary of what you just did, no emoji, no closing line.
- Facts, paths, commands: `src/foo.ts:42`, the exact command, its real output.
- One claim per line; bullets over paragraphs; a table when there are columns.
- No empty adjectives ("robust", "comprehensive", "properly").
- What was tried and rejected goes in only when it stops the next session repeating it.
- Omit an empty section; never "N/A".
- Mark UNVERIFIED (K7.3). Never paste a secret or a file holding one.
- **The first line says it all**; anything more goes in a "Details" section.
- **An issue lives where its fix lands.** A fork's defect in code shared with its parent is filed in the parent; what
  is the fork's own (its deploy values, its secrets, its workflow runs) in the fork, never the reverse.
- **Parked:** title `[PARKED] …`, body opening `## Status: parked`, the blocker, the unblock condition as a checklist.
- **Waiting:** label `waiting`, first body line `Waiting on: <issue, PR, person or event>`. Drop it when unblocked.
  End the line `, then close` when the issue is done once the issues or PRs it names close: the doctor closes it then.

### Issue template (default mode)

One issue per failing item; the title names the fix, not the symptom.

```markdown
**Title:** <imperative fix, e.g. "Pin the runtime version in CI instead of `latest`">

## What's wrong
<the observed state, not the theory>

## Evidence
<the exact command and its actual output>

## Why it matters
<the concrete failure this causes or risks>

## What "done" looks like
- [ ] <specific, checkable change>
- [ ] <the command above now passes>
- [ ] <CLAUDE.md updated if this changes documented state>
```

Reuse the repository's labels. Don't file what a mechanical fix settles in minutes (land the fix), or what an open issue covers.

### PR body template

```markdown
Fixes #<n>.
<!-- or: Relates to #<n>: <what this PR does NOT settle>. -->

<one imperative line: what changed>

## Details
- <change, by behaviour or by file>

Verified: <command> → <result>
```

**The issue reference is the first line, always**, including when the PR does not fix it (a reproducing test, a
workaround, a partial fix). A test that deliberately asserts known-bad behaviour names its issue in its own comment.
