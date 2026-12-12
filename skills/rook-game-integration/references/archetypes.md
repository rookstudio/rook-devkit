# Game archetypes

Choose the shape from what the game actually owns, not from what is convenient. The shipped games
in `rook-games/games/` are the reference implementations; read the closest one before writing.

## 1. Launcher-managed instances

**Shape:** Rook downloads the client/metadata, materializes isolated instances, resolves Java or a
runtime, supervises the process. The game owns its storage boundary and plan.

**Shipped:** Minecraft, Hytale, Sunrise.

| Concern | Pattern |
|---|---|
| Targets | `GameTargetKind.Instance`, `GameTargetIsolation.Isolated`, one per instance, `GameTargetProjection.FromInstance` |
| Install | `IReconcilable` + `IStorageBoundaryProvider`; metadata cache under `ProductPaths.Cache/<id>` |
| Launch | `ILaunchable` with `ProcessOwnership.Platform`; `PlayTracking.Supervised` |
| Content | `IContentGame` + `IContentApply` (+ `IContentEdit`, `IContentUpdate`) when the game has mods/packs |
| Accounts | Shared broker if the game consumes an identity; offline identities for local names |
| Discovery | External install providers in `Re.GameKit.Installs` before writing an instance |

Use this archetype only when Rook genuinely installs the game. Do not fake an instance model for a
store-owned game.

## 2. Store-owned game with Rook integration files

**Shape:** Steam (or another store) owns install/update/process. Rook owns a small set of
integration files (a loader, an enabled set, a merged archive) inside the installed tree.

**Shipped:** Terraria (tModLoader enabled set), DRG (pak integration/hook).

| Concern | Pattern |
|---|---|
| Targets | one `Global`/`GlobalMutation` target for the integration state, or `Profile`/`Switched` when profiles exist |
| Install | Steam handoff or store command; status reads the store manifest and reports `ExternalStore` |
| Launch | Steam handoff with `CommandExecution.ExternalHandoff`; no synthetic exit code |
| Content | `IContentGame`/`IContentApply` for Rook-owned files; `IContentUpdate` for mod updates |
| Safety | `CheckpointSets` and `GameTargetCapabilities.Backup` for the files Rook mutates |
| Facts | `steamAppId`, edition, loader, integration state |

Do not claim `ManagesInstall` or `ManagesLaunch`. Do not start the game yourself to "help" the
store; the store owns the process.

## 2b. Store-owned, no Rook-owned files (status + handoff)

**Shape:** the store owns install, update and process; Rook lists the game, reports local store
evidence and hands off. The module owns no files in the game tree and no kernel plan.

**Use when:** the integration is a store card plus a typed per-game surface, and the family pack
already covers (or cannot cover) install/content. This is a real archetype, not a failed pack.

| Concern | Pattern |
|---|---|
| Targets | one `Global`/`GlobalMutation` target with the install id; `CanSelect = false`; no checkpoint sets |
| Capabilities | `ExternalStore = "steam"`, `ManagesInstall = false`, `ManagesLaunch = false`, `HasMods` only when the game has its own mod surface |
| Install state | `Installed` / `UpdatePending` / `FilesCorrupt` / `NotInstalled` / `Unavailable`; `Unavailable` means the store itself is absent |
| Evidence | `LauncherGameInstallEvidence("steam-appmanifest", buildId, updatedAt)` from the store manifest |
| Launch | `CommandExecution.ExternalHandoff` to the store; no `ILaunchable` |
| Content | only if the game owns a mod set; otherwise use the recipe pack's content model |

Do not install a module-owned "installed" marker; the store manifest is the local truth. Do not
claim a session or playtime for a store-start handoff.

## Hybrid: pack plus compiled surface

A pack and a compiled module cannot both own the same `eco:<id>`. The registry returns the first
card per id and records the conflict; the later contribution is not a second card. Choose one:

1. **Pack only** - the closed family covers install, loader, content and launch; the user runs
   `rl recipe ...`. Add a reviewed override only if the pack generator cannot express the game.
2. **Compiled only** - the game needs behavior the pack cannot express; remove or exclude the
   generated pack for that id and own the card in the compiled module.
3. **Pack runtime extension** - a platform change in `rook-modules` adds a new primitive or command
   shape for the whole family. This is the option when several games need the same missing feature.

A compiled shell that merely adds typed commands over the same pack behavior is not worth a second
card. A pack cannot add a per-game command root, payload type or module-owned test, so if those are
strict requirements, option 2 is the honest choice.

## 3. Store-less / native install

**Shape:** the game is already on disk (GOG, direct, portable). Rook discovers it, manages load
order/profiles and launches the native binary.

**Shipped:** RimWorld.

