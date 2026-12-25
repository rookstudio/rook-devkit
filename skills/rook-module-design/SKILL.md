---
name: rook-module-design
description: Design a Rook module before writing code. Chooses data pack vs extension vs compiled game vs platform change, maps requirements to existing contracts, and rejects reinvented installers, launchers, account stores, content databases and UI.
---

# Designing a Rook module

Use before creating a project. Rook owns installation, launch supervision, accounts, content deployment, saves, sharing, netplay, status projection, CLI generation and daemon. Module supplies game-specific facts/decisions to those seams.

## 0. Reuse gate
(1) Does platform already expose this (`IGameStatus`, `IContentApply`, `ISaveGame`, `IBackupGame`, `IShareGame`, `INetplayGame`, `IServerBrowser`, `IAccountProvider`, `AddDaemonHandler`, command declarations, kernel plans, `ModuleSurface`/`GameWorkspaceLayout`, `Respect.Avalonia.UI`)? (2) Does shared module/`Re.GameKit` generalize it? (3) Is difference game-specific data or missing seam? (4) If missing, can it be added once to `rook`/`rook-core` for every game? A per-game copy is last resort. Record gap without asking: `./tools/rook friction add "No shared <behavior> seam" --area <area> --observed "..." --workaround "..." --seam "the general mechanism that should exist"`. `ROOK-FRICTION.md` stays local; repeated entries guide seam generalization.

## 1. Choose integration level
Stop at first yes:

| Question | Level | Where |
|---|---|---|
| Steam + BepInEx 5/6 + Thunderstore, or recursive MelonLoader + Thunderstore, standard executable/data folder and closed loader archive? | **Recipe data pack** | `rook-modules/modules/Re.Module.Recipes/packs/` or curated entry |
| Needs launcher-managed install, native process, custom protocol, store handoff with Rook-owned files, or loader pack runtime cannot express? | **Compiled game** | `rook-games/games/<id>/` |
| Game-agnostic account/store/library provider, shared capability or background service? | **Extension module** | `rook-modules/modules/` or third-party repo |
| Game-specific privileged helper (account provider, native codec) for one game? | **Host-trusted package component** | game package `modules/<...>/components.json` |
| Theme/locale with no code? | **Asset package** | `kind: "assets"` registry entry |
| Every game needs it? | **Platform change** | `rook` or `rook-core` |

Scaffold compiled shapes with `rl module new <Name> --template game|extension`; data packs/assets follow registry format. Do not create compiled corner for game recipe family can install; never edit generated packs (use reviewed override when generator cannot express it). `rl recipe catalog` lists Thunderstore games/reasons.
A pack and compiled module must not both claim `eco:<id>`: registry keeps first card and silently hides second. Need typed commands while pack owns install/content? Either extend shared pack runtime (platform change) or replace pack (remove/exclude it). A compiled shell renaming `rl recipe` commands is not a reason to duplicate card. Pack cannot add code/argv/env/hosts/paths/install rules; needing any means compiled module.

## 2. Platform ownership inventory

| Capability | Owner | Do not build |
|---|---|---|
| Effect planning/journal/recovery/content store/realms/process supervision | `Re.Kernel` | Private plan/journal/downloader |
| Supervised launch/consent/playtime/detached sessions | `LaunchWorkflow` + `ILaunchable` | `Process.Start` in handler |
| Account records/broker/vault/bindings/offline identity | `Re.Accounts` | Token file/provider switch in game |
| Content list/plan/apply/edit/update/deployment/archive/FOMOD | `IContentGame`/`IContentApply`/`IContentEdit`/`IContentUpdate`, `Re.GameKit` | Second mod manager |
| Save snapshots/restore confinement/`platform/save-snapshot` | `ISaveGame` + `SaveSnapshotWorkflow` | Module-owned snapshot format |
| Backup archive/manifest/digest/remote re-fetch | `IBackupGame` | Copying into module cache |
| Sharing codec/revisions/custody/feeds/rollback | `IShareGame` + `Re.Sharing` | Custom `SHARE` code |
| Netplay tunnel/invite/admission/reconnect | `INetplayGame` + provider | Module TCP proxy |
| Servers / library cards/play stats/routing | `IServerBrowser` + registry / `IGameStatusRegistry` + library modules | Static list / second library store |
| Updates/verify/versions | `IGameUpdate`, `IGameVerify`, `IGameVersions`, `IContentUpdate` | Private updater |
| Diagnostics/captures / CLI/GUI / background / discovery | `IDiagnostics`, `ICaptureSource` / declarations+`FetchView` / `AddDaemonHandler`+kernel ops / `Re.GameKit.Installs` | Unbounded log scraping / custom renderer / fire-and-forget / hand-scanned paths |
| Desktop page, game workspace, shared controls | `ModuleSurface`/`GameWorkspaceLayout`/`SurfaceForm`/`SurfaceExchange` + `Respect.Avalonia.UI`; optional `Rook.Desktop.Sdk` | `Rook.Desktop.App` reference / custom control kit before two consumers / per-game host branch / second operation dock |

## 3. Design checklist
- [ ] Level justified; no data-pack-eligible compiled module without `templates/pack-exception.md`.
- [ ] Brief filled: reuse audit, identity, targets, effects, secrets, capabilities, refusals, tests.
- [ ] Only provable capabilities; no fake instances/empty chooser.
- [ ] `Configure` idempotent/side-effect free (conformance re-runs); `Find<T>()` optional, `Require<T>()` only seeded.
- [ ] Command options avoid launcher globals (`--profile`, `--root`, `--json`, `--no-color`, `--help`); nested `rl dev` injects profile/JSON and collision exits 2.
- [ ] Secrets only via `SecretRef`/session lease; no tokens in facts/argv/env/JSON/logs.
- [ ] Unsandboxed grants treated as dangerous (full launcher-user rights; plan/grant/revoke; exact identity; no fallback; ignored by `force-guest`).
- [ ] Desktop: typed `ModuleSurface`/`GameWorkspaceLayout` first; native `Rook.Desktop.Sdk` only for specialized interaction and no `Rook.Desktop.App` dependency; shared controls/tokens, content manager, operation board and usual one-click launch reused ([desktop-reuse.md](references/desktop-reuse.md)).
- [ ] Tests cover shape, journey, consent refusal, one recovery path; package/version/trust mode named/verified.

## Red flags
New downloader with retry/cache/digest; token in facts/JSON/env; `Process.Start` in handler; module-owned SQLite content DB; custom renderer/ANSI logo; `Rook.Desktop.App` reference or desktop service locator; host branch on game/module id; reimplemented Respect control or second operation dock; fake instance from `AddGame`; disk writes in `Configure`; manifest capabilities never implemented; treating `sandbox.grants.json`/`execution` as authority/placement selector; wildcards/undeclared credential origins; official-only API path/second module model/direct privileged effect; second registration instead of interface on game status.

## Next
Game: `rook-game-integration`. Content/saves/backup/diagnostics: `rook-content-mods`. Accounts: `rook-accounts-identity`. Proof: `rook-testing-verification`. Ship: `rook-packaging-registry`. References: [`references/contribution-seams.md`](references/contribution-seams.md), [`references/design-review.md`](references/design-review.md), [`references/desktop-reuse.md`](references/desktop-reuse.md). Canonical desktop checklist: [desktop-modules-roadmap.md#desktop-ux-checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).
