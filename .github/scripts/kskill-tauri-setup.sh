# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# shellcheck shell=bash
# What a Linux runner needs to compile a Tauri app: the system's web view, and the Rust version the app pins
# (src-tauri/rust-toolchain.toml). Installs only what is missing: a self-hosted runner keeps both.
#
# Usage, from the src-tauri folder: bash .github/scripts/kskill-tauri-setup.sh
set -euo pipefail

RUSTUP_VERSION=1.29.4
case $(uname -m) in
  x86_64) RUSTUP_SHA256=dd881cd289f588cae10e098b675fe77e2dc66cba7246a2ef2381f33a0f363c13 ;;
  aarch64) RUSTUP_SHA256=62688ed6e38d7331725d3d7d6029811188350be85d74f07f6edf22929a8a9125 ;;
  *) echo "::error::No Rust installer pinned for $(uname -m)."; exit 1 ;;
esac

packages=(build-essential libwebkit2gtk-4.1-dev librsvg2-dev libayatana-appindicator3-dev libssl-dev libxdo-dev)
missing=()
for p in "${packages[@]}"; do dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p"); done
if [ ${#missing[@]} -gt 0 ]; then
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${missing[@]}" >/dev/null
fi

export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v rustup >/dev/null; then
  init=$(mktemp -d)/rustup-init # it refuses to run under another name
  curl -sSfL --retry 5 --retry-all-errors -o "$init" "https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/$(uname -m)-unknown-linux-gnu/rustup-init"
  echo "$RUSTUP_SHA256  $init" | sha256sum -c - >/dev/null
  chmod +x "$init"
  "$init" -y -q --no-modify-path --profile minimal --default-toolchain none
fi
[ -z "${GITHUB_PATH:-}" ] || echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"
rustup toolchain install # the one rust-toolchain.toml names, with its components
want=$(sed -nE 's/^channel *= *"([0-9.]+)"$/\1/p' rust-toolchain.toml)
have=$(rustc --version | awk '{print $2}')
[ "$have" = "$want" ] || { echo "::error::Rust $have installed, $want pinned."; exit 1; }
rustc --version
