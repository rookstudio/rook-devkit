Status: current · Owner: rook-devkit · Read next: [PLATFORM-MAP.md](PLATFORM-MAP.md), [WORKFLOW.md](WORKFLOW.md)

# Capability map

Task-oriented index from capability to seam, command surface and proof. Seams live in `rook`,
`rook-core`, `rook-modules`; commands are the contract-5 `rl` surface. Confirm the host with
`../tools/rook capabilities`, repository model with [`PLATFORM-MAP.md`](PLATFORM-MAP.md), proof
ladder with [`WORKFLOW.md`](WORKFLOW.md) Phase 5. *Proof* is the smallest falsifying check. Never
cite an unopened seam; `rl module check --tests --load` and the owning gate remain authoritative.
Desktop reuse rules for module authors: [`desktop-reuse.md`](../skills/rook-module-design/references/desktop-reuse.md);
canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).
Run `tools/rook map desktop` to list the desktop rows.

## Module lifecycle and discovery

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Scaffold game/extension | `ModuleTemplate` (`rook/src/Re.Modules/ModuleTemplate.cs`) | `rl module new <Id> --template game\|extension` | `rl module check <dir> --tests` |
| Discover/admit module | `LauncherModuleLoader` (`LauncherModuleLoader.cs`), `ModuleManifestReader` (`ModuleManifest.cs`) | `rl module list --details`, `rl module show <id>`, `rl module audit` | `rl module check <dir> --tests --load` |
| Declare command roots | `ILauncherModule.Groups` + `ModuleCommandGroup` (`rook/src/Re.Module.Contracts/ModuleContracts.cs:88,163`) | `rl commands`, `rl <root> --help` | `rl --json commands` lists every root |
| Build/test source tree | manifest reader, ABI check, generated tests | `rl module check <dir> --tests`, `tools/rook check <dir>` | non-zero on manifest/build/test/ABI drift |
| Diagnose environment/loading | `IDoctorProbe` (`Application/Doctor/DoctorProbeContracts.cs`) | `rl doctor`, `tools/rook doctor`, `tools/rook logs` | one action per finding; no crash on empty root |

## Games: status, install, launch

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Project one game card | `IGameStatus` + `AddGame` (`Product/GameStatus.cs:13`, `ModuleContracts.cs:185`); live sources use `IGameStatusProvider` | `rl status`, `rl overview`, `rl list`, `rl kinds` | `ModuleTestHost` status test; `tools/rook dev <dir> -- --json status` |
| Plan/apply game files | `IReconcilable` (`rook-core/src/Re.Vocab.Core/Verbs.cs:326`) via `ReconciliationWorkflow` (`Re.Application/Reconciliation/ReconciliationWorkflow.cs:11`) | `rl plan show`, `rl plan apply` | plan/journal test with fake fetcher; `rl journal show` |
| Start a game | `ILaunchable` + `LaunchDescription` (`Verbs.cs:149,207`) approved by `LaunchWorkflow` | `rl launch`, `rl status` | launch-flow test with fake `IProcessStarter`; `rl journal show`, `rl session logs` |
| Targets/checkpoints | `IGameTargetRegistry`, `IGameTargetLifecycle`, `IGameTargetSwitch`, `IGameTargetCheckpoints` (`Product/GameTargets.cs`) | `rl targets list\|create\|use\|delete\|checkpoint\|checkpoints\|restore` | lifecycle test; `rl targets list --json` |
| Observe session | `IProcessSessions` (`Platform/PlatformContracts.cs:168`) | `rl session list\|show\|logs\|stop`, `rl attach` | log tail after fake run |

## Games: versions, update, verify

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| List installable versions | `IGameVersions` (`Product/GameVersionContracts.cs:23`) | `rl game versions list` | `rl --json game versions list` matches manifest ids |
| Check/apply updates | `IGameUpdate`, `IGameUpdateGate` (`Product/GameUpdateContracts.cs:135,233`) | `rl game update check\|apply\|list\|policy` | update test with fake source; `rl game update check --json` |
| Verify/repair install | `IGameVerify` (`GameUpdateContracts.cs:200`) | `rl game verify`, `rl game repair`, `rl diagnose` | tampered fixture fails; repair restores |
| Revision 3 policy | `IGameUpdatePolicySettings` (`GameVersionContracts.cs:72`) | `rl game update policy` | `rl settings get game-updates.strict` after write |

