# Module development workflow

Status: current · Owner: rook-devkit · Read next: [ONBOARDING.md](ONBOARDING.md), [COMPATIBILITY.md](COMPATIBILITY.md)

Loop from "I have an idea" to "a signed module a user can install" and back to support.

## Phase 0 - Orient
Run `rl --version`, `./tools/rook doctor`, `./tools/rook version` (Windows `.\tools\rook.ps1 doctor`). Read `docs/PLATFORM-MAP.md`, [`CAPABILITY-MAP.md`](CAPABILITY-MAP.md) for exact seam per capability, and `./tools/rook capabilities` for what this host declares. **Output:** one sentence naming owning repository and layer (game, module, host, kernel, contract, docs).

## Phase 1 - Decide integration level
**Skill:** `rook-module-design`. Stop at first match: (1) typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore -> **recipe data pack** in `rook-modules`, not compiled; (2) launcher-managed install, native process, custom protocol, store handoff, or loader the pack runtime cannot express -> **compiled game** in `rook-games/games/<id>`; (3) account/store/library provider or shared capability -> **extension module** in `rook-modules`; (4) theme/locale -> **asset package** (`kind: "assets"`); (5) behavior for every game -> **platform change** in `rook`/`rook-core`.
**Output:** filled `templates/module-brief.md` or `templates/game-brief.md`. **Exit evidence:** brief names archetype, reused seams, contributions, targets, effects, secrets, refusal codes, tests; missing shared seam gets `ROOK-FRICTION.md` entry.

## Phase 2 - Design the seam
**Skill:** chosen integration skill. Pick archetype from `skills/rook-game-integration/references/archetypes.md`; implement only provable capabilities; map every effect to a seam (kernel plan, launch workflow, content apply, save snapshot, backup, daemon operation); map secrets to `LaunchDescription.Secrets` or account lease, never arguments/env/facts/JSON; name refusal codes + `Next`; name tests for consent refusal, recovery, happy path. **Output:** design with file layout, ids, contributions, test plan. For desktop pages, game workspaces, target add or native views, also read [`desktop-reuse.md`](../skills/rook-module-design/references/desktop-reuse.md) and the canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist): typed `ModuleSurface`/`GameWorkspaceLayout` first, `Rook.Desktop.Sdk` only for specialized interaction, no `Rook.Desktop.App` dependency.

## Phase 3 - Scaffold
```bash
rl module new Acme.Game --output ~/src
rl module new Acme.Plugin --output ~/src --template extension
./tools/rook new-module Acme.Game --output ~/src   # adds filled brief + friction log
./tools/rook new-module Acme.Plugin --template extension --output ~/src
```
`--template game` adds a catalog card; extension contributes commands/shared providers without one. **Exit evidence:** `rl module check ~/src/Acme.Game --tests` passes.

## Phase 4 - Implement
**Skills:** `rook-game-integration`, then `rook-content-mods` and `rook-accounts-identity`. Order: (1) identity/manifest (module id, group, assembly, entry, catalog id, ordering); (2) `ILauncherModule.Configure(IModuleConfiguration)` resolves only used services via `builder.Services`, adds plugins, game, probes, daemon handlers, account/share/netplay/browser contributions; (3) `IGameStatus.InspectAsync`: local read-only state, ordered steps, install evidence, capabilities, targets, selected identity, typed next command; (4) domain/ecosystem: subject kinds, storage boundary, plan, launch description and start; (5) product commands `[Command]`, `ProductCommand`, typed results, fetch page, consent flags; (6) optional capabilities (content, saves, backup, diagnostics, captures, updates, verify, versions, share, netplay, server browser) each refusing correctly when unsupported; (7) doctor probes/daemon operations for background work; (8) grants/guest placement opt-in: signed `sandbox.grants.json` beside `module.json` with nouns only (`state`, `cache`, `roots`, `origins`, `credentials`, `launchables`, `endpoints`, `exports`), no wildcards, credential origins declared in same file; run `tools/rook grants <dir>`. Guest seams/placement policy: [`COMPATIBILITY.md`](COMPATIBILITY.md); use generic seams (`IExternalHandoff`, `ISelectedFileAccess`, launch `Arguments`, `IAccountLaunchWorkflow` with manifest-declared capabilities, host-resolved `usage: http`/`launch`/`tool` grants, supported contributions, contract extension points). Legacy CLR extension points in-process only (`guest.legacy-extension-point`); account providers/store integrations/daemon handlers unsupported guest families.
**Exit evidence:** builds with warnings as errors; conformance and first host test pass; every refusal returns typed code + `Next`.

