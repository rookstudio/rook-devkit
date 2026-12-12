# Rook Devkit

[![devkit](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/ci.yml)
[![platform](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml/badge.svg)](https://github.com/rookstudio/rook-devkit/actions/workflows/platform.yml)

**The agent-ready development environment for Rook.** Skills, guardrails, a doctor, a scaffolder,
a verifier and task briefs that make an AI agent (or a human) build a Rook module the way the
platform was designed: declarations, contracts, consent, tests and a package - not a second
launcher inside the module.

Rook is a local-first gaming platform whose games, account providers and capabilities arrive as
startup modules. The base artifact is deliberately game-free. That design only pays off when
module authors use the shared seams; an agent that has never seen the platform will otherwise
re-implement installation, launching, accounts, content storage and UI. This repository exists to
prevent that.

> Rook is in active development and has **no supported public release**. The `1.0.0` artifact was
> withdrawn as a premature snapshot. The source host contract is `3`
> (`ModuleContract.Version`), the source SDK line is `0.1.0-pre`, and every current module targets a
> source checkout. Read [`docs/COMPATIBILITY.md`](docs/COMPATIBILITY.md) before promising stability.

## Install

```bash
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
```

On Windows PowerShell use `.\tools\rook.ps1 doctor`; `tools\rook.cmd` works from `cmd.exe`. Both
require Git for Windows, because Git Bash is the single implementation. WSL users run the Bash
command inside WSL. The devkit is tested on Linux and on the Windows Git Bash path; the Rook
launcher itself remains experimental on Windows.

A tagged devkit release is a deterministic **docs/tools** archive on the
[releases page](https://github.com/rookstudio/rook-devkit/releases) with `SHA256SUMS`; it is not a
Rook launcher release. Extract it, keep the directory where the installed skills can reach it, and
run `doctor`. The docs and tools are versioned together; do not mix a release archive with skills
installed from another clone.

## Quickstart

```bash
# 1. Check the machine and source line
./tools/rook doctor

# 2. Install the skills into your agent harness (Claude Code, omp, project-local, ...)
./tools/rook install-skills --harness claude --scope user
# or: ./tools/rook bootstrap --harness claude --scope user

# 3. Scaffold against the source checkout (no public release exists)
./tools/rook new-game Acme.Game --source /path/to/rookstudio/ws/rook --output ~/src

# 4. Verify the scaffold, its tests and its loadable entry
./tools/rook verify ~/src/Acme.Game --tests --load
# signed package: add --trust-key /path/to/publisher.pem --trust-mode pinned

# 5. Package and build a child registry
./tools/rook package ~/src/Acme.Game --rook /path/to/rookstudio/ws/rook
./tools/rook registry init ~/registry --name "Acme modules"
./tools/rook registry add ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --registry ~/registry --display-name Acme --summary "Acme game integration"
./tools/rook registry build ~/registry --rook-registry /path/to/rook-registry --name "Acme modules"
```

Then open the task brief generated inside the project (`Acme.Game/GAME-BRIEF.md`) and follow
[`docs/WORKFLOW.md`](docs/WORKFLOW.md).

The scaffolder always uses a source checkout. If a sibling `rook/` exists it is auto-detected;
otherwise pass `--source` or set `ROOK_ROOT`. `--release` is intentionally refused: there is no
supported release to target. Setup and the required checkout layout are in
[`docs/ONBOARDING.md`](docs/ONBOARDING.md).

Every generated project contains `ROOK-FRICTION.md`. When a shared seam is missing, awkward or
forces a duplicate, append an entry with `./tools/rook friction add`. The file is local and
append-only; nothing is uploaded.

### Prerequisites

- Bash 4+ (Git Bash on Windows), coreutils, `git`, Python 3 (`python3`, `python` or `py`), and
  the .NET 10 SDK.
- `jq` is needed only for `tools/rook package`, because the official provenance script uses it;
  `curl` only enables the NuGet probe; `openssl` only for signing.
- The Windows wrapper requires Git for Windows. Native PowerShell without Git Bash is not a
  supported toolchain.
- A Rook checkout, a sibling `rook-core`, a `Respect.CommandLine` checkout two levels above `rook`,
  and a built `rook/artifacts/rl-publish/rl` (contract 3). The scaffolder refuses a source request
  without a matching built binary.
- Packaging needs the Rook checkout; child-registry builds need `rook-registry`.
- The full launcher gate also needs Rust/`cargo` and `protoc`; the devkit does not.

## What is in the box

| Piece | Purpose |
|---|---|
| `skills/` | Nine agent skills with decision trees, exact contract references, anti-patterns and verification. Progressive disclosure: short `SKILL.md` plus `references/` for deep tables. |
| `tools/rook` | `bootstrap`, `doctor`, `install-skills`, `new-game`, `verify`, `package`, `registry`, `friction`, `brief`, `version`. Bash 4+ plus Python 3; `tools/rook.ps1` and `tools/rook.cmd` on Windows; `--json` where a machine reads it. |
| `templates/` | Task briefs a human or agent fills before writing code; module review and support checklists. |
| `prompts/` | Persona prompts used to test the devkit itself (passerby, agentic power user, traditional developer, maintainer). |
| `docs/` | Platform map, workflow, compatibility matrix, onboarding, upstream findings, simulation report and release/support process. |
| `simulations/` | Dated reports from running the personas against the skills. |
| `tests/platform.sh` | Builds a real checkout and proves scaffold → tests → `--load` → signed package → install → run. |

## The nine skills

| Skill | Load it when |
|---|---|
| [`rook-orientation`](skills/rook-orientation/SKILL.md) | Any Rook task starts here: repo map, source-only setup, reuse and friction rules, routing. |
| [`rook-module-design`](skills/rook-module-design/SKILL.md) | Deciding whether the work is a data pack, an extension, a compiled game, an asset package or a platform change, and which contracts to implement. |
| [`rook-game-integration`](skills/rook-game-integration/SKILL.md) | Adding or fixing a compiled game: manifest, `IGameStatus`, targets, commands, install, launch, protocol. |
| [`rook-content-mods`](skills/rook-content-mods/SKILL.md) | Loaders, mods, packs, content apply/edit/update, saves, backups, diagnostics, captures. |
| [`rook-accounts-identity`](skills/rook-accounts-identity/SKILL.md) | Account providers, offline identities, session broker, launch credentials and binding. |
| [`rook-testing-verification`](skills/rook-testing-verification/SKILL.md) | Conformance, `ModuleTestHost`, acceptance journeys, gates, baselines and test failure triage. |
| [`rook-packaging-registry`](skills/rook-packaging-registry/SKILL.md) | Manifest signing, provenance strip, archive layout, child registry, index, trust and release. |
| [`rook-platform-contrib`](skills/rook-platform-contrib/SKILL.md) | Changing Rook itself: host, kernel, contracts, SDK, workspace conductor, contract locks and ADRs. |
| [`rook-troubleshooting`](skills/rook-troubleshooting/SKILL.md) | A module does not load, a command is missing, a game is absent from `rl status`, a launch or install is refused, a gate is red. |

`rook-orientation` is the router. The others can be loaded directly when the task is obvious.
Each skill includes the verification and the next skill; the exact proof is the command you run,
not the prose.

The adoption funnel, the signals worth watching and the community path are in
[`docs/ADOPTION.md`](docs/ADOPTION.md).

## Why agents need this

- **The platform is deep, and the wrong layer is attractive.** Writing a second installer is easy;
  using `IReconcilable`, `LaunchWorkflow`, `ContentApply` and `GameTarget` is the correct path.
- **Shape checks are cheap; behavior claims are expensive.** `ModuleConformance` proves ids and
  routes, not consent, recovery or a real launch. The testing skill draws that line explicitly.
- **There is no supported release.** A local `rl 1.0.0` artifact may still exist, but it speaks
  contract 2 and was withdrawn. A module built for it is refused by the contract-3 source host
  before load. `doctor` flags the legacy artifact; the compatibility doc explains it.
- **The platform is pre-1.0.** Skills encode current facts with paths, not folklore. When a
  contract moves, the reference files are the single place to update.

## Guardrails encoded in the skills

- The base launcher and `rook-core` stay game-free. A game name belongs in `rook-games/games/<id>`
  or a recipe pack, never in shared code.
- A module declares; it does not hardcode a CLI or GUI page. Command groups and payload types are
  the surface.
- Consent is typed: `--yes`, `--allow-launch`, `--allow-network`, `--allow-write`,
  `--allow-sources`. `ParamEffect` is presentation, not enforcement.
- A game's `IGameStatus.InspectAsync` is local, read-only and cheap. No network, no writes, no
  process start.
- Every irreversible effect is journalled through the kernel or explicitly owned by the module with
  its own recovery. "Trusted code" is not "no boundary".
- Secrets never enter product state, arguments, facts, JSON, logs or the journal.
- Tests are the evidence: conformance, host journey, acceptance, then the repository gate. A green
  build is not a green platform claim.

## One supported line

| Line | Host | SDK | Use it for |
|---|---|---|---|
| Source (supported) | A build from a checkout (`rook/artifacts/rl-publish/rl`) | `0.1.0-pre`, contract 3, project references or the local `artifacts/sdk-feed` | Every current module. |
| `1.0.0` (withdrawn) | A local installed `rl 1.0.0` may still exist | NuGet `1.0.0`/`1.1.0`/`2.0.0`, contract 2 | Do not target it. It was an early snapshot, not a supported release. |

`./tools/rook doctor` flags a local legacy `rl` and installed contract-2 modules. The source loader
refuses an old ABI before snapshotting, so a mixed root is fast but noisy; use a clean `RL_MODULES`
for quiet source work. Contract 2 and contract 3 are not interchangeable.

## Development workflow

1. **Orient** - `rook-orientation`, `tools/rook doctor`, read the brief.
2. **Decide** - `rook-module-design`; choose data pack vs compiled module vs extension.
3. **Design** - fill `templates/module-brief.md`; list contributions, targets, effects, refusals,
   secrets and tests.
4. **Scaffold** - `tools/rook new-game` (or `rl module new` directly).
5. **Implement** - `rook-game-integration`, then `rook-content-mods` and
   `rook-accounts-identity` as needed.
6. **Prove** - `rook-testing-verification`: conformance, host journey, acceptance, `verify`.
7. **Ship** - `rook-packaging-registry`: sign, package, registry, install under pinned trust.
8. **Support** - `rook-troubleshooting`; record a friction entry when the platform made the work
   harder than it should be.

[`docs/WORKFLOW.md`](docs/WORKFLOW.md) expands this into a complete loop with commands and exit
criteria for each step.

## Friction, not telemetry

Every scaffold contains `ROOK-FRICTION.md`. When a shared seam is missing or forces a per-game
copy, the agent appends an entry with `./tools/rook friction add` instead of silently keeping the
workaround:

```bash
./tools/rook friction add "No shared launch probe" --area launch   --observed "the module guessed an executable path"   --seam "a target-aware launch probe shared by every native game"
```

The file is local and append-only; nothing is uploaded. `friction add` refuses values that look
like secrets and rewrites `$HOME` to `~`. Review the file before attaching it to the
[platform friction issue](.github/ISSUE_TEMPLATE/platform_friction.md). The maintainer loop is in
[`docs/FRICTION.md`](docs/FRICTION.md).

## Installing the skills

The `SKILL.md` format is shared by Claude Code, omp and several other harnesses: a directory per
skill with YAML frontmatter (`name`, `description`) and optional `references/` files.

```bash
./tools/rook install-skills --harness claude --scope user     # ~/.claude/skills
./tools/rook install-skills --harness omp    --scope user     # ~/.omp/agent/skills
./tools/rook install-skills --dir /path/to/skills             # any harness
./tools/rook install-skills --harness codex --scope project --project-dir ~/src/Acme.Game
```

The installer validates every skill, refuses to overwrite a different skill with the same name
unless `--force` is given, rewrites the installed commands to the absolute devkit clone path, and
writes an `AGENTS.md` snippet for harnesses that consume repository instructions rather than
skills. For a project-local install, commit `.claude/skills/` (Claude), `.omp/skills` (omp) or
`.rook-devkit/skills` plus `AGENTS.md` (codex) so every agent that opens the repository sees the
same rules. Keep the devkit clone where the installed skills point, or reinstall after moving it.

## Upstream findings

Building this devkit surfaced seven findings. The 1.0.0 release was withdrawn, so the devkit now
targets only the source checkout; the remaining items are source/package conditions. Evidence and
current status: [`docs/UPSTREAM-FINDINGS.md`](docs/UPSTREAM-FINDINGS.md).

1. The contract-3 SDK packages (`0.1.0-pre`) are not on nuget.org. A source CLI detects its
   checkout and uses project references, so an in-workspace scaffold works without flags; every
   author currently needs a checkout, and an external package consumer needs the local
   `artifacts/sdk-feed`. **Open until a new SDK release.**
2. A contract-2 installed module set used to stall a contract-3 build for 40 s to minutes. The
   loader now refuses the entry PE reference before snapshotting; the same root answers in 481 ms.
   **Fixed.**
3. The source `rl module new` emitted schema 1, a `game` command root and no host test. It now emits
   schema 3 with `contributes.games`, the module id as its root and an inferred test host.
   **Fixed.**
4. Release `1.0.0` was withdrawn as a premature development snapshot; it must not be treated as a
   supported line. **Removed from GitHub;** `doctor`, the skills and the compatibility table now
   point only at the source checkout.
5. Absolute `--contracts-project` references were reported broken. They build from a temp
   directory; the original finding was wrong. **Retracted.**
6. `rl module verify` does not load the assembly by default. `--load` now stages the package in a
   temporary root and runs the production loader; the default stays trust-only and prints the
   install probe. **Fixed with an explicit opt-in.**
7. The game guide's manifest was schema 1 while shipping games use schema 3. The guide and the CLI
   contract note are corrected; the sample/logo wording remains a content gap. **Partly fixed.**

## Persona simulations

The skills were tested by four simulated developers, not only written: a passerby who wants a
working module in 15 minutes, an agentic power user, a traditional senior C# developer and a
maintainer reviewing a module for contract misuse. Their blockers, the fixes applied and the
remaining gaps are in [`docs/SIMULATION-REPORT.md`](docs/SIMULATION-REPORT.md). The prompts are in
[`prompts/`](prompts/) so the run can be repeated after the platform changes.

## Contributing to the devkit

Read [`CONTRIBUTING.md`](CONTRIBUTING.md). The short version:

- Every claim about Rook needs a path, a command or an observed result. No invented types.
- `SKILL.md` stays operational; deep tables go in `references/`.
- `./tests/check.sh` must pass: frontmatter, link resolution, shell syntax, doctor smoke, installer
  smoke and a source-mode scaffold build.
- `ROOK_ROOT=../rook ./tests/platform.sh` proves the public path against a built checkout. The
  nightly `platform` workflow runs it against `rook` `main`.
- Update `docs/COMPATIBILITY.md` and the affected skill in the same change when a contract moves.
- Release and support policy: [`docs/RELEASE.md`](docs/RELEASE.md), [`CHANGELOG.md`](CHANGELOG.md).

## License

MPL-2.0, matching the Rook launcher and module repositories. See [`LICENSE`](LICENSE).
