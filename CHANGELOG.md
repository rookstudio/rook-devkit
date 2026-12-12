# Changelog

All notable changes to the devkit. The platform itself is versioned by its own repositories; this
file tracks guidance and tooling.

## 0.3.0

- Added a Windows path: `tools/rook.ps1` and `tools/rook.cmd` run the same Bash CLI through Git
  for Windows, installed skill commands use the native wrapper, and `doctor` detects `rl.exe`,
  `LOCALAPPDATA` and the Windows toolchain. CI now runs a Windows PowerShell smoke.
- Moved devkit-owned file work to `tools/lib/manifest_check.py` and `tools/lib/archive.py`. The
  toolchain no longer needs `jq`, GNU `tar`, `sha256sum`, `sed -i`, `readlink -f` or a GNU
  `timeout` for its own paths. `package` picks the host RID and strips PDB/XML like the official
  scripts.
- Tightened manifest preflight to the contract-3 reader rules: required identity, schemas,
  host API, capabilities, contributions, signatures, file lists and safe paths.
- Hardened `.github` workflows with least-privilege permissions, concurrency, timeouts, a Windows
  job and Dependabot; added issue routing and update instructions.
- Documented the source-only line, Windows/Git Bash setup and signed-package verification in the
  README, onboarding, compatibility, workflow and release guides.

## 0.2.0

- Removed the release-targeting mode. The public 1.0.0 artifact was withdrawn as a premature
  snapshot; `new-game --release` is refused, `verify` no longer falls back to an installed `rl`, and
  `doctor` warns about a local contract-2 line. Rook is source-only until a deliberate release.
- Added `ROOK-FRICTION.md` to every scaffold and `tools/rook friction init|add|path|list|share`.
  The log is local, append-only and never uploaded; secret-looking values are refused and `$HOME`
  is redacted. The platform-friction issue template and maintainer loop are documented.
- Made reuse the first design gate: the orientation, design and game skills, the game brief and the
  AGENTS snippet now require searching platform/shared seams before adding a per-game mechanism.
  Missing seams go to the friction log with the generalized fix.

## 0.1.2

- `doctor` reports optional toolchain gaps and a missing source checkout as `INFO`, so a clean
  release-mode setup is not presented as a warning.
- `version` no longer prints empty contract/package fields when no checkout exists.

## 0.1.1

- `doctor` no longer claims installed modules match the source line when no checkout is available;
  that check is now `INFO`, not a false `PASS`.
- `verify --load` refuses an installed launcher that lacks the contract-3 probe instead of printing
  a raw `Unknown option '--load'`.
- Generated run lines and the game brief point `RL_MODULES` at `bin/Debug`, the parent the loader
  scans, so the first command works.
- Source-mode onboarding documents the required `ws/` layout and the `Respect.CommandLine` checkout;
  release-mode quickstart, `--load` and packaging prerequisites are explicit.

## 0.1.0

- `tests/platform.sh` and the `platform` workflow: build a real `rook` checkout, scaffold with and
  without flags, run the generated host tests, probe `--load`, sign with an ephemeral key, verify
  under pinned trust, install and execute the generated command.
- `tools/rook verify --load` passes the production loader probe through.
- Source `rl module new` auto-detects the checkout, so a no-argument scaffold works before the SDK
  package is published.
- `doctor` classifies expected release/source skew and the unpublished SDK as `INFO`; only
  actionable setup problems count as warnings.
- `module verify` now offers an explicit `--load` probe; the default remains trust-only.
- `tools/rook registry init|add|build`: create a child registry from a package, then delegate the
  canonical signed document to `rook-registry/scripts/build-registry.py`.
- Public install-from-release, security policy, issue template and pull-request checklist.

- Nine agent skills: orientation, module design, game integration, content/mods, accounts,
  testing/verification, packaging/registry, platform contribution and troubleshooting.
- `tools/rook`: `doctor`, `bootstrap`, `install-skills`, `new-game`, `verify`, `package`, `registry`,
  `brief`, `version`.
- Task briefs, review checklist, persona prompts and a dated simulation report.
- Compatibility, platform map, onboarding, workflow, adoption loop and upstream findings.
