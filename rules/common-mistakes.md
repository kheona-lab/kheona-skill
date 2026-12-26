<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Common mistakes

| Mistake | Why it fails |
|---|---|
| Marking items PASS from `CLAUDE.md` | Documentation records what was true once. Run the command. |
| A 90 % gate over an untested repository | Blocks every merge, disabled within a week. Ratchet (K4.4). |
| Trusting a coverage % without checking the denominator | Untested files are often absent, not 0 %: compare file counts first. |
| "Mostly green" | Not a status. PASS, FAIL or UNVERIFIED. |
| Auditing K1.4 by opening `renovate.json` first | The bot is the last of three topics. Read the currency, transitive line included. |
| `| head` on a dependency report | The `N upgradable dependencies are locked` line below the table is a finding. |
| Editing a generated caller | The next `kskill-callers.mjs check` fails. Change `.kheona.json`, or this repository. |
| Deploying production from `main` or a branch | Production comes from a version tag a person's release created (K2.8). |
| Changing or filing anything in `report` mode | The mode is the contract: `report` only reports. |
| Filing an issue for a mechanical fix | The default mode lands it; an issue is for what needs judgement. |
| A PR naming its issue only mid-body | First line, or the link is found only by reading the diff. |
| Auditing the source manifest | Dependencies inject permissions you never wrote (K5.3). |
| Resolving a Sentry issue when the PR opens | Resolve on merge, as `resolvedInNextRelease`. |
| Filing a GitHub issue for an emulator crash | Noise is resolved or filtered in Sentry with a reason. |
| Skipping a section because the stack file is missing | Write the stack file; it is part of the pass. |
| Saving a project rule to assistant memory | Invisible to the next clone and every fork. Write it in `CLAUDE.md` (K7.5). |
