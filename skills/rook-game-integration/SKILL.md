---
name: rook-game-integration
description: Add or repair a compiled Rook game module end to end: manifest, IGameStatus, targets, ecosystem plan and launch, product commands, consent, tests and packaging. Use for new games in rook-games or a third-party game module.
---

# Adding a game to Rook

A compiled game is a self-contained corner: ecosystem project, startup module, tests, registry entry and package. The launcher stays game-free. The only mandatory game contribution is one `IGameStatus` via `builder.AddGame(...)`; install, launch, content, saves, sharing and netplay are optional interfaces on that same object.

Every game module — official and third-party — uses the same authoring and `IModuleConfiguration` API; official status changes admission, trust and placement only, never API surface. Grants, placement, guest seams and migration status are canonical in [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md); never branch on placement. Before this skill: `rook-orientation` (mode/repo) and `rook-module-design` (level/seams).

## 1. Pick the archetype

| Archetype | Examples | Store/install | Targets | Launch |
|---|---|---|---|---|
| Recipe data pack (stop here) | Valheim, R.E.P.O., Thunderstore packs | Steam + pinned BepInEx/MelonLoader | pack profile | Steam/scripted handoff |
| Launcher-managed instances | Minecraft, Hytale, Sunrise | Rook downloads/metadata | `Instance`/`Isolated` | `ILaunchable`, platform process |
| Store-owned with Rook integration files | Terraria, DRG | Steam owns install/update | `Global` or `Profile` | Steam handoff |
| Store-less/native | RimWorld | Discovery, no download | `Global` + `Profile` | Native `ILaunchable` or detached |
| Server-driven client | SS14 | Rook downloads engine/content | one `Global` | in-process loader |
| Externally owned launcher | HoYo titles | External launcher owns all | none | launcher handoff |

Read `references/archetypes.md` before choosing. Wrong archetype shows up as fake capabilities (store-owned claiming `ManagesInstall`, empty instance lists).

**Pack-eligible stop gate.** Run `rl recipe catalog <game>` first. If listed with `bepinex-thunderstore/v1` or `melonloader-thunderstore/v1`, use the pack, not a compiled module. A compiled module is a review blocker unless the brief includes `PACK-EXCEPTION.md` (`templates/pack-exception.md`) naming the exact primitive/behavior the closed family cannot express and why extending it is not right; a typed shell over pack behavior is not an exception. Never ship a compiled module with the same `eco:<id>` as an existing pack: registry keeps the first card and silently hides the second. Extend pack runtime or deliberately replace the pack (`references/archetypes.md`).

## 2. Scaffold

```bash
rl module new Acme.Game --output ~/src
./tools/rook new-game Acme.Game --output ~/src   # adds GAME-BRIEF.md + ROOK-FRICTION.md
rl module new Acme.Plugin --output ~/src --template extension
```

Launcher writes project from public SDK shape: schema 5 (package format 2, `in-process`, `minHostApi` 5), `contributes.games`, command root from module id, generated conformance tests, README, local `nuget.config` pointing at release `sdk-feed/`. It ships without `sandbox.grants.json` (starts in-process, full API). No source checkout required; platform contributors may pass `--source <rook-checkout>`.

`rook-games` layout: `games/<id>/src/Re.Eco.<Game>/` (domain: discovery, layout, plan, launch, state), `modules/Re.Module.<Game>/` (`ILauncherModule`, `IGameStatus`, commands, adapters), `tests/...`, `registries/<id>/{source.json,modules/<id>.json}`, `scripts/package-module.sh`, optional `docs/`. Third-party modules keep the split if game has real domain; packaging/hosting use own publisher key and registry under `$XDG_DATA_HOME/rook/user-modules`.

## 3. Manifest and identity

`module.json` beside csproj, copied to output:

```json
{
  "schemaVersion": 5, "packageFormat": 2, "kind": "game", "distribution": "registry",
  "execution": "in-process", "id": "acme", "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll", "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 5, "permissions": [], "afterOptional": ["accounts"],
  "settings": ["RELIB_ACME_ROOT"], "capabilities": ["acme:instances", "acme:mods", "acme:launch"],
  "contributes": { "games": [{ "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }] }
}
```

