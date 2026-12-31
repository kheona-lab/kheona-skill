# Changelog

## [2.30.1](https://github.com/kheona-lab/kheona-skill/compare/v2.30.0...v2.30.1) (2026-12-31)


### Bug Fixes

* **guard:** the fork re-check clears the clone its last run left on the runner ([#228](https://github.com/kheona-lab/kheona-skill/issues/228)) ([4bc76e7](https://github.com/kheona-lab/kheona-skill/commit/4bc76e70204ac833c33388899ff21e940d02613e))
* **renovate:** a lockfile update keeps every platform's packages, and CI refuses one that does not ([#230](https://github.com/kheona-lab/kheona-skill/issues/230)) ([e7b07a2](https://github.com/kheona-lab/kheona-skill/commit/e7b07a2ab9a1ddbaf663abd25bc741eacbbc13a2))

## [2.30.0](https://github.com/kheona-lab/kheona-skill/compare/v2.29.3...v2.30.0) (2026-12-31)


### Features

* **deploy:** the image build can upload its source maps to Sentry ([#227](https://github.com/kheona-lab/kheona-skill/issues/227)) ([63f0405](https://github.com/kheona-lab/kheona-skill/commit/63f0405c2066e0fca78021bb5b175c227d113e81))


### Bug Fixes

* **deps:** update ruby/setup-ruby action to v1.353.0 ([#224](https://github.com/kheona-lab/kheona-skill/issues/224)) ([40272be](https://github.com/kheona-lab/kheona-skill/commit/40272bee23047277e109f9ef69d131b9c85c5a94))

## [2.29.3](https://github.com/kheona-lab/kheona-skill/compare/v2.29.2...v2.29.3) (2026-12-27)


### Bug Fixes

* **repair:** a Python repository's tools are plain commands for Claude ([#222](https://github.com/kheona-lab/kheona-skill/issues/222)) ([ed894c9](https://github.com/kheona-lab/kheona-skill/commit/ed894c99baaff568132280bc198d18e593278217))

## [2.29.2](https://github.com/kheona-lab/kheona-skill/compare/v2.29.1...v2.29.2) (2026-12-27)


### Bug Fixes

* a repair's comment never starts Claude, and a token request survives a hiccup ([#220](https://github.com/kheona-lab/kheona-skill/issues/220)) ([6101ca3](https://github.com/kheona-lab/kheona-skill/commit/6101ca3c156d2f9c8f4f9b02c4d6351d6fcd9a91))

## [2.29.1](https://github.com/kheona-lab/kheona-skill/compare/v2.29.0...v2.29.1) (2026-12-27)


### Bug Fixes

* a repair and the Sentry triage read job logs again ([#218](https://github.com/kheona-lab/kheona-skill/issues/218)) ([a80824f](https://github.com/kheona-lab/kheona-skill/commit/a80824f44929746719513d9771a830cb97b4225f))

## [2.29.0](https://github.com/kheona-lab/kheona-skill/compare/v2.28.2...v2.29.0) (2026-12-27)


### Features

* small releases, repairs and simple majors finish by themselves ([#216](https://github.com/kheona-lab/kheona-skill/issues/216)) ([99e6498](https://github.com/kheona-lab/kheona-skill/commit/99e649830d66607b6458a810308ad26bddf02be5))

## [2.28.2](https://github.com/kheona-lab/kheona-skill/compare/v2.28.1...v2.28.2) (2026-12-27)


### Bug Fixes

* **sentry-triage:** try a refused fix again, read comments, name nobody ([#214](https://github.com/kheona-lab/kheona-skill/issues/214)) ([d9ffe03](https://github.com/kheona-lab/kheona-skill/commit/d9ffe0367dcb7b38ac648a44af485a25f557b49d))

## [2.28.1](https://github.com/kheona-lab/kheona-skill/compare/v2.28.0...v2.28.1) (2026-12-27)


### Bug Fixes

* **inbox:** a Python fix can be proven ([#212](https://github.com/kheona-lab/kheona-skill/issues/212)) ([ec17e7f](https://github.com/kheona-lab/kheona-skill/commit/ec17e7f65adabb8837198dffe1407d26e041c065))

## [2.28.0](https://github.com/kheona-lab/kheona-skill/compare/v2.27.2...v2.28.0) (2026-12-26)


### Features

* **inbox:** Sentry fixes are proven, then merge themselves ([#205](https://github.com/kheona-lab/kheona-skill/issues/205)) ([0c6f71d](https://github.com/kheona-lab/kheona-skill/commit/0c6f71d67ffb5ce9d55868bc3c84ffb71ff76739))
* **renovate:** kheona-skill moves once a week, one canary per stack first ([#210](https://github.com/kheona-lab/kheona-skill/issues/210)) ([105510f](https://github.com/kheona-lab/kheona-skill/commit/105510f98e778b2541e7306b639ce865c1c8f25e))


### Performance Improvements

* **ci:** a documentation PR stands on its base's green run, and Main's run is proof too ([#207](https://github.com/kheona-lab/kheona-skill/issues/207)) ([1fd660a](https://github.com/kheona-lab/kheona-skill/commit/1fd660af0caf624de785f9494e5783b116ca7388))

## [2.27.2](https://github.com/kheona-lab/kheona-skill/compare/v2.27.1...v2.27.2) (2026-12-25)


### Performance Improvements

* **ci:** tested code is never tested again, and short jobs wait behind no test suite ([#203](https://github.com/kheona-lab/kheona-skill/issues/203)) ([9351b49](https://github.com/kheona-lab/kheona-skill/commit/9351b495067b75d78820bf4bbe9626806612fa8e)), refs [#171](https://github.com/kheona-lab/kheona-skill/issues/171)

## [2.27.1](https://github.com/kheona-lab/kheona-skill/compare/v2.27.0...v2.27.1) (2026-12-25)


### Bug Fixes

* **ci:** build the Docker image on main when the gate reuses a green PR run ([#201](https://github.com/kheona-lab/kheona-skill/issues/201)) ([3805935](https://github.com/kheona-lab/kheona-skill/commit/3805935a0ba48206fa38c90c00d91ec4c7abbbf4))

## [2.27.0](https://github.com/kheona-lab/kheona-skill/compare/v2.26.4...v2.27.0) (2026-12-25)


### Features

* **inbox:** a library named in package.json is bumped on its release too ([#199](https://github.com/kheona-lab/kheona-skill/issues/199)) ([6b7e8ef](https://github.com/kheona-lab/kheona-skill/commit/6b7e8efd94325872034eeebf50c7a175fc32f673))

## [2.26.4](https://github.com/kheona-lab/kheona-skill/compare/v2.26.3...v2.26.4) (2026-12-25)


### Bug Fixes

* **broker:** a library fork may mirror its parent's release tags ([#197](https://github.com/kheona-lab/kheona-skill/issues/197)) ([346f5c2](https://github.com/kheona-lab/kheona-skill/commit/346f5c29855bf97ebc8d2349b9b4dda282cc1d2a))

## [2.26.3](https://github.com/kheona-lab/kheona-skill/compare/v2.26.2...v2.26.3) (2026-12-24)


### Bug Fixes

* **ci:** no fork notice from a repository without forks ([#194](https://github.com/kheona-lab/kheona-skill/issues/194)) ([8de74d4](https://github.com/kheona-lab/kheona-skill/commit/8de74d40e9e08f56ef4fdba38f6402970440e656))

## [2.26.2](https://github.com/kheona-lab/kheona-skill/compare/v2.26.1...v2.26.2) (2026-12-24)


### Bug Fixes

* **ci:** the Python gate reaches its scripts; fewer jobs, faster Flutter tests ([#192](https://github.com/kheona-lab/kheona-skill/issues/192)) ([9ad02b2](https://github.com/kheona-lab/kheona-skill/commit/9ad02b2dcd9e997a5c2db695c82b30a735e2aac9))

## [2.26.1](https://github.com/kheona-lab/kheona-skill/compare/v2.26.0...v2.26.1) (2026-12-24)


### Bug Fixes

* **ci:** library bumps keep the project's own tool majors, and iOS pins commit themselves ([#190](https://github.com/kheona-lab/kheona-skill/issues/190)) ([ad875f2](https://github.com/kheona-lab/kheona-skill/commit/ad875f22b2fa70dc9455bfb02751445cef865624))

## [2.26.0](https://github.com/kheona-lab/kheona-skill/compare/v2.25.1...v2.26.0) (2026-12-24)


### Features

* **ci:** the Node gate checks a Tauri app and installs private packages ([#188](https://github.com/kheona-lab/kheona-skill/issues/188)) ([10cf8ef](https://github.com/kheona-lab/kheona-skill/commit/10cf8efe2f14c78543c8b6c628242e929e6a0ea8))

## [2.25.1](https://github.com/kheona-lab/kheona-skill/compare/v2.25.0...v2.25.1) (2026-12-24)


### Bug Fixes

* **broker:** each shared workflow has its own token ceiling ([#183](https://github.com/kheona-lab/kheona-skill/issues/183)) ([1c0d91f](https://github.com/kheona-lab/kheona-skill/commit/1c0d91fe992efc3304a22602afd7b3f7e40b671a))
* **deploy:** cron jobs move only after the rollouts pass ([#185](https://github.com/kheona-lab/kheona-skill/issues/185)) ([0c77316](https://github.com/kheona-lab/kheona-skill/commit/0c77316dbe6df81a7542f169567195d3fa1475fc))
* **hooks:** findings reach Claude, and the repository checked is the command's ([#184](https://github.com/kheona-lab/kheona-skill/issues/184)) ([d3afca9](https://github.com/kheona-lab/kheona-skill/commit/d3afca931850d3fba01bae31122e351736b49fcc))
* **renovate:** give Renovate its own base directory on persistent runners ([#182](https://github.com/kheona-lab/kheona-skill/issues/182)) ([20d6364](https://github.com/kheona-lab/kheona-skill/commit/20d63647f6927d57356060504c146a47258bdd1f))


### Performance Improvements

* **ci:** a runner label for the short jobs, no npm cache on self-hosted, bumps installed as the gate does ([#186](https://github.com/kheona-lab/kheona-skill/issues/186)) ([7775a69](https://github.com/kheona-lab/kheona-skill/commit/7775a69ee07431fe82ae5b56b5665eed4d7c4285))

## [2.25.0](https://github.com/kheona-lab/kheona-skill/compare/v2.24.2...v2.25.0) (2026-12-22)


### Features

* Oxlint is the default TypeScript linter, ESLint still accepted ([#179](https://github.com/kheona-lab/kheona-skill/issues/179)) ([0630299](https://github.com/kheona-lab/kheona-skill/commit/06302994882c5fbe5829a9fc61d856a28075aed1))

## [2.24.2](https://github.com/kheona-lab/kheona-skill/compare/v2.24.1...v2.24.2) (2026-12-22)


### Bug Fixes

* **deps:** update all non-major dependencies ([#176](https://github.com/kheona-lab/kheona-skill/issues/176)) ([c6dec28](https://github.com/kheona-lab/kheona-skill/commit/c6dec28c97f854439fea4225876e8aea116c1523))
* **inbox:** keep git's global configuration, tokens included, to the job ([#178](https://github.com/kheona-lab/kheona-skill/issues/178)) ([e630eb1](https://github.com/kheona-lab/kheona-skill/commit/e630eb1dc0c5a293fadb9a4b84b2cf14ba1010c0))

## [2.24.1](https://github.com/kheona-lab/kheona-skill/compare/v2.24.0...v2.24.1) (2026-12-21)


### Bug Fixes

* **renovate:** restore the cache per run and remove it as root, for persistent runners ([#174](https://github.com/kheona-lab/kheona-skill/issues/174)) ([309b33e](https://github.com/kheona-lab/kheona-skill/commit/309b33ec06454fbb7866ac580e12f69b19369774))

## [2.24.0](https://github.com/kheona-lab/kheona-skill/compare/v2.23.0...v2.24.0) (2026-12-20)


### Features

* **ci:** fewer runner minutes: Flutter coverage opt-in, path-scoped repository checks, Renovate cache ([#172](https://github.com/kheona-lab/kheona-skill/issues/172)) ([7889f8d](https://github.com/kheona-lab/kheona-skill/commit/7889f8d4cee9995cc185bdf741ec60f505050150))

## [2.23.0](https://github.com/kheona-lab/kheona-skill/compare/v2.22.3...v2.23.0) (2026-12-20)


### Features

* **ci:** KSKILL_RUNNER_MACOS runs the iOS packages check on a self-hosted Mac ([#169](https://github.com/kheona-lab/kheona-skill/issues/169)) ([dab98a2](https://github.com/kheona-lab/kheona-skill/commit/dab98a2de840258567d48604c30ff672d1fde98d))

## [2.22.3](https://github.com/kheona-lab/kheona-skill/compare/v2.22.2...v2.22.3) (2026-12-20)


### Performance Improvements

* **ci:** fewer runner minutes: kheona-skill bumps twice a week, iOS packages once per input, no SDK cache on self-hosted ([#167](https://github.com/kheona-lab/kheona-skill/issues/167)) ([254d848](https://github.com/kheona-lab/kheona-skill/commit/254d8485b89a71a116396859fc6c3ac41e8a6d45))

## [2.22.2](https://github.com/kheona-lab/kheona-skill/compare/v2.22.1...v2.22.2) (2026-12-19)


### Bug Fixes

* **ci:** keep the tested tree 3 days and coverage reports 1 day ([#165](https://github.com/kheona-lab/kheona-skill/issues/165)) ([80fddf7](https://github.com/kheona-lab/kheona-skill/commit/80fddf73fec9995a12440b039c88db32361a14de))

## [2.22.1](https://github.com/kheona-lab/kheona-skill/compare/v2.22.0...v2.22.1) (2026-12-18)


### Bug Fixes

* **repos:** pass the repository listing through files, not argv ([#163](https://github.com/kheona-lab/kheona-skill/issues/163)) ([2ba65d8](https://github.com/kheona-lab/kheona-skill/commit/2ba65d8718600533ce0a2a48f8c1081c6dbfb4fc))

## [2.22.0](https://github.com/kheona-lab/kheona-skill/compare/v2.21.1...v2.22.0) (2026-12-18)


### Features

* KSKILL_RUNNER_LINUX sends the Linux jobs to a self-hosted runner ([#161](https://github.com/kheona-lab/kheona-skill/issues/161)) ([8d87175](https://github.com/kheona-lab/kheona-skill/commit/8d871759dcd6a917e125491952c70c4063f6b936))

## [2.21.1](https://github.com/kheona-lab/kheona-skill/compare/v2.21.0...v2.21.1) (2026-12-16)


### Bug Fixes

* **renovate:** run without artifact storage ([#158](https://github.com/kheona-lab/kheona-skill/issues/158)) ([d8afbb8](https://github.com/kheona-lab/kheona-skill/commit/d8afbb8699d36c725bcfc5ed5ebef7c59d5336fb))

## [2.21.0](https://github.com/kheona-lab/kheona-skill/compare/v2.20.0...v2.21.0) (2026-12-15)


### Features

* **settings:** keep artifacts and run logs 14 days (K2.11) ([#156](https://github.com/kheona-lab/kheona-skill/issues/156)) ([bc44da8](https://github.com/kheona-lab/kheona-skill/commit/bc44da8c5a358a9464c848ff557f3b60722ad5e2))

## [2.20.0](https://github.com/kheona-lab/kheona-skill/compare/v2.19.0...v2.20.0) (2026-12-08)


### Features

* **pr:** a repository with no other checks passes at once ([#153](https://github.com/kheona-lab/kheona-skill/issues/153)) ([24b86d9](https://github.com/kheona-lab/kheona-skill/commit/24b86d97ff91b5ce1a4000f552e3349763d9729b))

## [2.19.0](https://github.com/kheona-lab/kheona-skill/compare/v2.18.4...v2.19.0) (2026-12-08)


### Features

* **ci:** a repository with no stack gets the PR workflow, gated on the other apps' checks ([#151](https://github.com/kheona-lab/kheona-skill/issues/151)) ([d417f0c](https://github.com/kheona-lab/kheona-skill/commit/d417f0cb00c1d280b0db314a4ae6a72c9d9d647a))

## [2.18.4](https://github.com/kheona-lab/kheona-skill/compare/v2.18.3...v2.18.4) (2026-12-08)


### Bug Fixes

* **renovate:** kheona-skill updates land at every Renovate run, not in a night window no run reaches ([#149](https://github.com/kheona-lab/kheona-skill/issues/149)) ([526aca6](https://github.com/kheona-lab/kheona-skill/commit/526aca6a2bf1e35aede469a9214c346d6d65c299))

## [2.18.3](https://github.com/kheona-lab/kheona-skill/compare/v2.18.2...v2.18.3) (2026-12-08)


### Bug Fixes

* **ci:** fewer one-minute jobs per run, and coverage reports kept 7 days ([#147](https://github.com/kheona-lab/kheona-skill/issues/147)) ([4f0e56e](https://github.com/kheona-lab/kheona-skill/commit/4f0e56e5ff550c33f589d2fbc770cb0b4f891ea6))

## [2.18.2](https://github.com/kheona-lab/kheona-skill/compare/v2.18.1...v2.18.2) (2026-12-07)


### Bug Fixes

* **ci:** the gate reuses a green PR run again, and runs far less often ([#146](https://github.com/kheona-lab/kheona-skill/issues/146)) ([0793e3f](https://github.com/kheona-lab/kheona-skill/commit/0793e3fa45779fc01991e6f6c0b78521adda1fb6))
* **deps:** update ghcr.io/renovatebot/renovate docker tag to v45.20.1 ([#144](https://github.com/kheona-lab/kheona-skill/issues/144)) ([e258bb2](https://github.com/kheona-lab/kheona-skill/commit/e258bb2ab10bd10e71a0446b0a5e5261f072f3bf))

## [2.18.1](https://github.com/kheona-lab/kheona-skill/compare/v2.18.0...v2.18.1) (2026-12-07)


### Bug Fixes

* **deps:** update ghcr.io/renovatebot/renovate docker tag to v45.19.2 ([#142](https://github.com/kheona-lab/kheona-skill/issues/142)) ([03efe51](https://github.com/kheona-lab/kheona-skill/commit/03efe51345ef717082a2586b94f51ce932cffbdf))

## [2.18.0](https://github.com/kheona-lab/kheona-skill/compare/v2.17.0...v2.18.0) (2026-12-07)


### Features

* **k5.10:** every container image runs as a non-root user ([#139](https://github.com/kheona-lab/kheona-skill/issues/139)) ([d8d9976](https://github.com/kheona-lab/kheona-skill/commit/d8d99764e84056185725d150c1cbdc682b96d85e))

## [2.17.0](https://github.com/kheona-lab/kheona-skill/compare/v2.16.0...v2.17.0) (2026-12-07)


### Features

* **sentry-triage:** file no-fix Sentry issues as waiting on a person ([#138](https://github.com/kheona-lab/kheona-skill/issues/138)) ([3b9f533](https://github.com/kheona-lab/kheona-skill/commit/3b9f5333e5964e092c115627f91ead891a65329e))


### Bug Fixes

* **deps:** update ghcr.io/renovatebot/renovate docker tag to v45.19.1 ([#136](https://github.com/kheona-lab/kheona-skill/issues/136)) ([ab88b7d](https://github.com/kheona-lab/kheona-skill/commit/ab88b7dba69bed5eb5116ff59c9f78c34c732857))

## [2.16.0](https://github.com/kheona-lab/kheona-skill/compare/v2.15.0...v2.16.0) (2026-12-07)


### Features

* **sentry-triage:** close issues caused outside the code after 7 quiet days ([#135](https://github.com/kheona-lab/kheona-skill/issues/135)) ([9fe7925](https://github.com/kheona-lab/kheona-skill/commit/9fe79259b950048783a9ad174b9a99605b7df2fc))
* **sentry-triage:** label every Sentry issue `bug` ([#133](https://github.com/kheona-lab/kheona-skill/issues/133)) ([0e4e425](https://github.com/kheona-lab/kheona-skill/commit/0e4e4254c61923adfb6e2856d71eb51294e5b668))

## [2.15.0](https://github.com/kheona-lab/kheona-skill/compare/v2.14.2...v2.15.0) (2026-12-07)


### Features

* **sentry-triage:** close quiet one-offs, re-investigate recurring unverified issues ([#130](https://github.com/kheona-lab/kheona-skill/issues/130)) ([30cd63c](https://github.com/kheona-lab/kheona-skill/commit/30cd63c0c3806aa4ca7f6f7daf69f027568cce6c))


### Bug Fixes

* **sentry-triage:** give the triage the event's own contexts and breadcrumb data ([#132](https://github.com/kheona-lab/kheona-skill/issues/132)) ([b95321b](https://github.com/kheona-lab/kheona-skill/commit/b95321b2d14732eb6eaf3b69cc173fc250d228d8))

## [2.14.2](https://github.com/kheona-lab/kheona-skill/compare/v2.14.1...v2.14.2) (2026-12-07)


### Bug Fixes

* **deps:** update ghcr.io/renovatebot/renovate docker tag to v45.18.1 ([#128](https://github.com/kheona-lab/kheona-skill/issues/128)) ([8b3b1dc](https://github.com/kheona-lab/kheona-skill/commit/8b3b1dc86b78175982eeca15f2b52bf989d89b62))

## [2.14.1](https://github.com/kheona-lab/kheona-skill/compare/v2.14.0...v2.14.1) (2026-12-07)


### Bug Fixes

* **deps:** update all non-major dependencies ([#126](https://github.com/kheona-lab/kheona-skill/issues/126)) ([70fb37c](https://github.com/kheona-lab/kheona-skill/commit/70fb37cce9e5be3995abbb588d10dc7bf16b8783))

## [2.14.0](https://github.com/kheona-lab/kheona-skill/compare/v2.13.7...v2.14.0) (2026-12-06)


### Features

* **lib:** the library submodule may be submodules/keel ([#124](https://github.com/kheona-lab/kheona-skill/issues/124)) ([4a5a8dd](https://github.com/kheona-lab/kheona-skill/commit/4a5a8dde0985005c960399013e70884b1e637455))

## [2.13.7](https://github.com/kheona-lab/kheona-skill/compare/v2.13.6...v2.13.7) (2026-12-06)


### Bug Fixes

* **guard:** a repository named only as text is not the write's target ([#122](https://github.com/kheona-lab/kheona-skill/issues/122)) ([df516ba](https://github.com/kheona-lab/kheona-skill/commit/df516ba5a594b78b796c5f3a73c3f75ca6545821))

## [2.13.6](https://github.com/kheona-lab/kheona-skill/compare/v2.13.5...v2.13.6) (2026-12-06)


### Bug Fixes

* callers and presets name the kheona-lab organisation ([#120](https://github.com/kheona-lab/kheona-skill/issues/120)) ([5b0ae41](https://github.com/kheona-lab/kheona-skill/commit/5b0ae4106cb9f8cfb926c632c50d75bc21bae212))

## [2.13.5](https://github.com/kheona-lab/kheona-skill/compare/v2.13.4...v2.13.5) (2026-12-06)


### Bug Fixes

* **release:** refresh path dependencies in the release PR's pubspec.lock ([#117](https://github.com/kheona-lab/kheona-skill/issues/117)) ([f1cd4aa](https://github.com/kheona-lab/kheona-skill/commit/f1cd4aa78e95ea1cf0ec89d085173630d47f1521))

## [2.13.4](https://github.com/kheona-lab/kheona-skill/compare/v2.13.3...v2.13.4) (2026-12-06)


### Bug Fixes

* **packages:** check formatting after pub get ([#114](https://github.com/kheona-lab/kheona-skill/issues/114)) ([90b6a1b](https://github.com/kheona-lab/kheona-skill/commit/90b6a1b5b06d0dce345bdab0dbba9521fa080876))

## [2.13.3](https://github.com/kheona-lab/kheona-skill/compare/v2.13.2...v2.13.3) (2026-12-06)


### Bug Fixes

* **submodules:** clone with no credential helper, so Xcode's package resolution no longer hangs ([#112](https://github.com/kheona-lab/kheona-skill/issues/112)) ([5c6090c](https://github.com/kheona-lab/kheona-skill/commit/5c6090c46c42f0f0a0993f9f96c1c64e64210f42))

## [2.13.2](https://github.com/kheona-lab/kheona-skill/compare/v2.13.1...v2.13.2) (2026-12-05)


### Bug Fixes

* **release:** mint the consumers' tokens only when there is a topic to notify ([#110](https://github.com/kheona-lab/kheona-skill/issues/110)) ([5e67453](https://github.com/kheona-lab/kheona-skill/commit/5e6745361c8b1b25b542d56c7caed22d6471f058))

## [2.13.1](https://github.com/kheona-lab/kheona-skill/compare/v2.13.0...v2.13.1) (2026-12-05)


### Bug Fixes

* **release:** mint the per-owner tokens before notifying the forks ([#108](https://github.com/kheona-lab/kheona-skill/issues/108)) ([1dc3ba5](https://github.com/kheona-lab/kheona-skill/commit/1dc3ba5fbe1c4555de1d2ecbdd58f14c6a06966c))

## [2.13.0](https://github.com/kheona-lab/kheona-skill/compare/v2.12.4...v2.13.0) (2026-12-05)


### Features

* **ci:** per-package CI; private libraries as submodules, one fork per organisation ([#106](https://github.com/kheona-lab/kheona-skill/issues/106)) ([0a3d29b](https://github.com/kheona-lab/kheona-skill/commit/0a3d29bd18d4a01646b3d8922ba4feb0914bcde2))

## [2.12.4](https://github.com/kheona-lab/kheona-skill/compare/v2.12.3...v2.12.4) (2026-12-03)


### Bug Fixes

* **check:** require renovate.json and the Claude Code token everywhere ([#104](https://github.com/kheona-lab/kheona-skill/issues/104)) ([5960a55](https://github.com/kheona-lab/kheona-skill/commit/5960a55e996bdb2bfae29b9fe3a3e9e5edd41e8c))

## [2.12.3](https://github.com/kheona-lab/kheona-skill/compare/v2.12.2...v2.12.3) (2026-12-03)


### Bug Fixes

* **sync:** fast-forward a fork by pushing the parent's commits ([#102](https://github.com/kheona-lab/kheona-skill/issues/102)) ([82aeb40](https://github.com/kheona-lab/kheona-skill/commit/82aeb40c487f5f2d4c931719d3dee8a6d4d53d87))

## [2.12.2](https://github.com/kheona-lab/kheona-skill/compare/v2.12.1...v2.12.2) (2026-12-02)


### Bug Fixes

* **sync:** a fork with a rewritten parent gets an issue, not a crash ([#100](https://github.com/kheona-lab/kheona-skill/issues/100)) ([f536a49](https://github.com/kheona-lab/kheona-skill/commit/f536a49d5120cf5a26bc10460d283f34331d1884))

## [2.12.1](https://github.com/kheona-lab/kheona-skill/compare/v2.12.0...v2.12.1) (2026-12-02)


### Bug Fixes

* **deps:** update all non-major dependencies ([#97](https://github.com/kheona-lab/kheona-skill/issues/97)) ([839f79a](https://github.com/kheona-lab/kheona-skill/commit/839f79ab84672f0abe4a602b414947d8426b8807))
* **deps:** update major updates ([#98](https://github.com/kheona-lab/kheona-skill/issues/98)) ([76c73d6](https://github.com/kheona-lab/kheona-skill/commit/76c73d6f423d8308607a399478ff2839d1e4bf03))

## [2.12.0](https://github.com/kheona-lab/kheona-skill/compare/v2.11.0...v2.12.0) (2026-11-28)


### Features

* **forks:** a fork commits nothing; its deploy settings are the KSKILL_CD variable ([#96](https://github.com/kheona-lab/kheona-skill/issues/96)) ([b250d6d](https://github.com/kheona-lab/kheona-skill/commit/b250d6d757075eedd7048fd987a6e2105397365c))


### Bug Fixes

* **deps:** update all non-major dependencies ([#93](https://github.com/kheona-lab/kheona-skill/issues/93)) ([e19f230](https://github.com/kheona-lab/kheona-skill/commit/e19f2304bfacad5c246a4a475ae430280a388176))
* **renovate:** never update the Flutter tool constraint alone ([#95](https://github.com/kheona-lab/kheona-skill/issues/95)) ([c3bce66](https://github.com/kheona-lab/kheona-skill/commit/c3bce6669d8d88e62554cba94c1612c2c9a2902b))

## [2.11.0](https://github.com/kheona-lab/kheona-skill/compare/v2.10.5...v2.11.0) (2026-11-21)


### Features

* **rules:** K8.6 a store-delivered app can be told to update ([#88](https://github.com/kheona-lab/kheona-skill/issues/88)) ([c224ce4](https://github.com/kheona-lab/kheona-skill/commit/c224ce45f34cfb98435599a5d693d964c2123cc2))
* **static-web:** K4.6 a public site's face: tags, previews, icons, crawl files, one host ([#92](https://github.com/kheona-lab/kheona-skill/issues/92)) ([8db761d](https://github.com/kheona-lab/kheona-skill/commit/8db761d8167c934387719e8e6563674504e18310))

## [2.10.5](https://github.com/kheona-lab/kheona-skill/compare/v2.10.4...v2.10.5) (2026-11-18)


### Bug Fixes

* **deps:** update major updates to v26 ([#83](https://github.com/kheona-lab/kheona-skill/issues/83)) ([8f56cfc](https://github.com/kheona-lab/kheona-skill/commit/8f56cfc08e914e9150d19b7cf784fc568f664196))

## [2.10.4](https://github.com/kheona-lab/kheona-skill/compare/v2.10.3...v2.10.4) (2026-11-16)


### Bug Fixes

* **deps:** update all non-major dependencies ([#82](https://github.com/kheona-lab/kheona-skill/issues/82)) ([4931546](https://github.com/kheona-lab/kheona-skill/commit/4931546d192ba046a0ec1764462c44a9a3a10d76))

## [2.10.3](https://github.com/kheona-lab/kheona-skill/compare/v2.10.2...v2.10.3) (2026-11-12)


### Bug Fixes

* commit the lockfile and extend the preset here too ([#78](https://github.com/kheona-lab/kheona-skill/issues/78)) ([340fc33](https://github.com/kheona-lab/kheona-skill/commit/340fc33f12ab6a37fb3f7650dea411a11e8dba23)), closes [#55](https://github.com/kheona-lab/kheona-skill/issues/55) [#56](https://github.com/kheona-lab/kheona-skill/issues/56)

## [2.10.2](https://github.com/kheona-lab/kheona-skill/compare/v2.10.1...v2.10.2) (2026-11-12)


### Bug Fixes

* **flutter:** Renovate writes pubspec.lock with the pinned Flutter ([#76](https://github.com/kheona-lab/kheona-skill/issues/76)) ([86ffaa5](https://github.com/kheona-lab/kheona-skill/commit/86ffaa54a9c3c4c2eba17cb28c6ea06c3d7dbf46))

## [2.10.1](https://github.com/kheona-lab/kheona-skill/compare/v2.10.0...v2.10.1) (2026-11-11)


### Bug Fixes

* **inbox:** submodules clone with the library token after the per-owner helper is installed ([#69](https://github.com/kheona-lab/kheona-skill/issues/69)) ([38df025](https://github.com/kheona-lab/kheona-skill/commit/38df025671bf2be205688cc21134af772767c986))

## [2.10.0](https://github.com/kheona-lab/kheona-skill/compare/v2.9.0...v2.10.0) (2026-11-11)


### Features

* drop the deprecated delivery secret names ([#72](https://github.com/kheona-lab/kheona-skill/issues/72)) ([a9ecb40](https://github.com/kheona-lab/kheona-skill/commit/a9ecb4082ddc9bc815afa0729d1da810c35809b2))

## [2.9.0](https://github.com/kheona-lab/kheona-skill/compare/v2.8.0...v2.9.0) (2026-11-11)


### Features

* **deliver:** the delivery secrets are ANDROID_* and APPLE_*, the old names a deprecated fallback ([#70](https://github.com/kheona-lab/kheona-skill/issues/70)) ([34cce2b](https://github.com/kheona-lab/kheona-skill/commit/34cce2bc92d3e2c131e2e5ea92ef9dc738353ca1))

## [2.8.0](https://github.com/kheona-lab/kheona-skill/compare/v2.7.1...v2.8.0) (2026-11-10)


### Features

* **deliver:** the Android signing secrets are ANDROID_*, CM_* a deprecated fallback ([#63](https://github.com/kheona-lab/kheona-skill/issues/63)) ([1b81332](https://github.com/kheona-lab/kheona-skill/commit/1b81332fabd3ed968ec1d790b7de898fd3e4146e))
* **deliver:** the self-test's dry run runs each lane up to signing ([#66](https://github.com/kheona-lab/kheona-skill/issues/66)) ([e081298](https://github.com/kheona-lab/kheona-skill/commit/e0812988a66a41bd095c5ff00cbccb1d676c9f52))
* **setup:** walk through each secret without reading it, check the App, resume where it stopped ([#64](https://github.com/kheona-lab/kheona-skill/issues/64)) ([86da0cf](https://github.com/kheona-lab/kheona-skill/commit/86da0cf306f75de0a2a45154143096261992c44f))


### Bug Fixes

* **deliver-flutter:** accept a distribution .p12 without a password ([#68](https://github.com/kheona-lab/kheona-skill/issues/68)) ([7139bb8](https://github.com/kheona-lab/kheona-skill/commit/7139bb8aa2b0cede6b6bd3132b5a44de62b6418b))

## [2.7.1](https://github.com/kheona-lab/kheona-skill/compare/v2.7.0...v2.7.1) (2026-11-10)


### Bug Fixes

* **renovate:** one kheona-skill PR per release, and a warning when the plan runs behind it ([#61](https://github.com/kheona-lab/kheona-skill/issues/61)) ([a63689f](https://github.com/kheona-lab/kheona-skill/commit/a63689f9db2d3a04e7808c20e576847ed537f466))

## [2.7.0](https://github.com/kheona-lab/kheona-skill/compare/v2.6.2...v2.7.0) (2026-11-10)


### Features

* one shared workflow per job, the stack read from the repository ([#58](https://github.com/kheona-lab/kheona-skill/issues/58)) ([64fa007](https://github.com/kheona-lab/kheona-skill/commit/64fa007a8929f11ca533946206bc07d88fd77cd5))
* two modes for /kheona, the default fixes and files, report only reports ([#60](https://github.com/kheona-lab/kheona-skill/issues/60)) ([648ecef](https://github.com/kheona-lab/kheona-skill/commit/648ecef24c1d3c69d533316c9ac7e42b1cbd1818))

## [2.6.2](https://github.com/kheona-lab/kheona-skill/compare/v2.6.1...v2.6.2) (2026-11-10)


### Bug Fixes

* the Claude guard hook checks only what can reach the write ([#53](https://github.com/kheona-lab/kheona-skill/issues/53)) ([9e46216](https://github.com/kheona-lab/kheona-skill/commit/9e46216e5c6921a88cda6d08c5c028e61984f3a9))

## [2.6.1](https://github.com/kheona-lab/kheona-skill/compare/v2.6.0...v2.6.1) (2026-11-10)


### Bug Fixes

* Renovate updates lib and kheona-skill themselves again ([#51](https://github.com/kheona-lab/kheona-skill/issues/51)) ([893c417](https://github.com/kheona-lab/kheona-skill/commit/893c4177041c0f9d2a5d5270612872aa3e7cd4e9))

## [2.6.0](https://github.com/kheona-lab/kheona-skill/compare/v2.5.0...v2.6.0) (2026-11-10)


### Features

* **ci-flutter:** check the iOS Swift package pins and resolve them on pull requests ([#46](https://github.com/kheona-lab/kheona-skill/issues/46)) ([ca07de9](https://github.com/kheona-lab/kheona-skill/commit/ca07de99b783341d94d925c542bbe7cbabc56b2f))


### Bug Fixes

* Renovate's kheona-skill PR passes CI, in repositories that carry lib too ([#49](https://github.com/kheona-lab/kheona-skill/issues/49)) ([2c7db2f](https://github.com/kheona-lab/kheona-skill/commit/2c7db2f32ad6f6403817f53c1276ccee1eff47ea))
* the Claude guard hook checks only commands that write ([#50](https://github.com/kheona-lab/kheona-skill/issues/50)) ([a17e275](https://github.com/kheona-lab/kheona-skill/commit/a17e275e1af6d789f5cfbe7d542d3f6cc6eda33b))
* the lib bump leaves lib's git dependencies alone ([#48](https://github.com/kheona-lab/kheona-skill/issues/48)) ([264d98c](https://github.com/kheona-lab/kheona-skill/commit/264d98c4d3b521b729eeb2453d93fabfe1a44b54))

## [2.5.0](https://github.com/kheona-lab/kheona-skill/compare/v2.4.0...v2.5.0) (2026-11-10)


### Features

* Flutter test builds are named after the next patch; a released commit is refused ([#44](https://github.com/kheona-lab/kheona-skill/issues/44)) ([12c1325](https://github.com/kheona-lab/kheona-skill/commit/12c13258501b7d6cc562b7046c3de5d7c2664aff))
* production runs the image staging tested; APP_VERSION is set at deploy ([#43](https://github.com/kheona-lab/kheona-skill/issues/43)) ([ebb1453](https://github.com/kheona-lab/kheona-skill/commit/ebb1453548628771c76ba01b7d8e1147c5ca03ba))

## [2.4.0](https://github.com/kheona-lab/kheona-skill/compare/v2.3.2...v2.4.0) (2026-11-10)


### Features

* the guard runs locally, as git hooks and a Claude Code hook ([#42](https://github.com/kheona-lab/kheona-skill/issues/42)) ([1239657](https://github.com/kheona-lab/kheona-skill/commit/1239657d4460545b9ea65fd53372f7c4daa35909))
* the setup command, the delivery rule, the delivery dry run ([#40](https://github.com/kheona-lab/kheona-skill/issues/40)) ([869804f](https://github.com/kheona-lab/kheona-skill/commit/869804fe21650af52efa8a6907f9a56d488469bb))

## [2.3.2](https://github.com/kheona-lab/kheona-skill/compare/v2.3.1...v2.3.2) (2026-11-10)


### Bug Fixes

* the guard reads no account id inside a commit SHA ([#39](https://github.com/kheona-lab/kheona-skill/issues/39)) ([9e91c19](https://github.com/kheona-lab/kheona-skill/commit/9e91c1999827acbfd0c902ac1b30e9b814a88d19))
* the token broker's health endpoint is /healthcheck ([#37](https://github.com/kheona-lab/kheona-skill/issues/37)) ([6a52a65](https://github.com/kheona-lab/kheona-skill/commit/6a52a65840a15147e4d7e869390658716c10435f))

## [2.3.1](https://github.com/kheona-lab/kheona-skill/compare/v2.3.0...v2.3.1) (2026-11-10)


### Bug Fixes

* Renovate's npm may fetch a direct git dependency ([#35](https://github.com/kheona-lab/kheona-skill/issues/35)) ([53733f7](https://github.com/kheona-lab/kheona-skill/commit/53733f7132de3a89f9364d14a8e69645a25abfc3))

## [2.3.0](https://github.com/kheona-lab/kheona-skill/compare/v2.2.2...v2.3.0) (2026-11-10)


### Features

* rule-0 status, conventional PR titles, Renovate reads lib, broker /health ([#33](https://github.com/kheona-lab/kheona-skill/issues/33)) ([b775a0b](https://github.com/kheona-lab/kheona-skill/commit/b775a0b914a88e0ef3fcabf0cf27525383d76ce9))

## [2.2.2](https://github.com/kheona-lab/kheona-skill/compare/v2.2.1...v2.2.2) (2026-11-09)


### Bug Fixes

* the Sentry triage asks the broker for its own tokens ([#31](https://github.com/kheona-lab/kheona-skill/issues/31)) ([e2ff5ed](https://github.com/kheona-lab/kheona-skill/commit/e2ff5edb81c3348e0db9445e14c0d6f52c723c45))

## [2.2.1](https://github.com/kheona-lab/kheona-skill/compare/v2.2.0...v2.2.1) (2026-11-09)


### Bug Fixes

* the Node gate never skips a push run ([#29](https://github.com/kheona-lab/kheona-skill/issues/29)) ([d8cecd4](https://github.com/kheona-lab/kheona-skill/commit/d8cecd4febdbc6feba78d00d05e319459624abaf))

## [2.2.0](https://github.com/kheona-lab/kheona-skill/compare/v2.1.1...v2.2.0) (2026-11-09)


### Features

* the release path tests what it ships ([#27](https://github.com/kheona-lab/kheona-skill/issues/27)) ([1683119](https://github.com/kheona-lab/kheona-skill/commit/1683119edee0160186f343c126ecf900e86265f4))

## [2.1.1](https://github.com/kheona-lab/kheona-skill/compare/v2.1.0...v2.1.1) (2026-11-09)


### Bug Fixes

* **renovate:** mint the owner's token through the broker's across-owners grant ([#24](https://github.com/kheona-lab/kheona-skill/issues/24)) ([d343ebb](https://github.com/kheona-lab/kheona-skill/commit/d343ebb02bcd2e8fd4e30dde26ea8665d764e6fd))

## [2.1.0](https://github.com/kheona-lab/kheona-skill/compare/v2.0.2...v2.1.0) (2026-11-09)


### Features

* the kheona Claude Code skill lives here: SKILL.md, stacks/, enforce.sh ([#21](https://github.com/kheona-lab/kheona-skill/issues/21)) ([9b0b2e7](https://github.com/kheona-lab/kheona-skill/commit/9b0b2e71d0f0b33e617d9aca75198383cc3f7641))


### Bug Fixes

* **renovate:** run as the App's own login, so Renovate finds its Dependency Dashboard ([#22](https://github.com/kheona-lab/kheona-skill/issues/22)) ([3ee97ea](https://github.com/kheona-lab/kheona-skill/commit/3ee97ea29d48eeee71e8a8925a32fab32f1c1b01))

## [2.0.2](https://github.com/kheona-lab/kheona-skill/compare/v2.0.1...v2.0.2) (2026-11-09)


### Bug Fixes

* **ci:** retry tool downloads; free disk on the Android delivery runner ([#11](https://github.com/kheona-lab/kheona-skill/issues/11)) ([8556e7e](https://github.com/kheona-lab/kheona-skill/commit/8556e7e6be7e3c6efa9c3d3dc9997d470237212f))
* **renovate:** run the plan script from this version's files, not the caller's checkout ([#19](https://github.com/kheona-lab/kheona-skill/issues/19)) ([69da522](https://github.com/kheona-lab/kheona-skill/commit/69da522a2e1138153e2442fe94b3468ce1ff336b))

## [2.0.1](https://github.com/kheona-lab/kheona-skill/compare/v2.0.0...v2.0.1) (2026-11-09)


### Bug Fixes

* **callers:** a repository with no stack still gets [@claude](https://github.com/claude), the inbox and release-please; a library its forks' notice ([#15](https://github.com/kheona-lab/kheona-skill/issues/15)) ([96429de](https://github.com/kheona-lab/kheona-skill/commit/96429deb38d05b8d61e088f3b3fef509b051c7b6))
* **guard:** a squash merge's Co-authored-by trailer for the own App is its identity ([#14](https://github.com/kheona-lab/kheona-skill/issues/14)) ([70f83eb](https://github.com/kheona-lab/kheona-skill/commit/70f83ebab0a624fa03e40b56cdb74ce0b272b81e))
* **release-check:** a fork's published release deploys production ([#17](https://github.com/kheona-lab/kheona-skill/issues/17)) ([25690fd](https://github.com/kheona-lab/kheona-skill/commit/25690fd800737180bca369daf90c2fb2211f84c7))

## [2.0.0](https://github.com/kheona-lab/kheona-skill/compare/v1.0.3...v2.0.0) (2026-11-08)


### ⚠ BREAKING CHANGES

* callers must be regenerated at v2. The prod branch and its release PR are no longer used; kskill-deploy.yml takes no environment input.

### Features

* production releases from version tags, merged by a person ([#8](https://github.com/kheona-lab/kheona-skill/issues/8)) ([f646f8b](https://github.com/kheona-lab/kheona-skill/commit/f646f8bc11861904598d913a3dc19cd840b43a79))


### Bug Fixes

* kheona-skill's own App is an authorized author; KSKILL_BOT is required everywhere ([#10](https://github.com/kheona-lab/kheona-skill/issues/10)) ([90385cd](https://github.com/kheona-lab/kheona-skill/commit/90385cd2f2f75fa90425d8150f7cb406f86aba80))
