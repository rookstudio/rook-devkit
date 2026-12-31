# Onboarding

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [COMPATIBILITY.md](COMPATIBILITY.md)

## Path A - Play
Install current Rook launcher release and follow `rook/docs/install.md`. Rook is pre-release; launcher, support matrix and release notes are authority for host status. This devkit starts when adding or changing module behavior.

## Path B - Add a module
No Rook source checkout required; need launcher release, .NET 11 SDK, Python 3 for devkit helpers.

### 1. Install launcher and devkit
```bash
rl --version                 # module contract 5
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
```
Optional native `dev` module powers `tools/rook dev`, `audit`, `registry`: `rl module registry install dev`, or from `rook-modules` `rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev` then `rl module install /tmp/rook-dev/dev-*.tar.gz`. Set `RL_PROFILE=<dir>` when `dev` is only in an isolated profile; wrappers name install path and exit non-zero when absent. Harnesses: `--harness omp`; project-local codex `--harness codex --scope project --project-dir ~/src/Acme.Game` installs `.rook-devkit/skills` + marked `AGENTS.md` block; Claude project `.claude/skills`; omp project `.omp/skills`.

### 2. Create module
`rl module new Acme.Game --output ~/src`; `rl module new Acme.Plugin --output ~/src --template extension`. Launcher writes project, schema-5 manifest, generated conformance tests, `AGENTS.md`, README, local `nuget.config` pointing at release `sdk-feed/`. Ships without `sandbox.grants.json`: ungranted modules run in-process with full `IModuleConfiguration` API. `--template game` owns one catalog card; extension contributes commands/shared providers without one. Placement/grants/guest rules: [`COMPATIBILITY.md`](COMPATIBILITY.md). Devkit wrapper adds filled brief + friction log: `./tools/rook new-module Acme.Game --output ~/src` / `./tools/rook new-module Acme.Plugin --template extension --output ~/src`.

### 3. Check before writing
`rl module check ~/src/Acme.Game --tests` reads manifest with host reader, builds/tests, checks entry/dependency ABI, reports next action. `--load` adds structural entry metadata check (no assembly load/module execution); behavior still needs tests/`ModuleTestHost`.

### 4. Read in order
1. `skills/rook-orientation/SKILL.md` (map/rules). 2. `skills/rook-module-design/SKILL.md` (data pack, extension, compiled game, platform change; desktop reuse in [`references/desktop-reuse.md`](../skills/rook-module-design/references/desktop-reuse.md)). 3. `skills/rook-game-integration/SKILL.md` (game). 4. `rook-content-mods`, `rook-accounts-identity` as needed. 5. `skills/rook-testing-verification/SKILL.md` (prove). 6. `skills/rook-packaging-registry/SKILL.md` (package/publish). 7. `skills/rook-autonomous-delivery/SKILL.md` (no-human loop). Load one at a time; follow its "next" pointer.

Before any desktop page, game workspace or native view, read the [desktop reuse rules](../skills/rook-module-design/references/desktop-reuse.md), check `./tools/rook map desktop`, and answer the canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).

### 5. Package and verify
```bash
rl module pack ~/src/Acme.Game --key publisher.pem
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned
tools/rook audit ~/src/Acme.Game   # with optional dev: policy/check/pack/verify/registry
```
`pack` publishes, strips host-owned assemblies, writes `provenance.json`, signs v6 when keyed, writes deterministic archive. `verify` trust-only by default; `--load` adds structural entry check without loading/executing. Registry install is consumer path. `tools/rook verify` delegates to `rl dev verify`, or `rl module verify` with `--tests`/`--trust-mode`.
Windows: install Git for Windows, then `.\tools\rook.ps1 doctor`, `rl module new Acme.Game --output C:\src`, `rl module check C:\src\Acme.Game --tests --load`; `tools\rook.cmd` works from `cmd.exe`; native PowerShell without Git Bash unsupported.

## Path C - Change Rook itself
Platform contributors need source repos, workspace conductor, owning gate: `~/Projects/rookstudio/ws/{rook,rook-core,rook-games,rook-modules,rook-registry}`. Read `skills/rook-platform-contrib/SKILL.md` before touching a contract; from `rook/` run `./gate.sh` and `./workspace/verify.sh`. Source work is only reason to clone full layout.

## Common failures

| Symptom | Cause | Fix |
|---|---|---|
| `NU1102`/`NU1603` SDK package | generated `nuget.config` points at missing/stale `sdk-feed/` | install launcher release owning SDK or pass `--sdk-feed <dir>` when scaffolding |
| `No module-contract rl found` | no launcher on `PATH` | install current release or pass `--rl /path/to/rl` |
| `optional native 'dev' module is not available` | `dev` not in active profile | `rl module registry install dev` or build/install dev package; set `RL_PROFILE` if isolated |
| `MODULE_ABI_MISMATCH` | built for another contract major | rebuild against SDK package launcher ships |
| `game.no-presence` | `kind: "game"` without `AddGame` | add game status or change manifest kind |
| command runs but `rl status` empty | no `IGameStatus` or status throws | check `rl module list --health` |
| tests pass but game does not launch | no approved `LaunchDescription` or re-plan in `StartAsync` | follow `rook-game-integration` launch |
| `content.consent-required` | apply without `Confirmed` | pass typed consent; refuse before effect otherwise |
| `package` cannot sign | no key/wrong key type | supply ECDSA P-256 private key; never commit it |
| `verify` bad signature | package changed after signing | re-run `rl module pack --from-publish <dir> --key` |

## What "done" means
`rl status` shows pasteable next command reaching a launched game; `rl <game> --help` lists commands and `--json` returns same facts; crash leaves typed recovery outcome; removing module removes its commands/ecosystem; package verifies under claimed trust mode.