## Accounts and identities

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Provide login | `IAccountProvider` (`Accounts/ProviderContracts.cs:166`), `AddAccountProvider` (`ModuleContracts.cs:191`) | module account commands (`rl <root> --help`) | provider test with fake challenge; `rl overview` lists provider |
| Consume account material | `IAccountDirectory`, `IAccountSessionBroker`, `AccountSessionLease` (`rook/src/Re.Accounts/Directory.cs:7,82`, `SessionMaterials.cs:46`); guest-safe `IAccountLaunchWorkflow`/`AccountLaunchMaterials` (`Re.Application/Launching/AccountLaunchMaterials.cs`) | `rl overview`; module selection/launch commands | lease scope/disposal/placeholder test; only `Secret: false` visible facts reach guests; no token in `--json` |
| Offline identity | `IOfflineIdentities` (`Accounts/OfflineIdentityContracts.cs:16`) | module offline profile commands | stable UUID on re-ensure |

## Content and mods

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Desired content plan/apply | `IContentGame`, `IContentApply`, `IContentEdit` (`Product/ContentContracts.cs:220,369,388`) | `rl content list\|show\|plan\|install\|status\|diff\|deploy\|verify\|enable\|disable\|order\|sort\|search\|purge\|ingest` | temp-instance journey; `rl content status --json` |
| Archive/collection installs | `IContentInstaller` (`ContentInstallerContracts.cs:96`), collection contracts | `rl content archive plan\|apply\|fomod\|fomod-apply`, `rl content collection plan\|apply` | mapped-archive fixture; conflict report before apply |
| Durable downloads | `ContentDownloadQueue` (`Re.GameKit/ContentDownloadQueue.cs`) behind `IContentDownloadOperations` (`Re.Cli.App/ContentDownloadProductPlugin.cs`) | `rl content download enqueue\|list\|run\|run-all\|pause\|resume\|cancel` | interrupted fixture resumes; `rl journal show` |
| Deployment state/conflicts | `IContentDeployment`, `IContentDeploymentIngest` (`ContentDeploymentContracts.cs:308,326`) | `rl content deploy\|verify\|conflicts` | deploy/ingest round-trip on temp root |
| Managed content updates | `IContentUpdate`, `IContentUpdateGate`, `IContentUpdatePolicySettings` (`ContentUpdateContracts.cs:162,174`) | `rl content update list\|policy\|apply\|run` | policy gate test; `rl content update list --json` |

## Saves, backups and captures

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Snapshot/restore saves | `ISaveGame` (`Product/SaveContracts.cs:129`); platform owns capture, manifest, confinement | `rl saves create\|list\|restore\|delete` | snapshot/restore temp test; manifest lists snapshot |
| Back up user content | `IBackupGame` (`Product/BackupContracts.cs:67`); platform owns archive/digest | `rl backup create\|list\|restore` | archive/restore test; restore refuses unrelated digest |
| Publish captures | `ICaptureSource` (`Product/CaptureContracts.cs:74`) | `rl captures list\|open\|share` | capture source test; `rl captures list --json` |

## Library and playtime

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Unified library card | `IGameStatusRegistry` read by `LibraryCatalog` (`rook-modules/modules/Re.Module.Library/LibraryCatalog.cs:86`) | `rl library list\|show\|organize\|play\|running\|sessions\|stop` | `rl library list --json` contains game id |
| Record play time | `IPlayStats` (`Product/PlayStats.cs:183`) + `PlayDescriptor` on `LaunchDescription` (`Verbs.cs:207`) | `rl stats summary\|game\|sessions\|current\|export\|repair\|clear` | supervised launch test updates ledger; `rl stats game --json` |

## Netplay and servers

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Host/join co-op | `INetplayGame`, `NetplayGameRegistry` (`NetplayContracts.cs:8,37`) | `rl party host\|join\|status\|leave\|approve\|deny\|kick` | adapter test with fake host; invite carries game id |
| Browse servers | `IServerBrowser`, `ServerBrowserRegistry` (`Product/ServerBrowserContracts.cs:41`) | `rl servers` | bounded fake list; source failure degrades to warning |

## Sharing

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Share profile/modpack | `IShareGame` (`Product/SharingContracts.cs:254`), `AddShareGame` (`ModuleContracts.cs:198`); platform owns codec/revisions/custody | `rl share list\|targets\|show\|create\|code\|preview\|import\|update\|sync\|policy` | capture/import round-trip; preview does not write |

