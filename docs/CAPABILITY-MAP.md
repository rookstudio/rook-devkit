# Capability map

Status: current · Owner: rook-devkit · Read next: [PLATFORM-MAP.md](PLATFORM-MAP.md), [WORKFLOW.md](WORKFLOW.md)

A task-oriented index from a capability to its seam, command surface and proof. Seams live in the
platform checkouts (`rook`, `rook-core`, `rook-modules`); commands are the installed contract-5 `rl`
surface. Use [`../tools/rook capabilities`](../tools/rook) to confirm what this host actually
declares, and [`PLATFORM-MAP.md`](PLATFORM-MAP.md) for the repository model. The proof ladder is in
[`WORKFLOW.md`](WORKFLOW.md) Phase 5; this page only names the narrow command per capability.

**Reading a row:** *Seam* is what the module implements or consumes. *Commands* are routes the
installed host may expose (an optional module contributes some). *Proof* is the smallest check that
can falsify the claim. Never cite a seam you have not opened; `rl module check --tests --load` and
the owning gate remain authoritative.

## Module lifecycle and discovery

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Scaffold a game or extension | `ModuleTemplate` (`rook/src/Re.Modules/ModuleTemplate.cs`) | `rl module new <Id> --template game\|extension` | `rl module check <dir> --tests` |
| Discover and admit a module | `LauncherModuleLoader` (`rook/src/Re.Modules/LauncherModuleLoader.cs`), `ModuleManifestReader` (`ModuleManifest.cs`) | `rl module list --details`, `rl module show <id>`, `rl module audit` | `rl module check <dir> --tests --load` |
| Declare command roots | `ILauncherModule.Groups` + `ModuleCommandGroup` (`rook/src/Re.Module.Contracts/ModuleContracts.cs:88,163`) | `rl commands`, `rl <root> --help` | `rl --json commands` has every declared root |
| Build/test a source tree | manifest reader, ABI check, generated tests | `rl module check <dir> --tests`, `tools/rook check <dir>` | non-zero on manifest, build, test or ABI drift |
| Diagnose environment and loading | `IDoctorProbe` (`rook/src/Re.Module.Contracts/Application/Doctor/DoctorProbeContracts.cs`) | `rl doctor`, `tools/rook doctor`, `tools/rook logs` | one action per finding; no crash on an empty module root |

## Games: status, install, launch

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Project one game card | `IGameStatus` + `AddGame` (`rook/src/Re.Module.Contracts/Product/GameStatus.cs:13`, `ModuleContracts.cs:185`); live sources use `IGameStatusProvider` | `rl status`, `rl overview`, `rl list`, `rl kinds` | `ModuleTestHost` status test; `tools/rook dev <dir> -- --json status` |
| Plan and apply game files | `IReconcilable` (`rook-core/src/Re.Vocab.Core/Verbs.cs:326`) through `ReconciliationWorkflow` (`rook/src/Re.Application/Reconciliation/ReconciliationWorkflow.cs:11`) | `rl plan show`, `rl plan apply` | plan/journal test with a fake fetcher; `rl journal show` |
| Start a game | `ILaunchable` + `LaunchDescription` (`Verbs.cs:149,207`) approved by `LaunchWorkflow` (`rook/src/Re.Application/Launching/LaunchWorkflow.cs`) | `rl launch`, `rl status` (typed next command) | launch-flow test with a fake `IProcessStarter`; `rl journal show`, `rl session logs` |
| Manage targets and checkpoints | `IGameTargetRegistry`, `IGameTargetLifecycle`, `IGameTargetSwitch`, `IGameTargetCheckpoints` (`rook/src/Re.Module.Contracts/Product/GameTargets.cs`) | `rl targets list\|create\|use\|delete\|checkpoint\|checkpoints\|restore` | target lifecycle test; `rl targets list --json` |
| Observe a running session | `IProcessSessions` (`rook/src/Re.Module.Contracts/Platform/PlatformContracts.cs:168`) | `rl session list\|show\|logs\|stop`, `rl attach` | session log tail after a fake run |

