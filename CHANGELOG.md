# Changelog

## 0.7.0

- `tools/rook audit` is a thin adapter over `rl dev audit`: it maps `--tests`/`--no-tests`,
  `--load`, `--publish` to `--tier publish`, `--sign`, `--trust-key`, `--report`, `--keep` and
  `--json`, reads the native JSON scorecard and prints its checks/hard/warnings. Hard failures and
  failed tiers exit non-zero. The Python static policy (`tools/lib/audit_policy.py`) is deleted.
- `tools/rook registry add|remove|verify` delegate to `rl dev registry add|remove|check`; the
  Python tar reader and registry JSON writer are removed. `registry build` runs the native check and
  then the official `rook-registry` builder. `--kind`, `--min-host-api` and `--depends` are refused
  because the package manifest is authoritative.
- `tools/rook dev` delegates to `rl dev run` (no devkit staging or `RL_MODULES` assembly) and adds
  `--install`, `--ephemeral`, `--no-fixtures`, `--profile` and `--keep` passthrough.
- `tools/rook verify` delegates to `rl dev verify`; `--tests`/`--trust-mode` fall back to native
  `rl module verify`. The devkit no longer stages a clean root or sets trust environment variables.
- `tools/rook dev`, `audit` and `registry` probe the optional native `dev` module and fail with an
  install path instead of silently using a second implementation.
- `tests/check.sh` asserts no `audit_policy` references and no tar/manifest writer in
  `registry.sh`, and compares `tools/rook audit` with direct `rl dev audit` on one scaffolded
  module. The drift check skips with a named reason when the optional `dev` module is absent.

## 0.6.0

- `rl module registry check` and `tools/rook registry verify`: the native publication gate reads
  every child-registry entry and archive, matches manifest id/version/kind/host API/dependencies,
  checks ABI, provenance, host-owned files and the publisher signature, and never loads module
  code.
- `tools/rook registry build` runs that gate before the canonical registry builder; the official
  `rook-registry` release path runs it with the official module key and refuses unsigned packages.
- `tools/rook check` wraps `rl module check`, so the documented path is
  `new -> check -> verify -> package -> registry`.
- `tools/rook dev` packs the exact archive into an isolated root beside the bundled modules and
  runs a nested `rl`; the user's installed modules are untouched.
- `tools/rook audit` runs the native source/package/registry gates plus the static module policy;
  `--publish` requires a signed package and matching key. Hard failures block a publish claim.
- The stale claim that third-party authors have no `rl module pack` was removed; the packaging
  skill and registry references now name the native commands.

## 0.5.0

- `rl module new --template game|extension` and `tools/rook new-module`; a game gets
  `GAME-BRIEF.md`, an extension gets `MODULE-BRIEF.md`.
- A release launcher carries `sdk-feed/`; the scaffold writes a local `nuget.config`, so a module
  author can restore the SDK packages without a source checkout.
- `rl module check`/`verify` cover the extension shape through the same gates.

## 0.4.4

- Make the platform smoke fail with a named error when the launcher predates `rl module pack` instead
  of failing later on an unknown command.

## 0.4.3

- Let the Windows smoke run on a bare runner without a launcher while still rejecting any other
  `doctor` failure.

## 0.4.2

- Fix `doctor` when no launcher is on `PATH` and no source checkout exists: the contract probe no
  longer dereferences an unset variable, so the release lint can report the missing launcher instead
  of crashing.

## 0.4.1

- Remove the last reference to the retired `--release` smoke from the Windows gate description.

## 0.4.0

- Authoring moved into the launcher: `rl module check`, `rl module verify` and `rl module pack` own
  source gates, trust/admission and packaging. `rl module pack` publishes, strips host-owned
  binaries, writes `provenance.json`, signs version 3 when supplied a key, verifies the staged
  package and writes a deterministic archive.
- The devkit no longer carries a manifest mirror or packager. `tools/rook new-game`, `verify` and
  `package` delegate to the launcher; `brief`, `friction` and `install-skills` remain the
  agent-facing helpers.
- Added a Windows path: `tools/rook.ps1` and `tools/rook.cmd` run the same Bash CLI through Git for
  Windows. CI runs a Windows PowerShell smoke.
- Hardened `.github` workflows with least-privilege permissions, concurrency, timeouts, a Windows
  job and Dependabot; issue and PR templates route correctly.
- Reworked onboarding around the installed launcher. A module author no longer needs a Rook source
  checkout, `jq`, GNU tar or a devkit packager.