| Concern | Pattern |
|---|---|
| Targets | `Global` install target plus `Profile` targets; an active `Global` load-order target |
| Discovery | explicit override, env var, known paths, optional Steam app manifest |
| Launch | `ILaunchable` with `ProcessOwnership.Detached` when the daemon should not wait; refuse while running |
| Content | `IContentGame`/`IContentApply` for enabled set/load order; `IContentEdit` for toggles |
| Saves | `ISaveGame` roots under the config directory |
| No install | if Rook cannot install it, do not implement `IGameUpdate`; say the discovery source |

A game with no ecosystem project can contribute subject kind, storage boundary, plan and launch
from the product plugin, but a new game should keep the domain separate.

## 4. Server-driven client

**Shape:** the client is a runtime plus server/content manifests; identity is a game-specific
account; the "instance" is a selected server or bundle.

**Shipped:** SS14.

| Concern | Pattern |
|---|---|
| Targets | one `Global`/`GlobalMutation` target for shared state; no fake instances |
| Subject | `SelectedSubject = new GameSubjectRef("eco:ss14/server", address, name)` |
| Accounts | `IAccountProvider` + session broker; tokens at launch via `SecretRef` |
| Install | engine/content downloads with signature/digest verification; explicit commands or a plan |
| Launch | in-process loader or native loader; one launch lock; redact auth in logs |
| Servers | `IServerBrowser`; read-only, no install/launch |
| Netplay | `INetplayGame` redial adapter; provider owns the tunnel |

Server content is not user content. Do not implement `IContentGame` just to show servers.

## 5. Externally owned launcher

**Shape:** another launcher installs, updates and starts the game. Rook reads state, shows a card
and hands off.

**Shipped:** Genshin, Honkai, HSR, ZZZ (descriptor-driven shared library).

| Concern | Pattern |
|---|---|
| Scope | descriptor + four commands (`status`, `setup`, `play`, `update.open`) |
| Targets | none |
| Capabilities | `ManagesLaunch = true`, `RequiresCurrentVersion` when the server enforces it, `ExternalStore = "<launcher>"` |
| Update/verify | `IGameUpdate`/`IGameVerify` delegate to the launcher or refuse `game-update.not-owned` |
| Launch | launcher handoff, `ExternalHandoff` |

Do not create an ecosystem project or subject kinds for a game Rook does not launch.

## 6. Data pack (not a compiled module)

**Shape:** one JSON document selects closed primitives for a family: Steam discovery, a pinned
loader archive, a content profile, a storage folder and a launch mode.

**Families:** `bepinex-thunderstore/v1` (BepInEx 5 or 6), `melonloader-thunderstore/v1`
(recursive). Generated from the pinned Thunderstore snapshot; curated packs live beside them.

Use it when the game fits the family. A pack cannot add code, argv, environment, hosts, paths or
install rules. Adding one:
`rook-modules/scripts/ecosystem-refresh.sh` for generated supply, or a reviewed
`rook-modules/modules/Re.Module.Recipes/catalog/overrides.json` entry; never hand-edit `packs/<id>.json`.

## Comparison

| Game | Store | Targets | Loader/content | Accounts | Launch |
|---|---|---|---|---|---|
| Minecraft | Rook | Instance/Isolated | Fabric/Quilt/Forge/NeoForge/LiteLoader, Modrinth/CurseForge | Shared broker + offline | Platform JVM |
| Hytale | Rook + external layouts | Instance/Isolated | native jar/zip mods, catalog | Own OAuth provider + offline profiles | Platform native |
| Sunrise | Rook | Instance/Isolated | local mods, prepared resources | Shared broker (`minecraft:java-session`) | Platform |
| Terraria | Steam | Global/GlobalMutation | tModLoader + Workshop | none | Steam handoff |
| RimWorld | discovery | Global + Profile | About.xml mods, load order | none | Detached native |
| SS14 | Rook | Global/GlobalMutation | engine/content bundles | Own provider | Platform/in-process |
| DRG | Steam | Profile/Switched | pak integrator + Mint hook | none | Steam handoff |
| Store-only module | Steam | Global/GlobalMutation | none | none | Steam handoff |
| HoYo | external launcher | none | none | game launcher | external |

## Decision shortcuts

- If the game cannot be installed by Rook, do not implement install/update; implement discovery and
  status.
- If the store starts the game, do not implement `ILaunchable`; return a handoff command.
- If the game has one mutable install and no profiles, use one `Global` target and
  `ContentInstanceIds.Single`.
- If the game has several profiles, use `Profile`/`Switched` and `IGameTargetSwitch`; a profile
  change must be explicit and checkpointed when it mutates shared state.
- If the game has no user content, do not implement content interfaces.