## Settings, secrets and consent

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Read/write product settings | `ISettingsService` (`Re.Product/ProductSettings.cs:64`) | `rl settings list\|get\|set` | `rl settings get <key>` after `set`; JSON returns stored value |
| Declared module settings only | manifest `settings` allowlist; `ModuleOptions.WithSettings`/`Setting` (`ModuleContracts.cs:125,142`) | `rl module show <id>` lists names; `rl doctor` reports configuration | undeclared read throws; no value printed |
| Secrets at process boundary | `ISecretVault` (`rook-core/src/Re.Abi/Secrets.cs`), `AccountSessionLease`, `LaunchDescription.Secrets` (`Verbs.cs:207`) | no direct route; `rl doctor` reports `set`/`not set` | `ISecretVaultDoctorProbe`; grep `--json` for literal absence |
| Typed consent | `ParamEffect` (`Re.Contracts.Commands/Declarations.cs:9`) + handler refusal | `--allow-launch`, `--allow-download`, `--allow-network`, `--allow-sources`, `--yes` | refusal test without flag; typed code plus `Next` |

## Processes, daemon and logs

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Supervise process | `IProcessSessions`, `IProcessSession`, `IProcessQuery` (`Platform/PlatformContracts.cs:150,168`); launches use kernel starter | `rl session list\|show\|logs\|stop` | fake process test proves capture, censoring, stop |
| Durable background work | `AddDaemonHandler` (`ModuleContracts.cs:207`), `SubmitSpec`/`SubmitResolution` (`Application/SubmitContracts.cs:5,12`) | `rl daemon start\|status\|stop\|cancel\|probe`, `rl ops list`, `rl attach` | submit/cancel test; `rl daemon status`, `rl ops list --json` |
| Profile logs | daemon/session log roots from native dev module | `tools/rook logs`, `tools/rook dev <dir> -- --json commands` | missing log is successful `no log` |

## Java runtimes

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Inspect executable | `IJavaRuntimeProbe`, `JavaRuntimeInfo` (`Platform/PlatformContracts.cs:87,96`) | game-contributed, e.g. `rl minecraft java list\|doctor` (`rook-games/games/minecraft/.../JavaCommands.cs`) | probe test with fake executable; `rl doctor` reports `java-runtime` |
| Provision runtime | `JavaRuntimeProvisioner` (`Re.GameKit/JavaRuntimeProvisioner.cs:39`), `IJavaOperations` (`Product/ProductContracts.cs:25`) | game-contributed `java install\|select\|list\|doctor` | fake download/install test; `rl minecraft java doctor --json` |

## Steam

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Discover/card Steam apps | `SteamModule` (`rook-modules/modules/Re.Module.Steam/SteamModule.cs:13`), `SteamGameStatus : IGameStatus, IExternalStoreGame`, `SteamGameStatusProvider` | `rl steam list\|status\|workshop\|workshop download\|install\|play\|doctor` | `rl steam doctor`, then `rl status` lists app |
| Hand install/launch to Steam | `IExternalStoreGame` (`BackupContracts.cs:56`); store owns handoff | `rl steam install`, `rl steam play` | command test proves handoff + typed refusal without Steam |

## Commands and UI surface

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Declare command | `[Command]` + `ProductCommand<,>` (`CommandRegistration.cs`, `Product/ProductContracts.cs:145`) | `rl <root> <command> --help` | `rl --json commands` lists route/params |
| Group/order surface | `ModuleCommandGroup` (`ModuleContracts.cs:88`) | `rl <root> --help`, `rl commands` | root equals command id root |
| Typed/fetchable results | `ProductCommandResult` (`ProductContracts.cs:69`), `IFetchPresentable` (`Product/FetchPresentation.cs:212`) | `rl --json <route>`, then fetch route | JSON payload/schema; fetch returns bounded page |

## Desktop surfaces and game workspace