- `id` equals `ILauncherModule.Id`, group root and directory; `assembly`/`entry` name real file/type (`verify --load` checks structural metadata without loading).
- Schema 5 exact (1-4 refused), package format 2 and signature v6 exact; `execution` only `in-process`. Game declares `contributes.games`; loader compares exact id set with `AddGame`. Typed `requires` normalized with `after`/`afterOptional`; `after` only hard deps, offline-capable games use `afterOptional: ["accounts"]`.
- `settings` allowlist: `ModuleOptions.Setting("X")` throws if undeclared; bare env vars are not the contract. `version` drives assembly version/archive name; no separate `Version` property.
- Add signed `sandbox.grants.json` (nouns only, no wildcards, declared credential origins) only when ready for guest placement/acceptance; run `tools/rook grants <dir>`. Placement/trust/guest rules: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md).

## 4. Module entry

```csharp
[assembly: LauncherModuleContract(ModuleContract.Version)]

public sealed class AcmeModule : ILauncherModule
{
    public string Id => "acme";
    public IReadOnlyList<ModuleCommandGroup> Groups => [new("acme", "Set up, install and play Acme", 40)];

    public void Configure(IModuleConfiguration builder)
    {
        var s = builder.Services;
        var game = new AcmeGame(s.Require<ProductPaths>(), s.Require<IStore>(), s.Require<ModuleOptions>());
        var operations = new AcmeOperations(game, s.Require<LaunchWorkflow>(), s.Require<ReconciliationWorkflow>());
        builder.AddPlugin(AcmePlugin.Id, new AcmePlugin(game));
        builder.AddPlugin(AcmeProductPlugin.Id, new AcmeProductPlugin(operations));
        builder.AddGame(new AcmeGameStatus(game, operations));
        builder.AddDoctorProbe(new AcmeDoctorProbe(game));
        // optional: builder.AddDaemonHandler("acme-install", SubmitAsync);
        // builder.AddShareGame(...); s.Require<NetplayGameRegistry>().Register(...); s.Require<ServerBrowserRegistry>().Add(...)
    }
}
```

- Resolve only used services with `Require<T>`; `Find<T>` for optional. `Configure` runs before plugin host; account/share/game contributions are staged and applied only after successful load. Never write disk in `Configure` (conformance re-runs it).
- Seeded: `IStore`, `IJobs`, `KernelWorkspace`, `ReconciliationWorkflow`, `LaunchWorkflow`, `DaemonGateway`, `HttpClient`, `ModuleOptions`, `TimeProvider`, `IPlatformEnvironment`, `IProcessQuery`, `IJavaRuntimeProbe`, account contracts. Publish module services with `services.Provide<T>`.
- Guest seams: launch `Arguments`; `IExternalHandoff` (declared launchables + one-shot consent); `ISelectedFileAccess` (one exact selected file, 2 GiB bound, no links/special; map `ParamControl.File`/`Directory`, output `ParamEffect.Write`/`Delete`; relative CLI paths resolve against host cwd, daemon-originated relative invocations uncovered; directory import `IImportStaging`); `IAccountLaunchWorkflow` (manifest capability, selected/authorized account, distinct placeholders, process-boundary injection, only `Secret: false` visible facts, lease disposed; direct guest broker calls refused); `credentials[]` grants `http`/`launch`/`tool` (host-resolved secret-looking declared settings, host-side injection/substitution/censoring, never guest-visible; `launchable.process-start` injects none); supported contributions: game/status, doctor probes, content-sort, share, netplay, server-browser (including join), launch extensions, plugin attachments, vocabulary, fixed plugin exports; unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads use chunked blob staging under 48 KiB/64 KiB envelopes. Extension points use bounded strict JSON (`ExtensionPointContractDeclaration` + `IExtensionContractRuntime`; ContractGen v2 optional `extensionPoints`); legacy CLR extension points in-process only (`guest.legacy-extension-point`). Persistent setup roots need explicit settings (e.g. `RL_RIMWORLD_DIR`, `RL_RIMWORLD_CONFIG`, `RL_TERRARIA_DATA`, `RELIB_STEAM_ROOT`/`RL_STEAM_ROOT`).

## 5. Ecosystem: plan and launch

Keep game-specific planning out of the module class. Ecosystem declares subject kinds/verbs: `builder.Contribute(VocabularyPoints.SubjectKinds, new SubjectKindDeclaration(AcmePlugin.Kind, [Aspects.Reconcilable, Aspects.Launchable], "Acme instance"))`, `builder.Component<AcmeInstance>()`, exports `IStorageBoundaryProvider`, `IReconcilable`, `ILaunchable`.

Plan returns `PlannedStep`s with declared effects, one storage root, digest/promise, reversal; never write outside declared boundary or reach undeclared network prefixes:
```csharp
new PlannedStep(new StepEnvelope(new StepId("acme:config"),
    [new Effect(EffectKinds.FileSystem, relativeTarget, Write: true)], Reversibility.Compensable, Interruptible: true,
    new Payload("acme/config@1", bytes)) { Root = layout.DataRoot },
    new Dictionary<string,string>(StringComparer.Ordinal) { [relativeTarget] = Promise.Of(bytes) })
```
An effect not expressible as a step is not reconcilable; expose command or store handoff instead.

