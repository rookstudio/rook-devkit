# Rook Devkit

Status: current · Owner: rook-devkit · Read next: [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md), [docs/ONBOARDING.md](docs/ONBOARDING.md)

[![devkit](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml)
[![platform](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml)

**Agent-ready companion for Rook module authors.** Native authoring lives in the launcher: `rl module new`, `rl module check`, `rl module pack`, `rl module verify`. This repo supplies ten agent skills, briefs, checklists, a local friction log and a small `tools/rook` helper that adds those files and delegates hard gates to `rl`.

The optional native `dev` module adds `rl dev run|audit|verify|watch|bench` and `rl dev registry add|remove|check`. `tools/rook dev`, `audit`, `watch`, `bench` and `registry` are thin adapters with no second policy, watch loop or registry writer; `capabilities` and `map` work without `dev`.

Rook is a local-first modular gaming platform: games, account providers and capabilities arrive as startup modules; the base launcher is game-free. Every game module — official and third-party — uses the same authoring and `IModuleConfiguration` API. Official status changes admission, trust and placement only, never API. Placement, grants, signing and trust: [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md).

## Install

```bash
rl --version                 # must speak module contract 5
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
```

Optional `dev` module (needed by `dev`, `audit`, `registry` wrappers): `rl module registry install dev`, or `rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev` then `rl module install /tmp/rook-dev/dev-*.tar.gz`. Set `RL_PROFILE` for an isolated profile. `check`/`package` work without it.
Windows PowerShell (needs Git for Windows): `.\tools\rook.ps1 doctor` and `.\tools\rook.ps1 install-skills --harness claude --scope user`. A tagged devkit release is a deterministic docs/tools archive with `SHA256SUMS`, not a launcher.

## Quickstart

```bash
rl module new Acme.Game --output ~/src
rl module new Acme.Plugin --output ~/src --template extension
rl module check ~/src/Acme.Game --tests --load
rl module pack ~/src/Acme.Game --key ~/.config/rook/publisher.pem
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned
```
`rl module check` is the author gate: manifest, build/tests, entry/dependency ABI, `--load` structural entry metadata (no assembly load/execution). `rl module verify` is the consumer gate: manifest, digest, signature, trust policy, dependencies, optional structural check. `rl module pack` publishes, strips host-owned binaries, writes `provenance.json`, signs canonical v6 when keyed and writes deterministic archive (unsigned byte-reproducible; signed differs only in ECDSA signature bytes).

Devkit wrappers: `./tools/rook new-module Acme.Game --output ~/src` (or `--template extension`), `capabilities --installed`, `grants ~/src/Acme.Game`, `schema --grants --output module-grants.schema.json`, `map content`, `dev ~/src/Acme.Game -- --json commands`, `audit ~/src/Acme.Game`, `verify ~/src/Acme.Game --tests --load`, `package ~/src/Acme.Game --key publisher.pem`, `brief game --name Acme.Game --output ~/src/Acme.Game/GAME-BRIEF.md`. `dev`, `audit`, `watch`, `bench`, `registry add|remove|verify` fail with an install path when `dev` is absent; no fallback policy. `rl dev audit` writes the same scorecard the wrapper prints; `--report FILE` saves it. No Rook source checkout is required (release carries `sdk-feed/`); `--source <rook-checkout>` remains for platform contributors.

## Prerequisites

Current launcher release with module contract 5 (or contract-5 source build for platform work); .NET 11 SDK; Python 3 for devkit helpers (`brief`, `friction` redaction, `install-skills`) and native audit scorecard; Bash 4+ on Linux/macOS or Git for Windows; optional `dev` module for `dev`/`audit`/`registry`; publisher ECDSA P-256 private key only when signing (launcher never needs it). `jq`, GNU tar and `openssl` are not required for authoring.

## What is in the box

| Piece | Purpose |
|---|---|
| `skills/` | Ten agent skills: decision trees, exact contracts, anti-patterns, verification. |
| `tools/rook` | `bootstrap`, `doctor`, `install-skills`, `new-game`/`new-module`, `check`, `dev`, `audit`, `schema`, `compat`, `logs`, `verify`, `package`, `registry`, `watch`, `bench`, `capabilities`, `grants`, `map`, `friction`, `brief`, `version`. Thin adapters over `rl`; `map` reads `docs/CAPABILITY-MAP.md`. |
| `templates/` | Briefs and review/support checklists. |
| `prompts/` | Maintainer persona fixtures. |
| `docs/` | Capability map, platform map, workflow, compatibility, onboarding, friction, release, [agent simulation](docs/AGENT-SIMULATION.md), [external proofs](docs/EXTERNAL.md). |
| `tests/check.sh` | Devkit gate: skills, links, shell syntax, doctor, installer, friction, no-second-policy, scaffold + native audit drift check. |
| `tests/platform.sh` | Source-path smoke: scaffold, tests, load, package, signed registry, install, run. |
| `tests/external.sh` | Package-only external author proof (contract-5 `rl` + `sdk-feed`). See [`docs/EXTERNAL.md`](docs/EXTERNAL.md). |
| `tests/dev-loop.sh` | Optional `dev` inner-loop proof with profile isolation. See [`docs/EXTERNAL.md`](docs/EXTERNAL.md#dev-loop-proof). |

## The ten skills

| Skill | Load it when |
|---|---|
| [`rook-orientation`](skills/rook-orientation/SKILL.md) | Any Rook task starts here: repo map, setup, reuse/friction rules, routing. |
| [`rook-module-design`](skills/rook-module-design/SKILL.md) | Choose data pack, extension, compiled game, asset package or platform change. |
| [`rook-game-integration`](skills/rook-game-integration/SKILL.md) | Add a compiled game: manifest, `IGameStatus`, targets, commands, install/launch, protocol. |
| [`rook-content-mods`](skills/rook-content-mods/SKILL.md) | Loaders, mods, packs, content apply/edit/update, saves, backups, diagnostics, captures. |
| [`rook-accounts-identity`](skills/rook-accounts-identity/SKILL.md) | Account providers, offline identities, session broker, credentials and binding. |
| [`rook-testing-verification`](skills/rook-testing-verification/SKILL.md) | Conformance, `ModuleTestHost`, acceptance, gates, baselines, failure triage. |
| [`rook-packaging-registry`](skills/rook-packaging-registry/SKILL.md) | Manifest signing, provenance, archive layout, child registry, index, trust. |
| [`rook-platform-contrib`](skills/rook-platform-contrib/SKILL.md) | Change Rook itself: host, kernel, contracts, SDK, workspace conductor, ADRs. |
| [`rook-troubleshooting`](skills/rook-troubleshooting/SKILL.md) | Module does not load, command missing, game absent, launch refused, gate red. |
| [`rook-autonomous-delivery`](skills/rook-autonomous-delivery/SKILL.md) | Deliver end to end with no human: orient, seam, scaffold, implement, prove, report. |

`rook-orientation` is the router; capability index: [`docs/CAPABILITY-MAP.md`](docs/CAPABILITY-MAP.md); role experiment: [`docs/AGENT-SIMULATION.md`](docs/AGENT-SIMULATION.md).

## Reuse before adding

Search skills and public contracts for an existing seam; use shared installer, launcher, account store, content store, save/backup, target, UI and diagnostics services. For desktop pages, game workspaces and native views, start with [`desktop-reuse.md`](skills/rook-module-design/references/desktop-reuse.md), the [canonical Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist) and `./tools/rook map desktop`: typed surface/layout first, no `Rook.Desktop.App` dependency, shared Respect controls and operation feedback. If none exists, add a `ROOK-FRICTION.md` entry naming the generalized mechanism:
```bash
./tools/rook friction add "No shared launch probe" --area launch \
  --observed "the module guessed an executable path" --seam "a target-aware launch probe shared by every native game"
```
The file is local and append-only; nothing is uploaded. `friction add` refuses secret-like values and rewrites `$HOME` to `~`. Review before attaching to the [platform friction issue](.github/ISSUE_TEMPLATE/platform_friction.md). Maintainer loop: [`docs/FRICTION.md`](docs/FRICTION.md).

## Installing the skills

`./tools/rook install-skills --harness claude --scope user` (`~/.claude/skills`), `--harness omp --scope user` (`~/.omp/agent/skills`), `--dir /path/to/skills` (any harness), or `--harness codex --scope project --project-dir ~/src/Acme.Game` (`.rook-devkit/skills` + marked `AGENTS.md` block). Installer validates skills, refuses to overwrite a different skill unless `--force`, and rewrites commands to the absolute devkit path. For project installs commit `.claude/skills`, `.omp/skills` or `.rook-devkit/skills` plus `AGENTS.md`.

## Contributing

Read [`CONTRIBUTING.md`](CONTRIBUTING.md). Every claim needs a path, command or observed result; keep `SKILL.md` operational and deep tables in `references/`; `./tests/check.sh` must pass and carries no second audit policy, manifest validator, packager or registry writer. Source path: `ROOK_ROOT=../rook ./tests/platform.sh`; external path: `RL_BINARY=... RL_SDK_FEED=... ./tests/external.sh` ([`docs/EXTERNAL.md`](docs/EXTERNAL.md)); dev loop: [`docs/EXTERNAL.md`](docs/EXTERNAL.md#dev-loop-proof). Update [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md) and the affected skill when a contract moves. Release policy: [`docs/RELEASE.md`](docs/RELEASE.md), [`CHANGELOG.md`](CHANGELOG.md). License: MPL-2.0 ([`LICENSE`](LICENSE)).