## Games: versions, update, verify

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| List installable versions | `IGameVersions` (`rook/src/Re.Module.Contracts/Product/GameVersionContracts.cs:23`) | `rl game versions list` | `rl --json game versions list` matches the manifest ids |
| Check and apply install updates | `IGameUpdate`, `IGameUpdateGate` (`rook/src/Re.Module.Contracts/Product/GameUpdateContracts.cs:135,233`) | `rl game update check\|apply\|list\|policy` | update workflow test with a fake source; `rl game update check --json` |
| Verify or repair one install | `IGameVerify` (`GameUpdateContracts.cs:200`) | `rl game verify`, `rl game repair`, `rl diagnose` | tampered-file fixture fails verify; repair restores it |
| Apply revision 3 policy | `IGameUpdatePolicySettings` (`GameVersionContracts.cs:72`) | `rl game update policy` | `rl settings get game-updates.strict` after a write |

## Accounts and identities

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Provide a login | `IAccountProvider` (`rook/src/Re.Module.Contracts/Accounts/ProviderContracts.cs:166`), `AddAccountProvider` (`ModuleContracts.cs:191`) | module-contributed account commands (`rl <root> --help`) | provider test with a fake challenge; `rl overview` lists the provider |
| Consume account material | `IAccountDirectory`, `IAccountSessionBroker`, `AccountSessionLease` (`rook/src/Re.Accounts/Directory.cs:7,82`, `SessionMaterials.cs:46`), and the guest-safe `IAccountLaunchWorkflow` / `AccountLaunchMaterials` seam (`rook/src/Re.Application/Launching/AccountLaunchMaterials.cs`) | `rl overview`; module-contributed account selection and launches | lease test proves scope/disposal and placeholder mapping; only explicitly `Secret: false` visible facts reach a guest; no token in `--json` |
| Use an offline identity | `IOfflineIdentities` (`rook/src/Re.Module.Contracts/Accounts/OfflineIdentityContracts.cs:16`) | module-contributed offline profile commands | identity test proves stable UUID on re-ensure |

## Content and mods

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Desired content, plan and apply | `IContentGame`, `IContentApply`, `IContentEdit` (`rook/src/Re.Module.Contracts/Product/ContentContracts.cs:220,369,388`) | `rl content list\|show\|plan\|install\|status\|diff\|deploy\|verify\|enable\|disable\|order\|sort\|search\|purge\|ingest` | temp-instance content journey; `rl content status --json` |
| Archive and collection installs | `IContentInstaller` (`ContentInstallerContracts.cs:96`), collection contracts | `rl content archive plan\|apply\|fomod\|fomod-apply`, `rl content collection plan\|apply` | mapped-archive fixture; conflict report before apply |
| Durable downloads | `ContentDownloadQueue` (`rook/src/Re.GameKit/ContentDownloadQueue.cs`) behind `IContentDownloadOperations` (`rook/src/Re.Cli.App/ContentDownloadProductPlugin.cs`) | `rl content download enqueue\|list\|run\|run-all\|pause\|resume\|cancel` | interrupted-download fixture resumes; `rl journal show` |
| Deployment state and conflicts | `IContentDeployment`, `IContentDeploymentIngest` (`ContentDeploymentContracts.cs:308,326`) | `rl content deploy\|verify\|conflicts` | deploy/ingest round-trip on a temp root |
| Managed content updates | `IContentUpdate`, `IContentUpdateGate`, `IContentUpdatePolicySettings` (`ContentUpdateContracts.cs:162,174`) | `rl content update list\|policy\|apply\|run` | policy gate test; `rl content update list --json` |

## Saves, backups and captures

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Snapshot and restore saves | `ISaveGame` (`rook/src/Re.Module.Contracts/Product/SaveContracts.cs:129`); the platform owns capture, manifest and confinement | `rl saves create\|list\|restore\|delete` | snapshot/restore test on a temp instance; manifest lists the snapshot |
| Back up user content | `IBackupGame` (`rook/src/Re.Module.Contracts/Product/BackupContracts.cs:67`); platform owns archive and digest | `rl backup create\|list\|restore` | archive/restore test; restore refuses an unrelated digest |
| Publish captures | `ICaptureSource` (`rook/src/Re.Module.Contracts/Product/CaptureContracts.cs:74`) | `rl captures list\|open\|share` | capture source test; `rl captures list --json` |

