---
name: rook-orientation
description: Start here for any Rook task. Identifies the owning repository, establishes the launcher, states reuse and friction rules, and routes to the right development skill.
---

# Rook orientation

Rook is a local-first modular gaming platform. `rl` is the host; games, account providers and capabilities arrive as startup modules; the base artifact is game-free. This skill is the map and router. Load one implementation skill after it, not all of them.

## 1. Establish environment
```bash
./tools/rook doctor
rl --version
# rl <version> (module contract 5; contracts 5.0.0)
```
Module work uses installed launcher release; source checkout is for platform work. A module built for another contract major is refused before its type is constructed (`MODULE_ABI_MISMATCH`); no negotiation. Read [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md). Clean smoke root: `clean=$(mktemp -d); RL_MODULES="$clean" rl status`.

## 2. Find owning repository

| Change | Repository | Path |
|---|---|---|
| Compiled game's install, launch, mods, status, commands | `rook-games` | `games/<id>/` |
| Shared/generic account/store/library provider, family data pack | `rook-modules` | `modules/`, `src/`, `registries/` |
| Game-specific account provider, native codec or privileged helper | game package | `games/<game>/modules/...` + `components.json` |
| Host, kernel, CLI, platform modules, module loader | `rook` | `src/`, `modules/` |
| Desktop shell, shared controls, Desktop SDK | `rook` | `apps/desktop/Rook.Desktop.App`, `Rook.Desktop.Sdk`, `Respect.Avalonia.UI` |
| Module's optional native desktop view | module package (game or extension) | `<module>/Desktop/` + `desktop.json`; never reference `Rook.Desktop.App` |
| ABI, command/kernel/game contracts, vocabulary | `rook-core` | `src/` |
| Signed index, child registries, revocation/feed | `rook-registry` | `registries/`, `index.json` |
| Agent environment and compatibility guidance | `rook-devkit` | `skills/`, `docs/`, `tools/` |

Hard rule: no game name, package, adapter or branch in `rook/`, `rook-core/` or `rook/src/Re.Module.Sdk`. Two games needing the same primitive move it to SDK/shared module first.

## 3. Route the task

| Task | Skill |
|---|---|
| Decide data pack vs extension vs compiled game vs platform change; pick contracts | `rook-module-design` |
| Desktop page, game workspace, shared controls, desktop UX reuse | `rook-module-design` + [`desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md) (canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist)) |
| Add/fix a compiled game | `rook-game-integration` |
| Loaders, mods, content apply/edit/update, saves, backups, diagnostics, captures | `rook-content-mods` |
| Account providers, offline identities, session broker, launch credentials | `rook-accounts-identity` |
| Conformance, host tests, acceptance, gates, baselines | `rook-testing-verification` |
| Sign, package, registry, trust, release | `rook-packaging-registry` |
| Change Rook itself, contracts, workspace conductor | `rook-platform-contrib` |
| Module does not load, command missing, launch refused | `rook-troubleshooting` |
| Deliver end to end with no human answering design questions | `rook-autonomous-delivery` |

Typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore game: stop; answer is a recipe data pack (`rook-module-design` section 1).

## 4. Golden rules
1. **Reuse before build.** Search existing seam before adding a mechanism. Module owns game-specific facts; Rook owns install, launch, accounts, content, saves, updates, diagnostics, status projection, CLI/GUI generation. Missing/awkward? Record in `ROOK-FRICTION.md` and propose generalized mechanism; never copy per-game implementation.
2. **Declarations, not branches.** Declare command groups/commands/payload types/game status/capabilities; CLI/GUI generated. Game never edits `Re.Cli.App` or adds core command.
3. **One game card.** `kind: "game"` contributes exactly one `IGameStatus` via `builder.AddGame(...)`; every optional capability (content, saves, backup, diagnostics, captures, updates, share, netplay, targets) is on that same object; no second registration.
4. **Inspect is local and read-only.** `IGameStatus.InspectAsync` reads durable local state; no network, writes or process start. Used by `rl status`, `rl overview`, GUI.
5. **Consent is typed.** Network `--allow-sources`/`--allow-network`; process `--allow-launch`; destruction `--yes`; downloads `--allow-download`. Declare with `ParamEffect`; handler must still refuse without them.
6. **Effects have an owner.** Use kernel plan/workflow for launcher-managed install/launch; store handoffs say so; module writes/starts itself owns recovery and must not claim kernel covered it.
7. **Secrets stay at process boundary.** Account tokens/credentials go through scoped vault, `AccountSessionLease` or `LaunchDescription.Secrets`; never argv, env literals, facts, JSON, logs, journal.
8. **Placement is host policy after admission.** Signatures/manifests are admission control. All game modules share one authoring/`IModuleConfiguration` API; official status changes admission/trust/placement only. `sandbox.grants.json` is signed capability declaration for guest execution, not mode/authority. Ungranted third-party modules run in-process with full API; signed grants opt into guest placement/acceptance. `modules.placement` (`RL_MODULE_PLACEMENT`) selects `official-guest` (default), `official-in-process`, `in-process` or `force-guest`. Account providers/store integrations/daemon handlers in-process only. Unsandboxed grants override guest placement outside `in-process`/`force-guest`; protected release members stay in-process; guest placement Linux x86-64 only. Never call in-process module sandboxed or claim guest isolation without runtime. Canonical: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md).
9. **Gate is authority.** Green build is not a platform claim. Narrow tests first, owning repo gate once after last edit.
10. **English only.** Docs, comments, test names, commit messages.
11. **Desktop is shared first.** Typed `ModuleSurface` and `GameWorkspaceLayout` before a native `Rook.Desktop.Sdk` view; never reference `Rook.Desktop.App`. Use `Respect.Avalonia.UI` controls/tokens, `IDesktopNavigationStatus` for sidebar status, the shared content manager/operation board and the ordinary one-click launch path; game supplies terms/policies/capabilities, never host branching on game id. Check controls and extract to the shared kit only after two real consumers. Rules: [`desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md).

