<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Built for the free plan

- Workflows are shared from a public repository, which a private repository on any plan may call.
- No required reviewers or protected tags on private repositories: a deploy checks that its tag is on `main`, and production trusts version tags through OIDC.
- No secret needs an organization: every value is a repository variable or secret, passed by name.
- The token broker fits a free Cloudflare Worker.

## A self-hosted Linux runner

GitHub bills no minutes for a self-hosted runner. Past the free plan's included minutes, the Linux jobs can run on your own machine instead: set the repository variable `KSKILL_RUNNER_LINUX` to the runner's label (`gh variable set KSKILL_RUNNER_LINUX -R owner/repo --body example-runner`), on each repository, since organisation variables don't reach private repositories on the free plan. Every job that would run on `ubuntu-26.04` goes there; deleting the variable sends them back at once.

- What stays on GitHub: ARM image builds (built natively on GitHub's ARM runners, never emulated) and macOS jobs (the iOS check can move to a Mac of yours: below). Those draw on the plan's included minutes first.
- The runner needs what GitHub's ubuntu image gives these jobs directly: git, jq, gh, Node, kubectl, the AWS CLI, shellcheck, git-crypt, Python 3 and Docker with buildx; the rest is installed by the jobs themselves.
- A self-hosted runner keeps what one job leaves for the next. Register it only for private repositories of one organisation, and never let a public repository use it.
- The shared workflows keep their git configuration, tokens included, in a file of the job (`RUNNER_TEMP`), never in the runner's `~/.gitconfig`. Two runner services on one machine still need a home directory each: a repository's own jobs may write there.
- Most jobs last seconds and queue behind the few long ones. Register more runner services on the same machine under a second label, and set `KSKILL_RUNNER_LINUX_SMALL` to it: the title, settings, review, release check, merge, release and fork sync jobs go there. They use next to no CPU or memory; the builds and test suites stay on `KSKILL_RUNNER_LINUX`.
- When it is offline, jobs wait in the queue (GitHub cancels them after 24 hours).
- The Flutter SDK is not cached there: the runner keeps it on its disk (the tool cache, `RUNNER_TOOL_CACHE`) with the pub cache, and the setup reuses it. Each Flutter version stays there until removed: prune old ones with the disk.

## A self-hosted Mac for the iOS check

macOS minutes bill at ten times Linux's. The Flutter CI's `iOS packages` job (Swift package resolution, no signing) can run on your own Mac: set `KSKILL_RUNNER_MACOS` to its runner label, on each repository; deleting it sends the job back to `macos-26`. Store deliveries never move: they hold the signing keys and stay on GitHub's ephemeral Mac.

- The Mac needs Xcode as `/Applications/Xcode_<version>.app` for each `workflows.cd.ios.xcode` the repositories set (a symlink to `Xcode.app` will do), plus git, jq and gh. Flutter is installed by the job and kept on the disk.
- The job selects Xcode through `DEVELOPER_DIR`, never `sudo`: the Mac's own `xcode-select` is left alone.
- Same rules as the Linux runner: private repositories of one organisation only; jobs wait in the queue while it is offline.