Launch: `DescribeAsync` returns exact process; `StartAsync` receives approved description and starts verbatim. Re-planning in start makes a network read part of consent and lets process diverge from preview.
```csharp
new LaunchDescription(executable.Program, [.. executable.Arguments, .. extra], workingArea,
    new Dictionary<string,string>(StringComparer.Ordinal), new Dictionary<string, SecretRef>(StringComparer.Ordinal),
    ProcessOwnership.Platform, Caveat: null,
    Play: new PlayDescriptor("eco:acme", "Acme", subject.Id, subject.Id, request.Identity?.Id,
        Tracking: PlayTracking.Supervised))
```
`ProcessOwnership`: `Platform` (supervised), `Detached` (daemon watches without waiting), `External` (store owns). Always set `Play`; platform records session, no second playtime counter. Store-started games return a handoff command instead of `ILaunchable` and mark `CommandExecution.ExternalHandoff`. Full rules/detached/hooks/store handoffs/imports/consent: `references/launch-and-install.md`.

## 5b. Target and identity decision table

| What exists | Publish | Do not publish |
|---|---|---|
| Separately materialized copy Rook installs | `Instance`/`Isolated` target + `Instances` row | `Global` alias for same tree |
| Named mod set/load order inside one install | `Profile`/`Switched` target (+ `IGameTargetSwitch`) | An `Instance` row |
| One live state (enabled set, server list, install) | one `Global`/`GlobalMutation` target, id often `install` | `Global` + `Instance` for same tree |
| Player identity/profile | `SelectedIdentity` (`Account`/`Profile`) with `IOfflineIdentities` or module record | Instance row or `Facts` token |
| Selected server/bundle without install model | `SelectedSubject` | Fake instance |
| Content for above | `ContentProfile.InstanceId` equal published target id, or `ContentInstanceIds.Single` for one `Global` install | Unpublished content id |

One install has one target family. `Instances` is legacy home-card projection, not a second target list; new modules publish `Targets` explicitly.

## 6. Game status

Card is the product; local, read-only, cheap:
```csharp
public sealed class AcmeGameStatus(AcmeGame game) : IGameStatus
{
    public string Id => "eco:acme";
    public string DisplayName => "Acme";
    public async Task<GameStatus> InspectAsync(CancellationToken ct = default)
    {
        var state = await game.InspectAsync(ct); // no network, no writes
        var steps = new List<ReadinessStep> {
            new("Client installed", state.Installed, state.Installed ? null : "rl acme install --allow-network --allow-write"),
            new("Instance selected", state.Selected is not null, state.Selected is null ? "rl acme instance create Default --yes" : null),
            new("Ready to play", state.Ready, state.Ready ? null : "rl acme play --allow-launch"),
        };
        return new GameStatus(Id, DisplayName, state.Ready, state.Summary, steps, state.Ready ? "rl acme play --allow-launch" : "rl acme setup") {
            Instances = state.Instances, Targets = state.Targets, SelectedInstanceId = state.Selected?.Id,
            SelectedIdentity = state.Identity, NextCommand = state.NextCommand,
            Capabilities = new GameCapabilities { ContributesInstances = true, HasMods = true, ManagesInstall = true, ManagesLaunch = true },
            InstallState = state.Installed ? LauncherGameInstallState.Installed : LauncherGameInstallState.NotInstalled,
            InstallDetail = state.InstallDetail, InstallEvidence = state.Evidence, Facts = state.Facts,
        };
    }
}
```
Capability ownership is not preference: `ManagesInstall` only when Rook writes install and owns install/update/verify; `ManagesLaunch` only when Rook supervises via `ILaunchable`/`LaunchWorkflow`; `ContributesInstances` only with real separately materialized copies; `UsesAccounts` only when consuming platform broker; `HasMods` only with user-owned mod/content set; `ExternalStore` when store owns install+launch and both `Manages*` are false. Store-owned cards that set `Manages*` are classified as launcher games and asked to do unowned work; correct shape sets `HasMods`, `ExternalStore = "steam"`, both `Manages* = false`, `ContributesInstances = false`. `Unavailable` = store/runtime absent; `NotInstalled` = store present, game absent; never collapse.
- Never invent instance/account binding/install evidence. `Facts` are machine keys (`source`, `kind`, `loader`, `java`, `memory`, `branch`, `playtimeSeconds`, `lastLaunchedAt`), not sentences; `LauncherInstanceView.Facts` per instance, top-level `Facts` for non-instance state.
- Selected subject without instance model uses `SelectedSubject`, no fake instance row. `InstallEvidence` names local evidence (`steam-appmanifest`, verified manifest, discovery result); accepted network request is not `installed`. Projection/fetch/command/consent contract: `references/status-and-commands.md`.
- Game workspace presentation is data too: set `GameCapabilities.Workspace` (`GameWorkspaceLayout`), `GameBranding`, `GameCapabilities`, `GameTargetRules` and `ContentProfile.Categories`/`ContentEditView` instead of asking the host to special-case the game. Rules and section 8b below.