Rules for module authors: [`desktop-reuse.md`](../skills/rook-module-design/references/desktop-reuse.md)
and canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist).
The host owns layout, navigation, focus, consent, theme and operation feedback; modules supply declared
data first and add native `Rook.Desktop.Sdk` views only for specialized interaction.

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Data-only module screen, links, groups, status | `IModuleSurfaceProvider` (`ReadAsync`/`EditAsync`), `ModuleSurface`/`SurfaceSection`/`SurfaceItem`/`SurfaceMount`/`SurfaceSlots`/`SurfaceGlyph`, `IModuleSurfaceRegistry` (`rook/src/Re.Module.Contracts/Product/SurfaceContracts.cs`); `IDesktopNavigationStatus` (`Badge`, `IsBusy`) (`rook/apps/desktop/Rook.Desktop.Sdk/DesktopSurface.cs`) | `rl module check <dir> --tests --load`; daemon `ISurfaceApi` (desktop); `tools/rook map desktop` | `ModuleTestHost` surface read/edit; data screen renders with no Desktop assembly; sidebar badge/activity mirrors only while the route is active |
| Bounded form / private exchange | `SurfaceForm`, `ISurfaceFormProvider.SubmitAsync`, `ISurfaceExchangeProvider.Exchanges`/`ExchangeAsync`, `SurfaceFormRequest`/`SurfaceExchangeRequest`/`SurfaceExchangeResult`, `SurfaceFormEffects` (`SurfaceContracts.cs`); `ISurfaceFormApi`/`ISurfaceExchangeApi` (`rook/src/Re.Product/Api/SurfaceFormContracts.cs`, `SurfaceExchangeContracts.cs`) | daemon `ISurfaceFormApi`/`ISurfaceExchangeApi` only (no CLI command) | stale revision and missing consent refuse before provider effect; read-only exchange returns direct result; effectful exchange requires reviewed plan + `ConsentGrant` |
| Game workspace layout, terms, branding, targets | `GameCapabilities.Workspace` (`GameWorkspaceLayout`, `GameWorkspacePage`, `GameShelfStyle`, `GameEmblemStyle`, `GameTargetGrouping`, `GameCreationField`, `GameArchiveImport`) (`rook/src/Re.Module.Contracts/Product/GameWorkspaceLayout.cs`); `GameCapabilities` (`LauncherContract.cs`); `GameBranding`/`GameLettering` (`GameStatus.cs`); `GameTarget`/`GameTargetRules`/`IGameTargetLifecycle` (`GameTargets.cs`) | `rl overview`, `rl status`, `rl targets list\|create\|use\|delete`, game target commands | Desktop and Play use one target projection; headless workspace/`ModuleTestHost` check; no host branch on game id |
| In-page target add sources | `IDesktopTargetCatalog.OpenCatalog` -> `DesktopTargetCatalog(Sources, Search, Create)` + `DesktopTargetHit`/`DesktopTargetRequest` (`rook/apps/desktop/Rook.Desktop.Sdk/DesktopTargetCatalog.cs`); `GameWorkspaceLayout.CreateFields`/`Import` | desktop Add flow (no CLI command) | sources render once in-page (rail/selector); Back sits with page tools; `DesktopTargetHit.Id` is opaque provider project id; discovery local, network/create only after gesture |
| Ordinary launch and consent | `LaunchCommand`/`LaunchPlanView`/`LaunchOutcome` (`rook/src/Re.Product/Api/OverviewAndGamesContracts.cs`); direct ordinary path (`OrdinaryLaunch` over `PlanApproval.Confirm`, `rook/apps/desktop/Rook.Desktop.App/ViewModels/ShellWindowViewModel.QuickPlay.cs`); policy (`rook/apps/desktop/Rook.Desktop.Core/Consent/SimpleConsentPolicy.cs`) | `rl launch`, game play/plan commands (`--allow-launch`, `--json`) | ordinary launch starts in one click while submitting plan-bound consent; extra effect/diagnostic/override shows host consent; no module plan review |
| Shared content manager reuse | `IContentGame`/`IContentApply`/`IContentEdit`, `ContentProfile`/`ContentEntry`/`ContentCategory`/`ContentCatalog`/`ContentPackage`/`ContentPackageDependency`/`ContentSelection`/`ContentPlanRequest`/`ContentEditView` (`rook/src/Re.Module.Contracts/Product/ContentContracts.cs`), `IContentUpdate` (`rook/src/Re.Module.Contracts/Product/ContentUpdateContracts.cs`); `ContentPlanCommand`/`ContentApplyCommand`/`ContentPlanView` (`rook/src/Re.Product/Api/ContentContracts.cs`); `ContentEntry.Facts["catalogId"]` | `rl content list\|search\|plan\|show\|install\|enable\|disable\|order\|sort\|update`; daemon `IContentApi` | installed state matches by kind + provider project id; plan closure/conflicts come from shared manager; no module content store, queue or custom progress |
| Operations with game and target ids | `AddDaemonHandler` + `SubmitSpec`/`SubmitResolution` (`rook/src/Re.Module.Contracts/Application/SubmitContracts.cs`), `OperationProgress` (`rook/src/Re.Module.Contracts/Application/OperationModels.cs`); `OperationHandle<T>`/`OperationOutcome<T>` (`rook/src/Re.Product/Api/ApplicationApiContracts.cs`); `OperationSummary(GameId, TargetId, ModuleId)`; host `OperationBoard`/`OperationSession` (`rook/apps/desktop/Rook.Desktop.Core/Operations/`) | `rl ops list`, `rl attach <op>`; daemon `IOperationsApi` (`QueryOperationsAsync`, `WatchOperationAsync`, `AnswerPromptAsync`, `CancelOperationAsync`) | typed command/operation carries `GameId`/`TargetId`; board tracks progress, prompts and terminal outcome; no module dock/progress infrastructure |
| Shared controls and Desktop SDK | `Respect.Avalonia.UI` `PageHeader`/`PageToolbar`/`PageTab`/`DetailCard`/`ActionRow`/`NavigationItem`/`Glyph`/`GlyphKind`/`SelectionMarker`/`RespectMotion`/`MotionTrack` + `Theme.axaml` (`rook/apps/desktop/Respect.Avalonia.UI/`); `Rook.Desktop.Sdk` `IDesktopSurface`/`DesktopSurfaceContext`/`IDesktopGameTab`/`IDesktopPlacements`/`IDesktopDestination`/`DesktopMenu`/`GameArtwork`/`GameWordmark` (`rook/apps/desktop/Rook.Desktop.Sdk/`); `desktop.json` + `DesktopRoot` template | build-time only: `Desktop/` project references `Rook.Desktop.Sdk` + `Respect.Avalonia.UI` (no `Rook.Desktop.App`) | compile with no App reference; check controls in `Respect.Avalonia.UI.Gallery` and screens in the live launcher (`rook/workspace/dev.sh`); shared extraction only after two real consumers |

