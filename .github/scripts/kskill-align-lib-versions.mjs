// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
// not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
// After submodules/lib moved to a new version (the inbox's bump-lib job, kskill-inbox-bump-lib.yml), makes this project's lockfile resolve every package
// lib declares at the exact version lib's lockfile resolves, so kskill-check-lib-versions.mjs passes
// (submodules/lib/CLAUDE.md, "Rules for any project consuming this library", rule 1).
// - A package this project declares too: installed at lib's exact version (saved exact, so a lock file refresh
//   cannot move it within a range), in the section it already has. A tool only lib's devDependencies name keeps
//   this project's major (`ownMajor` below).
// - A package only lib declares (it reaches this project through lib, e.g. an SDK lib uses): pinned with an
//   npm `overrides` entry, kept in sync with lib on every bump. Without it npm resolves lib's semver range to
//   whatever is newest on the registry, which drifts from lib's own lockfile one patch at a time.
// - A devDependency only lib declares: npm installs a `file:` directory dependency's devDependencies too, so it
//   lands in this project's lockfile and drifts the same way (knip 6.43.0 against lib's 6.42.1 failed the lib
//   3.3.0 bump). Pinned by an `overrides` entry scoped to lib's package, so a project dependency that wants
//   another major of the same tool (globals, eslint...) keeps its own copy.
// - A package lib takes from git, a URL or a path (kheona-skill's shared configs: `github:owner/kheona-skill#<sha>`)
//   has no registry version to align on: left alone, the project keeps its own reference (Renovate moves it).
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// The library submodule: LIB_PATH (the inbox sets it), else submodules/keel, else submodules/lib (its path before keel).
const LIB = process.env.LIB_PATH || (existsSync('submodules/keel/package.json') ? 'submodules/keel' : 'submodules/lib');

const readJson = (path) => JSON.parse(readFileSync(path, 'utf8'));

const manifest = readJson('package.json');
const libManifest = readJson(join(LIB, 'package.json'));
const libLock = readJson(join(LIB, 'package-lock.json')).packages ?? {};
const libSpecs = { ...libManifest.peerDependencies, ...libManifest.devDependencies, ...libManifest.dependencies };
const fromRegistry = (spec) => !/^(git[+:]|github:|gitlab:|bitbucket:|https?:|file:|link:|workspace:)|^[\w.-]+\/[\w.-]+(#.*)?$/.test(String(spec));
const declaredByLib = Object.keys(libSpecs).filter((name) => fromRegistry(libSpecs[name]));
const libVersion = (name) => libLock[`node_modules/${name}`]?.version;
const declaredHere = (name) => name in (manifest.dependencies ?? {}) || name in (manifest.devDependencies ?? {});

// A tool only lib's devDependencies name (typescript, knip, prettier...) never loads beside lib at runtime: it follows
// lib within the major this project runs, never across one. lib 4.4.1's TypeScript 7 made every consumer still on
// typescript-eslint uninstallable (`npm ci`: ERESOLVE); a major is the project's own update, Renovate's.
const libDevOnly = (name) => !(name in { ...libManifest.dependencies, ...libManifest.peerDependencies });
const lock = readJson('package-lock.json').packages ?? {};
const major = (version) => String(version).split('.')[0];
const ownMajor = (name) => {
  const here = lock[`node_modules/${name}`]?.version;
  return libDevOnly(name) && here !== undefined && major(here) !== major(libVersion(name));
};

const specsFor = (section) =>
  Object.keys(manifest[section] ?? {})
    .filter((name) => declaredByLib.includes(name) && libVersion(name) && !ownMajor(name))
    .map((name) => `${name}@${libVersion(name)}`);

// Transitive-only packages: pin through `overrides`. lib's runtime/peer packages at the top level (the project
// runs them); lib's devDependencies under lib's own package name (only lib's copy is lib's).
const libRuntime = [...Object.keys(libManifest.dependencies ?? {}), ...Object.keys(libManifest.peerDependencies ?? {})].filter((name) => declaredByLib.includes(name));
const transitive = libRuntime.filter((name) => !declaredHere(name) && libVersion(name));
const transitiveDev = Object.keys(libManifest.devDependencies ?? {}).filter((name) => declaredByLib.includes(name)).filter((name) => !libRuntime.includes(name) && !declaredHere(name) && libVersion(name));
// The project's own overrides stay; every pin for a package lib declares is recomputed from lib's lockfile.
const ownOverrides = Object.entries(manifest.overrides ?? {}).filter(([name]) => !declaredByLib.includes(name) && name !== libManifest.name);
const libPins = transitive.map((name) => [name, libVersion(name)]);
const libDevPins = transitiveDev.length > 0 ? [[libManifest.name, Object.fromEntries(transitiveDev.map((name) => [name, libVersion(name)]))]] : [];
const overrides = [...ownOverrides, ...libPins, ...libDevPins].sort(([a], [b]) => a.localeCompare(b));
if (overrides.length > 0 || manifest.overrides !== undefined) {
  manifest.overrides = Object.fromEntries(overrides);
  writeFileSync('package.json', `${JSON.stringify(manifest, null, 2)}\n`);
}

// npm keeps a locked package an override now contradicts (`npm ls`: invalid) instead of resolving it again: lib
// 4.4.6's mongodb 8 stayed at 7.10.1 in a project that gets mongodb only through lib. `npm update` on those names,
// after the installs below, resolves them at the pinned version (deleting their lock entries instead left mongodb
// only under lib's linked tree, out of reach of the project's own mongodb-memory-server).
const stale = libPins
  .filter(([name, version]) => Object.keys(lock).some((path) => path.endsWith(`node_modules/${name}`) && lock[path].version !== version))
  .map(([name]) => name);

const production = specsFor('dependencies');
const development = specsFor('devDependencies');

if (production.length > 0) execFileSync('npm', ['install', '--save-exact', ...production], { stdio: 'inherit' });
if (development.length > 0) execFileSync('npm', ['install', '--save-dev', '--save-exact', ...development], { stdio: 'inherit' });
if (production.length === 0 && development.length === 0) execFileSync('npm', ['install'], { stdio: 'inherit' });
if (stale.length > 0) execFileSync('npm', ['update', ...stale], { stdio: 'inherit' });
console.log(`Aligned on lib: ${[...production, ...development].join(' ') || 'nothing declared here'}; pinned through overrides: ${[...transitive, ...transitiveDev].join(' ') || 'none'}`);
