# Rook Devkit

Status: current · Owner: rook-devkit · Read next: [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md), [docs/ONBOARDING.md](docs/ONBOARDING.md)

[![devkit](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml)
[![platform](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml)

**The agent-ready companion for Rook module authors.** Authoring itself is native:
`rl module new`, `rl module check`, `rl module pack` and `rl module verify` live in the launcher.
This repository supplies the skills, briefs, review checklists, friction log and a small
`tools/rook` helper that adds those files and delegates the hard gates to `rl`.

The optional native `dev` module adds `rl dev run`, `rl dev audit`, `rl dev verify`,
`rl dev watch`, `rl dev bench` and `rl dev registry add|remove|check`. `tools/rook dev`, `audit`,
`watch`, `bench` and `registry` are thin adapters over those commands; they contain no second audit
policy, watch loop or registry writer. `tools/rook capabilities` and `map` read the installed command
surface and this repository's capability map, so they work without the `dev` module.

Rook is a local-first gaming platform whose games, account providers and capabilities arrive as
startup modules. The base launcher is deliberately game-free. A module that re-implements install,
launch, accounts, content storage or UI defeats the design; the skills here teach an agent to use
the shared seams instead.

Every game module — official and third-party — uses one authoring and integration model and the
same `IModuleConfiguration` API. Official status changes admission, trust and placement only,
never the API surface. Third-party modules without `sandbox.grants.json` run in-process with the
full API by default; signed grants opt them into guest placement and acceptance.
`sandbox.grants.json` is a signed capability declaration for guest execution, not a
module-selected mode; host consent, admission and placement decide use. Host placement policy
`modules.placement` (`RL_MODULE_PLACEMENT`) selects `official-guest` (default: granted modules ->
guest when available; ungranted and guest-unavailable -> in-process), `official-in-process`
(official add-ons trusted fast path even with grants; third-party modules keep the grant/no-grant
ladder), `in-process` (compatibility escape hatch: guest sandbox disabled for every admitted
module) or `force-guest` (all official and third-party modules must carry signed grants and run
guest; missing grants, missing guest runtime and unsandboxed grants are refused with no in-process
fallback). Protected release members stay in-process and are not grant-eligible; guest placement
is qualified on Linux x86-64 only. An explicit per-module unsandboxed grant
(backend/CLI/API/desktop UI) overrides guest placement for a granted package outside
`in-process`/`force-guest`. Official and third-party packages are accepted with or without grants;
official packages without grants are accepted transitionally in-process only and are not
`force-guest` eligible; new or migrated official games
must ship signed grants and pass guest acceptance, and CI covers both placements. Sunrise, SS14, the
HoYo family (Genshin, Honkai, HSR, ZZZ), RimWorld, Terraria, Minecraft, Hytale and DRG are
guest-migrated. Hytale's `accounts.hytale` and SS14's `accounts.ss14` account providers are
host-trusted package components inside the single `hytale` and `ss14` game packages
(`components.json`), not separate add-ons; account providers remain a non-guest contribution and
those components are skipped under `force-guest`. DRG's required `drg-codec` pak codec is a host-trusted component inside
the single `drg` package (`components.json`) reached through the generic contract lane and
`ExtensionOperationScope`; `force-guest` refuses/skips it, so DRG pak operations fail closed there
while the main guest module still loads. `drg-mint` is an independent optional package
contributing through `drg/integration@2` without modifying DRG source; it is not a component.
Supported guest seams include launch arguments, generic `IExternalHandoff`,
`ISelectedFileAccess`, host-resolved `usage: http`/`launch`/`tool` credential bindings (header
injection or placeholder substitution/censoring, never guest-visible),
`IAccountLaunchWorkflow` account material placeholders with
only explicit non-secret visible facts, forwarded share/server-browser/netplay/attachments, and the
generic bounded-JSON contract extension-point lane; legacy CLR extension points are in-process only
and guest registration rejects them with `guest.legacy-extension-point`. See
[docs/COMPATIBILITY.md](docs/COMPATIBILITY.md).

## Install

Install the current Rook launcher release, then the devkit:

```bash
rl --version                 # must speak module contract 5
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
```

The `dev`, `audit` and `registry` wrappers need the optional native `dev` module. Install it once
when you use those commands:

```bash
rl module registry install dev          # when a configured registry offers dev
# or build and install it from the optional rook-modules checkout:
rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
rl module install /tmp/rook-dev/dev-*.tar.gz
```

If `dev` is installed in an isolated profile, set `RL_PROFILE` to that profile before running the
wrappers. `tools/rook check`, `package` and `verify --tests` do not require it.

Windows PowerShell:

```powershell
rl --version
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
.\tools\rook.ps1 doctor
.\tools\rook.ps1 install-skills --harness claude --scope user
```

The Windows helper requires Git for Windows; it runs the same Bash implementation. WSL users run
`./tools/rook` inside WSL.
A tagged devkit release is a deterministic docs/tools archive with `SHA256SUMS`; it is not a
launcher release.

## Quickstart

```bash
# 1. Create a game or extension with the launcher's own template
rl module new Acme.Game --output ~/src
rl module new Acme.Plugin --output ~/src --template extension

# 2. Build, run the generated tests, inspect the ABI and optionally load it
rl module check ~/src/Acme.Game --tests --load

# 3. Implement the game and its commands, then package it
rl module pack ~/src/Acme.Game --key ~/.config/rook/publisher.pem

# 4. Inspect the resulting package under the publisher key
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned
```

`rl module check` is the authoring gate: manifest, build/test, entry and dependency ABI, and with
`--load` the structural entry metadata check. `rl module verify` is the consumer gate: manifest,
digest, signature, trust policy, dependencies and the same optional structural entry check; neither
command loads the assembly or executes module code. `rl module pack` is static: it publishes,
strips host-owned binaries, writes `provenance.json`, signs the canonical version-6 descriptor when
a key is supplied, and writes an archive with stable ordering and timestamps. An unsigned archive
is byte-reproducible; a signed archive differs only in the randomized ECDSA signature bytes.

The devkit wrappers add only the agent-facing pieces:

```bash
./tools/rook new-module Acme.Game --output ~/src   # game brief
./tools/rook new-module Acme.Plugin --template extension --output ~/src  # module brief
./tools/rook capabilities --installed               # command roots and installed modules
./tools/rook grants ~/src/Acme.Game                 # signed guest capability declaration (rl module grants)
./tools/rook schema --grants --output module-grants.schema.json
./tools/rook map content                            # capability-map headings
./tools/rook dev ~/src/Acme.Game -- --json commands  # rl dev run, isolated root
./tools/rook audit ~/src/Acme.Game                   # rl dev audit scorecard
./tools/rook verify ~/src/Acme.Game --tests --load   # rl dev verify / rl module verify
./tools/rook package ~/src/Acme.Game --key publisher.pem
./tools/rook brief game --name Acme.Game --output ~/src/Acme.Game/GAME-BRIEF.md
```

`tools/rook dev`, `audit`, `watch`, `bench` and `registry add|remove|verify|build` fail with an
install path when the optional `dev` module is absent. They never fall back to a second policy.
`rl dev audit` writes the same machine scorecard the wrapper prints; `--report FILE` saves it.

No Rook source checkout is required. The launcher release carries `sdk-feed/`, and `rl module new`
writes a local `nuget.config` for it. `--source <rook-checkout>` remains available for platform
contributors using local project references; the optional `dev` module can be installed from a
registry or built from the separate `rook-modules` checkout.

## Prerequisites

- The current Rook launcher release with module contract 5, or a contract-5 source build for
  platform work.
- The .NET 10 SDK for building module projects (`rl module check` and `pack` invoke it).
- Python 3 for the devkit helpers (`brief`, `friction` redaction, skill installation) and for
  reading the native audit scorecard.
- Bash 4+ on Linux/macOS, or Git for Windows on Windows.
- The optional native `dev` module for `tools/rook dev`, `audit` and `registry`.
- A publisher ECDSA P-256 private key only when signing. The launcher never needs it.

`jq`, GNU tar and `openssl` are not required for third-party authoring. The child-registry
`build` helper still invokes the official `rook-registry` builder after `rl dev registry check`.

## What is in the box

| Piece | Purpose |
|---|---|
| `skills/` | Ten agent skills with decision trees, exact contract references, anti-patterns and verification. |
| `tools/rook` | `bootstrap`, `doctor`, `install-skills`, `new-game`/`new-module`, `check`, `dev`, `audit`, `schema`, `compat`, `logs`, `verify`, `package`, `registry`, `watch`, `bench`, `capabilities`, `grants`, `map`, `friction`, `brief`, `version`. `dev`, `audit`, `compat`, `logs`, `watch`, `bench` and registry add/remove/check are thin adapters over `rl dev`; `capabilities` reads `rl --json commands`; `grants` delegates to `rl module grants` for declared sandbox grants; `map` reads `docs/CAPABILITY-MAP.md`; `schema` reads the native manifest or grants schema; `check` and `package` delegate to `rl module`; `verify` uses `rl dev verify` with a native fallback. |
| `templates/` | Briefs and review/support checklists to fill before code. |
| `prompts/` | Maintainer persona prompts for testing the guidance. |
| `docs/` | Capability map, platform map, workflow, compatibility, onboarding, friction, release process, [agent simulation protocol](docs/AGENT-SIMULATION.md) and the [external author and dev loop proofs](docs/EXTERNAL.md). |
| `tests/check.sh` | Devkit gate: skills, links, shell syntax, doctor, installer, friction, no-second-policy checks, and a scaffolded module with a native audit drift check. |
| `tests/platform.sh` | Full source-path smoke: scaffold, tests, load, package, signed registry, install and run. Skips native-dev steps with a named reason when the optional module is absent. |
| `tests/external.sh` | External-author proof: with only a contract-5 `rl` and its packaged SDK feed, scaffold a package-only module, restore/test it, then `rl module check` and `pack`. Opt-in; see [`docs/EXTERNAL.md`](docs/EXTERNAL.md). |
| `tests/dev-loop.sh` | Optional dev-module inner loop: install a real `dev` package into a temporary profile, scaffold a package-only module, then prove `rl dev test --install` and `rl dev scenario --install` while the active/default user-modules tree stays untouched. Opt-in; see [`docs/EXTERNAL.md`](docs/EXTERNAL.md#dev-loop-proof). |

## The ten skills

| Skill | Load it when |
|---|---|
| [`rook-orientation`](skills/rook-orientation/SKILL.md) | Any Rook task starts here: repo map, launcher setup, reuse and friction rules, routing. |
| [`rook-module-design`](skills/rook-module-design/SKILL.md) | Deciding whether the work is a data pack, an extension, a compiled game, an asset package or a platform change. |
| [`rook-game-integration`](skills/rook-game-integration/SKILL.md) | Adding a compiled game: manifest, `IGameStatus`, targets, commands, install, launch, protocol. |
| [`rook-content-mods`](skills/rook-content-mods/SKILL.md) | Loaders, mods, packs, content apply/edit/update, saves, backups, diagnostics, captures. |
| [`rook-accounts-identity`](skills/rook-accounts-identity/SKILL.md) | Account providers, offline identities, session broker, credentials and binding. |
| [`rook-testing-verification`](skills/rook-testing-verification/SKILL.md) | Conformance, `ModuleTestHost`, acceptance journeys, gates, baselines and failure triage. |
| [`rook-packaging-registry`](skills/rook-packaging-registry/SKILL.md) | Manifest signing, provenance, archive layout, child registry, index and trust. |
| [`rook-platform-contrib`](skills/rook-platform-contrib/SKILL.md) | Changing Rook itself: host, kernel, contracts, SDK, workspace conductor and ADRs. |
| [`rook-troubleshooting`](skills/rook-troubleshooting/SKILL.md) | A module does not load, a command is missing, a game is absent, a launch is refused or a gate is red. |
| [`rook-autonomous-delivery`](skills/rook-autonomous-delivery/SKILL.md) | Delivering a module end to end with no human: orient, choose a seam from the capability map, scaffold, implement, prove and report. |

`rook-orientation` is the router. The others can be loaded directly when the task is obvious. The
capability-to-seam index is [`docs/CAPABILITY-MAP.md`](docs/CAPABILITY-MAP.md); the role experiment
protocol is [`docs/AGENT-SIMULATION.md`](docs/AGENT-SIMULATION.md).

## Reuse before adding

The first design gate is reuse:

1. Search the skills and the public contracts for an existing seam.
2. Use the shared installer, launcher, account store, content store, save/backup, target, UI and
   diagnostics services.
3. If no seam exists, add a `ROOK-FRICTION.md` entry with the generalized mechanism the platform
   should own. Do not keep a per-game copy silently.

Every scaffold contains `ROOK-FRICTION.md`:

```bash
./tools/rook friction add "No shared launch probe" --area launch \
  --observed "the module guessed an executable path" \
  --seam "a target-aware launch probe shared by every native game"
```

The file is local and append-only; nothing is uploaded. `friction add` refuses values that look
like secrets and rewrites `$HOME` to `~`. Review it before attaching it to the
[platform friction issue](.github/ISSUE_TEMPLATE/platform_friction.md). The maintainer loop is in
[`docs/FRICTION.md`](docs/FRICTION.md).

## Installing the skills

The `SKILL.md` format is shared by Claude Code, omp, Codex and several other harnesses.

```bash
./tools/rook install-skills --harness claude --scope user     # ~/.claude/skills
./tools/rook install-skills --harness omp    --scope user     # ~/.omp/agent/skills
./tools/rook install-skills --dir /path/to/skills             # any harness
./tools/rook install-skills --harness codex --scope project --project-dir ~/src/Acme.Game
```

The installer validates every skill, refuses to overwrite a different skill with the same name
unless `--force` is given, and rewrites commands to the absolute devkit path. For a project-local
install, commit `.claude/skills`, `.omp/skills` or `.rook-devkit/skills` plus `AGENTS.md` so every
agent sees the same rules.

## Working on Rook itself

A platform contributor still needs the source repositories and the owning gate. Read
[`docs/ONBOARDING.md`](docs/ONBOARDING.md) Path C and
[`skills/rook-platform-contrib/SKILL.md`](skills/rook-platform-contrib/SKILL.md) first. The devkit
does not replace `rook/workspace/verify.sh` or the repository gates.

## Contributing to the devkit

Read [`CONTRIBUTING.md`](CONTRIBUTING.md). The short version:

- Every claim about Rook needs a path, a command or an observed result. No invented types.
- `SKILL.md` stays operational; deep tables go in `references/`.
- `./tests/check.sh` must pass. It delegates module gates to `rl`; it carries no second audit
  policy, manifest validator, packager or registry writer. The native audit drift check runs when
  the optional `dev` module is installed and reports a named skip otherwise.
- `ROOK_ROOT=../rook ./tests/platform.sh` proves the source path against a built checkout.
- `RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net10.0/rl RL_SDK_FEED=../rook/artifacts/sdk-feed ./tests/external.sh`
  proves the package-only external author path; scope and exit codes are in
  [`docs/EXTERNAL.md`](docs/EXTERNAL.md).
- `RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net10.0/rl RL_SDK_FEED=../rook/artifacts/sdk-feed RL_DEV_PACKAGE=../rook-modules/registries/dev/packages/dev-0.19.0-pre.tar.gz ./tests/dev-loop.sh`
  proves the optional `dev` inner loop and profile isolation; see
  [`docs/EXTERNAL.md`](docs/EXTERNAL.md#dev-loop-proof).
- Update `docs/COMPATIBILITY.md` and the affected skill in the same change when a contract moves.
- Release policy: [`docs/RELEASE.md`](docs/RELEASE.md), [`CHANGELOG.md`](CHANGELOG.md).

## License

MPL-2.0, matching the Rook launcher and module repositories. See [`LICENSE`](LICENSE).