## Library and playtime

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Unified library card | `IGameStatusRegistry` read by `LibraryCatalog` (`rook-modules/modules/Re.Module.Library/LibraryCatalog.cs:86`) | `rl library list\|show\|organize\|play\|running\|sessions\|stop` | `rl library list --json` contains the game id |
| Record play time | `IPlayStats` (`rook/src/Re.Module.Contracts/Product/PlayStats.cs:183`) + `PlayDescriptor` on `LaunchDescription` (`Verbs.cs:207`) | `rl stats summary\|game\|sessions\|current\|export\|repair\|clear` | supervised launch test updates the ledger; `rl stats game --json` |

## Netplay and servers

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Host or join co-op | `INetplayGame` and `NetplayGameRegistry` (`rook/src/Re.Module.Contracts/NetplayContracts.cs:8,37`) | `rl party host\|join\|status\|leave\|approve\|deny\|kick` | adapter test with a fake host endpoint; invite carries the game id |
| Browse game servers | `IServerBrowser` and `ServerBrowserRegistry` (`rook/src/Re.Module.Contracts/Product/ServerBrowserContracts.cs:41`) | `rl servers` | bounded fake list; a source failure degrades to a warning |

## Sharing

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Share a profile or modpack | `IShareGame` (`rook/src/Re.Module.Contracts/Product/SharingContracts.cs:254`), `AddShareGame` (`ModuleContracts.cs:198`); platform owns codec, revisions, custody | `rl share list\|targets\|show\|create\|code\|preview\|import\|update\|sync\|policy` | capture/import round-trip test; preview does not write |

## Settings, secrets and consent

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Read/write product settings | `ISettingsService` (`rook/src/Re.Product/ProductSettings.cs:64`) | `rl settings list\|get\|set` | `rl settings get <key>` after `set`; `rl --json settings get` returns the stored value |
| Read only declared module settings | manifest `settings` allowlist; `ModuleOptions.WithSettings`/`Setting` (`ModuleContracts.cs:125,142`) | `rl module show <id>` lists declared names; `rl doctor` reports configuration state | a test proves an undeclared read throws; no value is printed |
| Keep secrets at the process boundary | `ISecretVault` (`rook-core/src/Re.Abi/Secrets.cs`), `AccountSessionLease`, `LaunchDescription.Secrets` (`Verbs.cs:207`) | no direct route; `rl doctor` reports only `set`/`not set` | `ISecretVaultDoctorProbe`; grep the `--json` envelope for the literal absent |
| Typed consent | `ParamEffect` (`rook-core/src/Re.Contracts.Commands/Declarations.cs:9`) + handler refusal | `--allow-launch`, `--allow-download`, `--allow-network`, `--allow-sources`, `--yes` | refusal test without the flag; typed code plus `Next` |

## Processes, daemon and logs

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Supervise a module process | `IProcessSessions`, `IProcessSession`, `IProcessQuery` (`rook/src/Re.Module.Contracts/Platform/PlatformContracts.cs:150,168`); launches use the kernel starter | `rl session list\|show\|logs\|stop` | fake process test proves capture, censoring and stop |
| Run durable background work | `AddDaemonHandler` (`ModuleContracts.cs:207`), `SubmitSpec`/`SubmitResolution` (`Application/SubmitContracts.cs:5,12`) | `rl daemon start\|status\|stop\|cancel\|probe`, `rl ops list`, `rl attach` | submit/cancel test; `rl daemon status` and `rl ops list --json` |
| Read profile logs | daemon/session log roots exposed by the native dev module | `tools/rook logs`, `tools/rook dev <dir> -- --json commands` | missing log is a successful `no log` result |

## Java runtimes

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Inspect an executable | `IJavaRuntimeProbe`, `JavaRuntimeInfo` (`rook/src/Re.Module.Contracts/Platform/PlatformContracts.cs:87,96`) | game-contributed, for example `rl minecraft java list\|doctor` (`rook-games/games/minecraft/modules/Re.Module.Minecraft/JavaCommands.cs`) | probe test with a fake executable; `rl doctor` reports `java-runtime` findings |
| Provision a managed runtime | `JavaRuntimeProvisioner` (`rook/src/Re.GameKit/JavaRuntimeProvisioner.cs:39`), `IJavaOperations` (`rook/src/Re.Module.Contracts/Product/ProductContracts.cs:25`) | game-contributed `java install\|select\|list\|doctor` | fake download/install test; `rl minecraft java doctor --json` |