## Registry, packaging and signing

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Check/pack/verify | loader/manifest; `ModulePackagingPolicy` (`Re.Modules/ModulePackagingPolicy.cs`) | `rl module check <dir> --tests --load`, `rl module pack <dir>`, `rl module verify <archive>` | unsigned archive reproducible; signed verifies `--trust-mode pinned` |
| Check child registry | `ModuleRegistryChecker` (`Re.Modules/ModuleRegistryChecker.cs`) | `rl module registry check <dir>`, `rl dev registry check <dir>`, `tools/rook registry verify <dir>` | one tampered entry fails; clean passes |
| Sign/trust | `ModuleTrustAudit` (`Re.Modules/ModuleTrustAudit.cs`), manifest signature fields | `rl module pack --key <pem>`, `rl module trust accept`, `rl module audit` | key rotation test; `rl module audit --json` reports signer |
| Prove external path | packaged `sdk-feed/` only | `RL_BINARY=<rl> RL_SDK_FEED=<feed> ./tests/external.sh` | prints `EXTERNAL GREEN`; see [`EXTERNAL.md`](EXTERNAL.md) |

## Proof ladder

| Rung | Command | Proves |
|---|---|---|
| Conformance | `rl module check <dir> --tests` | Manifest, build, tests, entry/dependency ABI |
| Load | `rl module check <dir> --tests --load` | Structural entry metadata check; no assembly load or module code execution |
| Host journey | `tools/rook dev <dir> -- --json commands`, then module route with `--json` | Module loads in isolated root; commands/status respond |
| Package | `rl module pack <dir>` | Publish, strip, provenance, archive layout |
| Compat | `tools/rook compat <dir>` | Manifest against running host contract/schema/platform |
| Audit | `tools/rook audit <dir>` | Source policy, check, pack, verify, registry in one scorecard |
| External | `tests/external.sh` | Package-only author path with contract-5 `rl` + SDK feed |
| Repository | owning repo gate | Whole repository contract, once after last edit |

A skipped rung names why. A green unit test is not a live install or launch claim. Contract details:
[`COMPATIBILITY.md`](COMPATIBILITY.md); release policy: [`RELEASE.md`](RELEASE.md); skills index:
[`../skills/README.md`](../skills/README.md).
