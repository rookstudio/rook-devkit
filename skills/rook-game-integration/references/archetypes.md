# Game archetypes

Choose shape from what game owns; shipped games in `rook-games/games/` are references.

## 1. Launcher-managed instances
**Shape:** Rook downloads client/metadata, materializes isolated instances, resolves Java/runtime, supervises process; game owns storage boundary/plan. **Shipped:** Minecraft, Hytale, Sunrise.
- Targets `Instance`/`Isolated`, one per instance, `GameTargetProjection.FromInstance`; install `IReconcilable` + `IStorageBoundaryProvider`, metadata cache under `ProductPaths.Cache/<id>`; launch `ILaunchable` `ProcessOwnership.Platform`, `PlayTracking.Supervised`; content `IContentGame` + `IContentApply` (+ edit/update) for mods/packs; accounts shared broker or offline identities for local names; discovery uses `Re.GameKit.Installs` before writing instance. Use only when Rook genuinely installs; never fake instance model for store-owned game.

## 2. Store-owned game with Rook integration files
**Shape:** store owns install/update/process; Rook owns small integration files inside installed tree. **Shipped:** Terraria (tModLoader enabled set), DRG (pak integration/hook).
- Targets one `Global`/`GlobalMutation` target for integration state, or `Profile`/`Switched` when profiles exist; install Steam handoff/store command, status reads store manifest and reports `ExternalStore`; launch Steam handoff `CommandExecution.ExternalHandoff`, no synthetic exit code; content `IContentGame`/`IContentApply` for Rook-owned files + `IContentUpdate` for mod updates; safety `CheckpointSets` + `GameTargetCapabilities.Backup` for files Rook mutates; facts `steamAppId`, edition, loader, integration state. Do not claim `ManagesInstall`/`ManagesLaunch` or start game yourself.

## 2b. Store-owned, no Rook-owned files (status + handoff)
**Shape:** store owns install/update/process; Rook lists game, reports local store evidence, hands off; module owns no game-tree files/kernel plan. Real archetype, not failed pack.
- Targets one `Global`/`GlobalMutation` target with install id, `CanSelect = false`, no checkpoint sets; capabilities `ExternalStore = "steam"`, both `Manages* = false`, `HasMods` only for real mod surface; install states `Installed`/`UpdatePending`/`FilesCorrupt`/`NotInstalled`/`Unavailable` (`Unavailable` = store absent); evidence `LauncherGameInstallEvidence("steam-appmanifest", buildId, updatedAt)` from store manifest; launch `CommandExecution.ExternalHandoff`, no `ILaunchable`/claimed session/playtime; content only if game owns mod set, else recipe pack content model. No module-owned "installed" marker; store manifest is local truth.

## Hybrid: pack plus compiled surface
Pack and compiled module cannot both own `eco:<id>`; registry returns first card and records conflict. Choose: (1) **Pack only** — family covers install/loader/content/launch (`rl recipe ...`), reviewed override only when generator cannot express game; (2) **Compiled only** — game needs behavior pack cannot express; remove/exclude generated pack and own card; (3) **Pack runtime extension** — platform change in `rook-modules` adds primitive/command shape for family. A typed shell over same pack behavior is not worth second card. Packs cannot add per-game command root/payload/test, so those strict requirements imply compiled only.

## 3. Store-less / native install
**Shape:** game already on disk (GOG, direct, portable); Rook discovers, manages load order/profiles, launches native binary. **Shipped:** RimWorld.
- Targets `Global` install target + `Profile` targets, active `Global` load-order target; discovery explicit override/env var/known paths/optional Steam app manifest; launch `ILaunchable` with `ProcessOwnership.Detached` when daemon should not wait, refuse while running; content `IContentGame`/`IContentApply` for enabled set/load order + `IContentEdit` toggles; saves `ISaveGame` roots under config dir; no install -> no `IGameUpdate`, say discovery source. No ecosystem project can still contribute subject kind/storage/plan/launch from product plugin, but new games keep domain separate.

## 4. Server-driven client
**Shape:** client runtime + server/content manifests; identity game-specific account; "instance" selected server/bundle. **Shipped:** SS14.
- Targets one `Global`/`GlobalMutation` target for shared state, no fake instances; subject `SelectedSubject = new GameSubjectRef("eco:ss14/server", address, name)`; accounts `IAccountProvider` + session broker, tokens at launch via `SecretRef`; install engine/content downloads with signature/digest verification, explicit commands or plan; launch in-process/native loader, one launch lock, redact auth in logs; servers `IServerBrowser` read-only, netplay `INetplayGame` redial adapter with provider tunnel. Server content is not user content; do not implement `IContentGame` just to show servers.

## 5. Externally owned launcher
**Shape:** another launcher installs/updates/starts game; Rook reads state, shows card, hands off. **Shipped:** Genshin, Honkai, HSR, ZZZ (one descriptor-driven `hoyo` module).
- Scope descriptor + four commands (`status`, `setup`, `play`, `update.open`), no targets; capabilities `ManagesLaunch = true`, `RequiresCurrentVersion` when server enforces it, `ExternalStore = "<launcher>"`; update/verify delegate to launcher or refuse `game-update.not-owned`; launch launcher handoff `ExternalHandoff`. No ecosystem project/subject kinds for game Rook does not launch.

## 6. Data pack (not compiled module)
**Shape:** one JSON document selects closed primitives for family: Steam discovery, pinned loader archive, content profile, storage folder, launch mode. Families `bepinex-thunderstore/v1` (BepInEx 5/6), `melonloader-thunderstore/v1` (recursive). Use when game fits; pack cannot add code/argv/env/hosts/paths/install rules. Add via `rook-modules/scripts/ecosystem-refresh.sh` (generated) or reviewed `rook-modules/modules/Re.Module.Recipes/catalog/overrides.json` entry; never hand-edit `packs/<id>.json`.

## Comparison

| Game | Store | Targets | Loader/content | Accounts | Launch |
|---|---|---|---|---|---|
| Minecraft | Rook | Instance/Isolated | Fabric/Quilt/Forge/NeoForge/LiteLoader, Modrinth/CurseForge | Shared broker + offline | Platform JVM |
| Hytale | Rook + external layouts | Instance/Isolated | native jar/zip mods, catalog | Own OAuth + offline profiles | Platform native |
| Sunrise | Rook | Instance/Isolated | local mods, prepared resources | Shared broker (`minecraft:java-session`) | Platform |
| Terraria | Steam | Global/GlobalMutation | tModLoader + Workshop | none | Steam handoff |
| RimWorld | discovery | Global + Profile | About.xml mods, load order | none | Detached native |
| SS14 | Rook | Global/GlobalMutation | engine/content bundles | Own provider | Platform/in-process |
| DRG | Steam | Profile/Switched | pak integrator + Mint hook | none | Steam handoff |
| Store-only | Steam | Global/GlobalMutation | none | none | Steam handoff |
| HoYo | external launcher | none | none | game launcher | external |

## Decision shortcuts
Rook cannot install -> discovery/status, no install/update. Store starts game -> no `ILaunchable`, return handoff command. One mutable install/no profiles -> one `Global` target + `ContentInstanceIds.Single`. Several profiles -> `Profile`/`Switched` + `IGameTargetSwitch`, explicit checkpointed changes. No user content -> no content interfaces.