## Steam

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Discover and card Steam apps | `SteamModule` (`rook-modules/modules/Re.Module.Steam/SteamModule.cs:13`), `SteamGameStatus : IGameStatus, IExternalStoreGame`, `SteamGameStatusProvider` | `rl steam list\|status\|workshop\|workshop download\|install\|play\|doctor` | `rl steam doctor`, then `rl status` lists the app |
| Hand install/launch to Steam | `IExternalStoreGame` (`BackupContracts.cs:56`); the store owns the handoff | `rl steam install`, `rl steam play` | command test proves the handoff and a typed refusal without Steam |

## Commands and UI surface

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Declare a command | `[Command]` + `ProductCommand<,>` (`rook/src/Re.Module.Contracts/CommandRegistration.cs`, `Product/ProductContracts.cs:145`) | `rl <root> <command> --help` | `rl --json commands` lists the route and params |
| Group and order a surface | `ModuleCommandGroup` (`ModuleContracts.cs:88`) | `rl <root> --help`, `rl commands` | root equals the command id root |
| Typed and fetchable results | `ProductCommandResult` (`ProductContracts.cs:69`), `IFetchPresentable` (`Product/FetchPresentation.cs:212`) | `rl --json <route>`, then the fetch route | JSON payload/schema; fetch returns a bounded page |

## Registry, packaging and signing

| Task | Seam (source) | Commands | Proof |
|---|---|---|---|
| Check, pack and verify | `LauncherModuleLoader`/manifest reader; packaging policy (`rook/src/Re.Modules/ModulePackagingPolicy.cs`) | `rl module check <dir> --tests --load`, `rl module pack <dir>`, `rl module verify <archive>` | unsigned archive is reproducible; signed archive verifies under `--trust-mode pinned` |
| Check a child registry | `ModuleRegistryChecker` (`rook/src/Re.Modules/ModuleRegistryChecker.cs`) | `rl module registry check <dir>`, `rl dev registry check <dir>`, `tools/rook registry verify <dir>` | one tampered entry fails; clean tree passes |
| Sign and trust | `ModuleTrustAudit` (`rook/src/Re.Modules/ModuleTrustAudit.cs`), manifest signature fields | `rl module pack --key <pem>`, `rl module trust accept`, `rl module audit` | key rotation test; `rl module audit --json` reports the signer |
| Prove the external author path | packaged `sdk-feed/` only, no source checkout | `RL_BINARY=<rl> RL_SDK_FEED=<feed> ./tests/external.sh` | prints `EXTERNAL GREEN`; see [`EXTERNAL.md`](EXTERNAL.md) |

## Proof ladder

| Rung | Command | Proves |
|---|---|---|
| Conformance | `rl module check <dir> --tests` | Manifest, build, tests, entry/dependency ABI |
| Load | `rl module check <dir> --tests --load` | The structural entry metadata check passes; no assembly is loaded or module code executed |
| Host journey | `tools/rook dev <dir> -- --json commands`, then the module route with `--json` | The module loads in an isolated root and its commands/status respond |
| Package | `rl module pack <dir>` | Publish, strip, provenance and archive layout |
| Compat | `tools/rook compat <dir>` | Manifest against the running host's contract, schema and platform |
| Audit | `tools/rook audit <dir>` | Source policy, check, pack, verify and registry check in one scorecard |
| External | `tests/external.sh` | The package-only author path with only a contract-5 `rl` and its SDK feed |
| Repository | owning repo gate | The whole repository contract, once after the last edit |

A skipped rung names why. A green unit test is not a live install or launch claim. Contract details
and version rules are in [`COMPATIBILITY.md`](COMPATIBILITY.md); release policy is in
[`RELEASE.md`](RELEASE.md). The skills that expand each row are indexed in
[`../skills/README.md`](../skills/README.md).
