<!-- This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
     not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/. -->

# Kheona stack extension — Tauri

A desktop app in a folder of a Node repository (`desktop/`, holding `src-tauri/`). The repository's own stack stays Node: read
[node-ts.md](node-ts.md) too. Only who builds the app needs Rust; the people who install it need nothing.

```json
{ "role": "project", "workflows": { "ci": { "tauri": "desktop" } } }
```

## K1 — Toolchain

- **K1.1** `src-tauri/rust-toolchain.toml` names one exact version, never `stable`, with `clippy` and `rustfmt`. rustup installs it by
  itself, locally and in CI. CI refuses anything else.
- **K1.2** `Cargo.lock` is committed, and every command takes `--locked`. The direct crates and `@tauri-apps/cli` are exact pins, the
  `tauri` crate and the CLI at the same version.

## K2 — Pipeline

The Node gate's job "Check the Tauri app" runs on Linux: `cargo fmt --check`, `cargo clippy --locked --all-targets -- -D warnings`,
`cargo test --locked`. A pull request runs it only when it changes a file of the app's folder.

**Not covered yet:** building, signing, notarizing and publishing the app (K2.7). macOS code behind `cfg(target_os = "macos")` is not
compiled in CI either. Until then the app is built on a machine, and a repository that hands it out records that as a K2.7 gap.

```bash
npm run tauri -- build --bundles app      # a local, unsigned build
```

## K5 — What a page may do

- A window showing a remote address gets no capability: `src-tauri/capabilities/` is absent, or names no `remote`.
- Sign-in goes through the person's browser, never the app's window (providers refuse it, RFC 8252), and comes back through the app's
  own address scheme. Any program can open or claim that scheme: the answer it carries must be worth nothing without what the window
  kept (PKCE verifier, `state`), and the app accepts a fixed list of paths.

```bash
grep -rn '"remote"' src-tauri/capabilities 2>/dev/null       # expected: nothing
```