Friction log: append without asking when a shared seam is missing, awkward or forces duplication: `./tools/rook friction add "Short title" --area install --observed "what happened" --seam "the generalized mechanism Rook should own"`. `ROOK-FRICTION.md` is local/append-only, never uploaded. Remove secrets/personal paths before sharing; repeated workarounds are platform evidence.

## 5. Current contract facts
- `ModuleContract.Version` is `5`; `Re.Module.Contracts`/`Re.Module.Sdk` package line `0.1.0-pre`, assembly `5.0.0.0`.
- Manifest schema 5 exact (1-4 refused, unknown fields rejected), package format 2, signature v6; typed `requires`, `after`/`afterOptional` normalize into same graph. Game manifest: `kind: "game"` + `contributes.games`; loader compares declared ids with `AddGame` exactly.
- Module implements `ILauncherModule.Configure(IModuleConfiguration)`; commands use `[Command]` with typed payloads; ids `re.product/<root>.<path>` and root equals a `ModuleCommandGroup.Name`.
- `rl module new --template game|extension`: game owns one catalog card, extension none; writes schema 5, format 2, `minHostApi` 5, tests, `AGENTS.md`, README; no `sandbox.grants.json` (starts in-process, full API).
- Guest seams: launch `Arguments`; `IExternalHandoff` (declared launchables + one-shot dispatch consent); `ISelectedFileAccess` (exact selected paths, output `ParamEffect.Write`/`Delete`, relative CLI paths resolved against host cwd but daemon-originated relative invocations uncovered); `IAccountLaunchWorkflow` (manifest capability, distinct placeholders, only `Secret: false` visible facts; direct guest broker calls refused); `credentials[]` `http`/`launch`/`tool` host-side injection/censoring, never guest-visible; forwarded share/server-browser(+join)/netplay/attachments; bounded-JSON contract extension-point lane. Legacy CLR extension points in-process only (`guest.legacy-extension-point`). Unsupported guest families: `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads/documents use chunked blob staging under 48 KiB/64 KiB envelopes; secret-looking settings withheld from guests. Details: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md).
- Account/share/game contributions apply only after whole module load succeeds; `Re.Module.Testing` is optional host-test package, not sandbox.
- Desktop: data-only `ModuleSurface` (v1) and `GameWorkspaceLayout` first; optional native views reference `Rook.Desktop.Sdk` + `Respect.Avalonia.UI` only (never `Rook.Desktop.App`); shared controls `PageHeader`/`PageToolbar`/`PageTab`/`DetailCard`/`ActionRow` and `SelectionMarker`; sidebar status `IDesktopNavigationStatus` (`Badge`, `IsBusy`); canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).

## 6. Shortest useful verification
`rl module check <module> --tests` (manifest/build/tests/ABI), `--tests --load` (structural entry check), `rl module pack <module>` (package gate), `<owning repo>/gate.sh` (once after last edit at join). For a game also confirm journey: `rl status` lists it, next command pasteable, `rl <game> --help` names commands, `--json` returns same facts.

## Next
New work: `rook-module-design`. Desktop UI: [`desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md). Existing game: `rook-game-integration`. Unknown failure: `rook-troubleshooting`. Platform internals: `rook-platform-contrib`. No human: `rook-autonomous-delivery`. Capability index: [`../../docs/CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md). References: `docs/PLATFORM-MAP.md`, `docs/COMPATIBILITY.md`, `docs/WORKFLOW.md`.
