// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Usage: node kskill-lock-platforms.mjs <package-lock.json>...
// Prints one line per incomplete lockfile: <path> TAB <how many> TAB <the first ones>. Always exits 0.
// npm locks the optional packages of every platform (`@typescript/typescript-darwin-arm64`, ...). Rebuilt over a
// node_modules another install left, it keeps only this machine's: `npm ci` then installs no compiler, linter or test
// database anywhere else, without a word. The parent still names them, so the lockfile alone shows it.
import { readFileSync } from "node:fs";

/** Whether `name` resolves from the package at `from`, looking up through the parent folders as Node does. */
function resolves(packages, from, name) {
  for (let dir = from; ; ) {
    if (packages[`${dir ? `${dir}/` : ""}node_modules/${name}`]) return true;
    if (!dir) return false;
    const nested = dir.lastIndexOf("/node_modules/");
    if (nested >= 0) dir = dir.slice(0, nested);
    else dir = dir.startsWith("node_modules/") || !dir.includes("/") ? "" : dir.slice(0, dir.lastIndexOf("/"));
  }
}

for (const file of process.argv.slice(2)) {
  let packages;
  try { packages = JSON.parse(readFileSync(file, "utf8")).packages ?? {}; } catch { continue; } // npm ci names it
  const missing = new Set();
  for (const [path, entry] of Object.entries(packages)) {
    if (entry.link || entry.inBundle) continue; // a link's target has its own entry; a bundle carries its own files
    for (const name of Object.keys(entry.optionalDependencies ?? {})) if (!resolves(packages, path, name)) missing.add(name);
  }
  if (missing.size) console.log(`${file}\t${missing.size}\t${[...missing].slice(0, 3).join(", ")}`);
}