## Phase 5 - Prove behavior

| Rung | Command | Proves |
|---|---|---|
| Source gate | `rl module check <dir> --tests` | Manifest, build, tests, entry/dependency ABI |
| Load probe | `rl module check <dir> --tests --load` | Structural entry metadata; no assembly load/module execution |
| Acceptance | module tests with temp root, fake HTTP/process | Install, launch, content, save, refusal, recovery |
| Guest acceptance | module guest-runtime registration/acceptance in CI (Linux x86-64) | Same code in guest; both placements for grants-bearing official games |
| Package gate | `rl dev audit <dir>` or `tools/rook audit <dir>` | Source policy, check, pack, verify, native registry gate in scorecard |
| Repository | owning repo gate (`rook/gate.sh`, `rook-games/gate.sh`, ...) | Whole repository contract |

Every rung passes after last edit; skipped rung names why. Green unit test is not live install/launch.

## Phase 6 - Package and publish
```bash
rl module check ~/src/Acme.Game --tests --load
tools/rook dev ~/src/Acme.Game -- --json commands
tools/rook audit ~/src/Acme.Game
rl module pack ~/src/Acme.Game --key publisher.pem
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned
rl dev registry check ~/registry --trust-key publisher-public.pem
```
`tools/rook dev` delegates to `rl dev run` (packs exact archive, stages beside bundled modules in isolated root, runs nested launcher); `tools/rook audit` delegates to `rl dev audit` and prints native checks/hard/warnings (`--report FILE` keeps JSON scorecard). Both need optional `dev` (`rl module registry install dev` or package from `rook-modules`); absence fails with install path, no fallback. Pack strips host-owned assemblies, writes `provenance.json`, signs v6 when keyed, writes deterministic archive. Registry check reads exact archive bytes, manifest, ABI, provenance, signature before builder signs child document. Hosting/publication follows `rook-packaging-registry`; official builder stays in `rook-registry`. **Exit evidence:** pinned verification passes; clean `RL_MODULES` root installs/lists module.

## Phase 7 - Support and feed platform
**Skill:** `rook-troubleshooting`. Reproduce with `--json`, `rl doctor`, `rl module list --health`, narrow test. Classify author error, platform defect, docs gap, environment skew. Platform made correct path harder -> add friction; guidance wrong -> fix skill + run persona simulation ([`AGENT-SIMULATION.md`](AGENT-SIMULATION.md)). **Exit evidence:** original failing command succeeds, or report names defect, evidence, workaround, removal condition.

## Prove external path and pre-flight
`RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed ./tests/external.sh` exercises whole loop without source checkout (scaffold from feed, package-only refs, restore/test with isolated cache, `rl module check --tests`, `rl module pack`); green prints `EXTERNAL GREEN`; scope/exit codes/exclusions in [`EXTERNAL.md`](EXTERNAL.md); source path `tests/platform.sh`.
```bash
./tools/rook schema --output module.schema.json
./tools/rook schema --grants
./tools/rook grants ~/src/Acme.Game
./tools/rook compat ~/src/Acme.Game
./tools/rook logs --profile /tmp/rook-dev
```
`schema` emits exact manifest JSON Schema from launcher (`--grants` emits grants schema). `grants` delegates to `rl module grants` and displays declared noun grants; not self-granted authority/placement selector. `compat` checks source/archive against running host contract, schema, `minHostApi`, execution mode, platform without loading. `logs` reads profile daemon log or lists child process logs; missing log normal.

## Parallel work and why the loop works
Multi-repo product: parallel agents get disjoint files; one integration owner per repo reconciles. Never run `dotnet build`/`dotnet test` in parallel in one tree (shared `obj/`/`bin/`, MSBuild reuse untrustworthy); run owning gate once at join.
`doctor` turns environment confusion into one line + fix; decision tree prevents compiled modules for data-pack games; `rl module new --template game|extension` restores bundled SDK feed; brief forces design before code; skills name exact seams; `check`/`pack`/`verify` make "it works" a command; troubleshooting turns failure into fix or recorded platform gap.