## 7. Product commands

```csharp
[Payload(typeof(AcmeStatusView))]
[Command("re.product/acme.status", Summary = "Show Acme status", Examples = new[] { "rl acme status" })]
public sealed class AcmeStatusCommand(IAcmeOperations service)
    : ProductCommand<IAcmeOperations, AcmeStatusInput>(service, "acme.status");
public sealed record AcmeStatusInput();
public sealed record AcmeStatusView(string Version, bool Installed);
```
`builder.AddCommandsFromAssembly(typeof(AcmeProductPlugin).Assembly, typeof(IAcmeOperations))` registers attributed commands whose constructor takes the service. Return `ProductCommandResult`/`FetchProductResult`; use `Failed(new ProductError(code, message, next, details))` when fixing command must travel. Every command declares `Summary` and `Examples`; every typed payload declares `[Payload(typeof(...))]`. Consent flags: `[Flag("--allow-launch", Effect = ParamEffect.Process)]`, `--allow-network` (`Network`), `--yes` (`Write | Delete`, `Requires = [...]`). `ParamEffect` is surface warning, not enforcement; handler still refuses. Use `ReadOnly` for status/list, `LongRunning` for streamed, `ExternalHandoff` for store launch, `Preflight` for consent preview. `--json` carries same facts; fetch view never serialized.

## 8. Optional capabilities

Implement only what game can prove; each is an interface on the status object:

| Need | Interface | Skill |
|---|---|---|
| Mods/packs, apply, edit, update | `IContentGame`, `IContentApply`, `IContentEdit`, `IContentUpdate` | `rook-content-mods` |
| Client update, verify, versions | `IGameUpdate`, `IGameVerify`, `IGameVersions`, `IGameLaunchGate` | `rook-content-mods` |
| Saves / whole-game backup | `ISaveGame` / `IBackupGame` | `rook-content-mods` |
| Logs/crashes / screenshots/clips | `IDiagnostics` / `ICaptureSource` | `rook-content-mods` |
| Sharing / co-op join | `IShareGame` + `AddShareGame` / `INetplayGame` + registry | `rook-content-mods` |
| Servers / account provider / consume accounts | `IServerBrowser` + registry / `IAccountProvider` + `AddAccountProvider` / `IAccountDirectory`, `IAccountSessionBroker` | this skill / `rook-accounts-identity` |

No user content -> no `IContentGame`. Store-owned game may schedule mod updates via `IContentUpdate` while Steam owns binary. One install/no instance model uses `ContentInstanceIds.Single`.

## 8b. Desktop surface and game workspace

Desktop presentation follows the same rule as CLI: declared data first, host renders. `GameWorkspaceLayout` supplies `HomeTitle`, `TargetKind`, `Pages` (`GameWorkspacePage`), `Shelf`/`Catalog` (`GameShelfStyle`), `Emblem` (`GameEmblemStyle`), `Groupings` (`GameTargetGrouping`), `SubtitleKeys`, `CreateFields` (`GameCreationField`) and `Import` (`GameArchiveImport`). Set `GameCapabilities` truthfully, `GameBranding` (`Logo`, `Backdrop`, `Lettering`) for identity, `GameTargetRules` for target policy and `ContentProfile.Categories`/`ContentEditView` for content. The game supplies terms, policies and capabilities; host code never branches on the game id.

Data surfaces (`ModuleSurface` with `SurfaceSlots.GameTab`/`GameMenu` mounts, `SurfaceForm`, `SurfaceExchangeRequest`) and `GameWorkspaceLayout` come first. Add an optional `Desktop/` project using `Rook.Desktop.Sdk` (`IDesktopSurface`, `IDesktopGameTab`, `IDesktopTargetCatalog`, `IDesktopPlacements`) only for specialized interaction; reference `Rook.Desktop.Sdk` and `Respect.Avalonia.UI`, never `Rook.Desktop.App`. Use `Respect.Avalonia.UI` controls/tokens (`PageHeader`, `PageToolbar`, `PageTab` vs segmented scope, `DetailCard`, `ActionRow`, `Glyph`/`GlyphKind`, `SelectionMarker`, `RespectMotion`), `GameArtwork`/`GameWordmark`, `IDesktopNavigationStatus` for sidebar badge/activity, and `DesktopMenu` vs host dialogs; check light/dark, accent, reduced motion, narrow/wide and controller.

Game flow reuse: ordinary launch stays one-click (no extra effects, diagnostics or overrides; host keeps plan-bound consent), Add target is the in-page `IDesktopTargetCatalog` flow with Back beside page tools, content uses shared `IContentGame`/manager selection/dependencies/installed by provider project id, and long work uses the host operation board/typed commands carrying `GameId`/`TargetId` (no custom dock/progress). Two real consumers are required before extracting shared controls. Full rules: [`../rook-module-design/references/desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md); canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).

## 9. Tests

Minimum: conformance `ModuleConformance.Inspect(new AcmeModule(), services, ModuleKind.Game)` valid + module id; `ModuleTestHost.StartAsync(new AcmeModule(), new ModuleTestHostOptions { MachineReadable = true })` asserts `host.Games` contains `eco:acme`, `host.RunAsync("acme", "status")` succeeds. Add module fixture seeding `ProductPaths`, temp `KernelWorkspace`, fake HTTP handler, scripted `IProcessQuery`/`TestAccounts`; assert acceptance journey (install plan, applied files, launch description, status projection, one typed refusal). Use `ModuleTestHost`, not hand-built host.
A module shipping `sandbox.grants.json` must pass guest-runtime registration/acceptance with same code; in-process host test is not guest acceptance. Ungranted third-party modules run in-process by default and need in-process host test. Grants-bearing official games pass both placements in CI. Read `rook-testing-verification` before claiming behavior.

## 10. Package and registry

In `rook-games`: `./scripts/package-all.sh acme` or `./scripts/package-game-module.sh acme games/acme/modules/Re.Module.Acme/Re.Module.Acme.csproj`. Script publishes Release, strips host-owned DLLs, writes provenance, optionally signs with `RL_MODULE_SIGNING_KEY`, creates `artifacts/modules/acme-<version>.tar.gz`, copies to `registries/acme/packages/`. Registry source entry must name same version/filename or packaging fails. Third-party: `rl module pack` is same packer without game-repo wrapper; follow `rook-packaging-registry`; registry entry matches archive id/version.

## 11. Definition of done

- [ ] `rl status` lists game with real next command; `rl acme --help` lists every command; `--json` returns same facts.
- [ ] Install, launch and one capability journey tested; every refusal typed with `Next`.
- [ ] Crash/cancel leaves recoverable state or module documents owning none.
- [ ] Removing module removes commands/ecosystem and leaves `rl status` usable.
- [ ] Manifest schema 5, catalog matches `AddGame`, package verifies; grants-bearing game passes guest acceptance and both CI placements as applicable.
- [ ] Desktop: `GameWorkspaceLayout`, branding and capabilities are data; data surface/layout first; optional native view uses `Rook.Desktop.Sdk` + `Respect.Avalonia.UI` only; ordinary launch, target add, content manager and operation board reuse checked against [`desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md).
- [ ] Missing shared seams recorded in `ROOK-FRICTION.md`, not hidden in per-game copy.
- [ ] Owning repository gate passes after last edit.

## Red flags

Status calling network/starting process/writing files; store-owned game claiming `ManagesInstall`/`ManagesLaunch`; private token store/cache/playtime counter; hand-registered command list; `Process.Start` instead of approved launch; catalog mismatch; treating `sandbox.grants.json`/`execution` as placement selector or assuming official status permits second model/direct privileged effect; claiming guest isolation without guest runtime or calling in-process sandboxed; `Rook.Desktop.App` reference, custom desktop dialog/control reimplementing shared kit, custom operation dock/progress, host branch on game id; tests that only assert "does not throw".

## References
[`references/archetypes.md`](references/archetypes.md) - shapes and shipped examples; [`references/status-and-commands.md`](references/status-and-commands.md) - projection, fetch page, commands, consent; [`references/launch-and-install.md`](references/launch-and-install.md) - kernel plan, launch description, detached sessions, store handoffs, external installs; [`../rook-module-design/references/desktop-reuse.md`](../rook-module-design/references/desktop-reuse.md) - desktop surfaces, game workspace layout, shared controls, launch/content/operations reuse.
