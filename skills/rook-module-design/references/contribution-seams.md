# Contribution seams (contract 5)

Paths under `rook/src/Re.Module.Contracts` unless marked. Capabilities are optional interfaces on the one object registered with `builder.AddGame(...)`; platform discovers by type.

## Entry and registration
```csharp
public interface ILauncherModule { string Id { get; } IReadOnlyList<ModuleCommandGroup> Groups { get; } void Configure(IModuleConfiguration builder); }
public interface IModuleConfiguration {
    ModuleServices Services { get; }
    void AddGame(IGameStatus game); void AddGame(IGameStatus game, PluginId owner);
    void Attach(PluginId plugin, IPluginAttachment attachment);
    void AddAccountProvider(IAccountProvider provider); void AddShareGame(IShareGame game);
    void AddContentSortProvider(IContentSortProvider provider); void AddLaunchExtension(ILaunchExtension extension);
    void AddStoreIntegration(IStoreIntegration integration); void AddPlugin(PluginId id, IPlugin plugin);
    void AddDoctorProbe(IDoctorProbe probe);
    void AddDaemonHandler(string kind, Func<DaemonRequest, CancellationToken, Task<SubmitResolution>> handler);
}
```
No `AddServerBrowser`/`AddNetplayGame`/`AddPartySource`; use seeded registries: `builder.Services.Require<ServerBrowserRegistry>().Add(browser)`, `Require<NetplayGameRegistry>().Register(adapter)`, `Require<IGameStatusRegistry>().AddProvider(provider)`. `AddGame` is for static cards; dynamic sources register `IGameStatusProvider` (direct `Add` during config refused).

| Registry | Seed source | Rule |
|---|---|---|
| `IGameStatusRegistry` | composition/test host | static `AddGame`; dynamic `AddProvider` |
| `AccountProviderRegistry` | composition | `AddAccountProvider`, applied after load |
| `ShareGameRegistry` | composition | `AddShareGame`, applied after load |
| `NetplayGameRegistry` | `ModuleServices` | require and `Register` |
| `ServerBrowserRegistry` | composition | require and `Add` |
| `PartyInviteRegistry` | composition | provider/joiner contributions |

Duplicate id is a diagnostic, not crash; first card wins for `IGameStatus`. `Configure` may run twice (conformance re-runs), so keep idempotent and side-effect free.

## Game card and targets
```csharp
public interface IGameStatus { string Id { get; } string DisplayName { get; } Task<GameStatus> InspectAsync(CancellationToken ct = default); }
public sealed record GameStatus(string Id, string DisplayName, bool Ready, string Summary, IReadOnlyList<ReadinessStep> Steps, string? Next = null)
{
    IReadOnlyList<LauncherInstanceView> Instances { get; init; } IReadOnlyList<GameTarget> Targets { get; init; }
    string? SelectedInstanceId { get; init; } string? SelectedAccountId { get; init; } GameCapabilities Capabilities { get; init; }
    string InstallState { get; init; } string? InstallDetail { get; init; } LauncherGameInstallEvidence? InstallEvidence { get; init; }
    ImageRef? Image { get; init; } GameSubjectRef? SelectedSubject { get; init; } LauncherIdentityView? SelectedIdentity { get; init; }
    LauncherNextCommand? NextCommand { get; init; } IReadOnlyDictionary<string,string> Facts { get; init; }
}
```
`GameCapabilities`: `ContributesInstances`, `UsesAccounts`, `HasMods`, `ManagesInstall`, `ManagesLaunch`, `RequiresCurrentVersion`, `ExternalStore`. Install states: `unknown`, `unavailable`, `not-installed`, `queued`, `installing`, `update-pending`, `installed`, `files-corrupt`. `NextCommand = new LauncherNextCommand("re.product/acme.play", ["--allow-launch"])` renders pasteable command; `Next` is prose compatibility.

```csharp
enum GameTargetKind { Instance, Profile, Global }
enum GameTargetIsolation { Isolated, Switched, GlobalMutation }
new GameTarget(GameId, GameName, Id, Name, Kind, Isolation, Version, ContentCount, Active, Installed: true) {
    Detail = "...", Facts = ..., Capabilities = [GameTargetCapabilities.Content, ...],
    Rules = new GameTargetRules(CanSelect: true, CanCreate: true, CanDelete: true, RequiresClosedGame: false, AllowsAutoApply: false),
    CheckpointSets = ["state"],
}
```
`AllowsAutoApply` is only permission background timer consults. Sharing requires a checkpoint for a `Switched`/`GlobalMutation` target declaring `Backup`; `CheckpointSets` narrows copied content. One install/no instance model -> one `Global` target + `ContentInstanceIds.Single` (`"install"`) as content profile id. `IGameTargetSwitch.SelectTargetAsync` and `IGameTargetLifecycle.Create/DeleteTargetAsync` are mutation seams; `CanSelect: false` refuses `rl targets use`.

## Guest-compatible seams
Use host-owned seams instead of ambient host paths, direct process starts or host-only CLR hooks. Full bounds/policy: [`../../../docs/COMPATIBILITY.md`](../../../docs/COMPATIBILITY.md#guest-seams).
- `ApplicationLaunchRequest.Arguments` — bounded overrides through `LaunchWorkflow` (<=256 args, <=4096 chars each, no control chars).
- `IExternalHandoff.HandoffAsync(ExternalHandoffRequest, ct)` — declared `store-app`/`external-uri` `launchables`; one-shot per-dispatch process consent; URI refuses arguments and blocks local/file/network schemes; store-app executable absolute/allowlisted, regular, outside guest-writable roots, inside granted read root.
- `ISelectedFileAccess` — `StageInputAsync`/`ExportOutputAsync` for one exact selected regular file (2 GiB bound, no links/special); consent from `ParamControl.File`/`Directory` and output `ParamEffect.Write`/`Delete`; CLI paths fully qualified; directory staging remains `IImportStaging`.
- Contract extension points — `IPluginBuilder.DefineExtensionPoint(ExtensionPointContractDeclaration, ExtensionPointPolicy)` + `Contribute(ExtensionPointId, ExtensionContractContribution, ContributionMeta)`; consumers use `IExtensionContractRuntime` (`Resolve`, `TryResolve`, `InvokeAsync`). Bounded opaque strict JSON (descriptor <=16 KiB, request/reply <=48 KiB, host-call envelope <=64 KiB), host ordering/priority/conflict/trust/ownership/status, stable `<pluginId>/<key>` ids, no fixed allowlist; guest ops run in fresh confined worker with outer dispatch consent forwarded. Legacy `DefineExtensionPoint<T>`/`Contribute<T>` in-process only (`guest.legacy-extension-point`). ContractGen schema v2 supports optional `extensionPoints` typed adapters; `exports` is not generic enforcement.
- `IAccountLaunchWorkflow.LaunchAsync(ApplicationLaunchRequest, AccountLaunchMaterialRequest, ct)` (`Re.Application.Launching`) — bounded account id/capability/parameters + distinct placeholder map; host checks selected/authorized account, manifest `capabilities`, launch dispatch consent; injects `LaunchSecretMaterial` placeholders at process boundary, returns only `Secret: false` visible facts, disposes lease. Direct guest broker material/token calls refused.
- `credentials[]` — `usage: "http"` requires `header` + secret-looking manifest `setting` (optional printable-ASCII `prefix`); host resolves `RL_*`/`RELIB_*`, injects per request/redirect hop for granted origins, refuses guest same-name header, never exposes secret; missing required/invalid/overlap fail closed. `usage: launch`/`tool`: secret-looking host `setting` + distinct bounded `placeholder`; launch injects `LaunchSecretMaterial` via approved workflows; tool substitutes/censors at `process-session.start`; `launchable.process-start` injects none.
Supported guest contributions: commands, game/status providers, doctor probes, content-sort, share, netplay, server-browser (including join), launch extensions, plugin attachments, vocabulary, fixed plugin exports. Unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads/documents use host-owned chunked blob staging under 48 KiB/64 KiB envelopes; guest share apply gets host-derived one-shot dispatch consent only for declared source prefixes/launchables; preview gets no process consent.

## Capability interfaces
Async with `CancellationToken` last; every `GameId` equals `IGameStatus.Id`.

| Interface | Members / consent |
|---|---|
| `IContentGame` | `ListProfilesAsync`, `SearchAsync(ContentQuery)`, `ResolveAsync(ContentPlanRequest)` — read + plan only |
| `IContentApply` | `ApplyAsync(ContentApplyRequest, progress, ct)` — `Confirmed`; `AllowDownload` for network; refuse before effect |
| `IContentEdit` | `Edits` view, `SetEnabledAsync`, `ReorderAsync`, `SortAsync` — unsupported throws `ContentCapabilityException` |
| `IContentUpdate` | `CheckAsync(instanceId)`, `ApplyAsync(ContentUpdateApplyRequest, progress)` — policy/window |
| `IGameUpdate` | `RequiresCurrentVersion`, `CheckAsync`, `ApplyAsync(GameUpdateRequest, progress)` — `Confirmed`; `AllowDownload`; store-owned refuses `game-update.not-owned` |
| `IGameVerify` | `VerifyAsync`, `RepairAsync(GameRepairRequest, progress)` — read-only verify; repair found files; `AllowDownload` |
| `IGameVersions` | `ListAsync(instanceId)` — empty list honest |
| `IGameLaunchGate` | `PrepareLaunchAsync(gameId, instanceId)` — composes content policy + mandatory update |
| `ISaveGame` | `ListAsync`, `GetAsync(instanceId)` — absolute roots; platform owns snapshots |
| `IBackupGame` | `DescribeBackupAsync`, `RestoreAsync(BackupRestoreContext)` — platform owns archive/digests; game re-fetches remote |
| `IDiagnostics` | `ListSourcesAsync`, `DiagnoseAsync(DiagnosticRequest)` — bounded reads, redact, no write/network |
| `ICaptureSource` | `ListRootsAsync(CaptureSourceRequest)` — metadata only; suffixes, no reparse points |
| `IShareGame` | `ListTargetsAsync`, `CaptureAsync`, `PreviewAsync`, `ApplyAsync`, `FingerprintAsync` — preview read-only; apply honors grants; checkpoint mutation |
| `IGameStatusProvider` | `ListAsync(ct)` — cheap local read; registry re-queries |
| `INetplayGame` | `DiscoverHostAsync`, `LaunchJoinAsync(instance, host, port, context, ct)` — provider owns tunnel/invite |
| `IServerBrowser` | `ListAsync(ServerBrowserQuery)` — read-only, no install/launch |
| `IAccountProvider` | `Id`, `DisplayName`, `Capabilities`, `LoginAsync`, `RefreshAsync` — challenge prompts only; no env credentials |
| `IExternalStoreGame` | `ExternalStore` — marks store-owned backup omission expected |

Open in source: `ContentProfile`/`ContentEntry`/`ContentPlanRequest`/`ContentResolution`/`ContentApplyRequest`/`ContentApplyResult`/`ContentApplyStages`/`ContentErrorCodes` (`Product/ContentContracts.cs`); `SaveSet`/`SaveRoot`/`SaveSnapshot` (`Product/SaveContracts.cs`); `BackupSet`/`BackupItem`/`BackupContentClass` (`Product/BackupContracts.cs`); `DiagnosticSource`/`DiagnosticFinding`/`DiagnosticReport` (`Product/DiagnosticContracts.cs`); `CaptureRoot` (`Product/CaptureContracts.cs`); `ShareLocalTarget`/`ShareCapture`/`SharePreview`/`ShareApplyRequest` (`Product/SharingContracts.cs`); `NetplayHostEndpoint`/`NetplayJoinResult`/`NetplayGameRegistry` (`NetplayContracts.cs`); `LauncherServerBrowserView`/`LauncherServerBrowserList` (`Product/ServerBrowserContracts.cs`); `AccountSessionLease`/`AccountSecretMaterial`/`IAccountSessionBroker` (`rook/src/Re.Accounts/`).

## Product commands
```csharp
[Payload(typeof(AcmeStatus))]
[Command("re.product/acme.status", Summary = "Show Acme status", Examples = new[] { "rl acme status" })]
public sealed class StatusCommand(IAcmeOperations service) : ProductCommand<IAcmeOperations, StatusInput>(service, "acme.status");
internal sealed record StatusInput();
```
`[Command]`: `Id`, `Summary`, `Description`, `Examples`, `Stability`, `Execution` (`Standard`/`ReadOnly`/`LongRunning`/`ExternalHandoff`), `Preflight`, `Visibility` (`Normal`/`Hidden`/`Deprecated`). `[Payload(typeof(...))]` declares typed payload. Parameters: `[Argument]`, `[Option]`, `[Flag]`, `[Completer]`, `[Passthrough]`. `ParamEffect` (`Network`, `Process`, `Write`, `Delete`) is surface metadata; `Requires` enforced before handler. Results: `ProductCommandResult(bool Succeeded, IReadOnlyList<ResultField> Fields, object? Payload)` with `Error`, `Refusal(code, message)`, `Failed(ProductError)`; `RichProductResult` adds `PresentationView`; `FetchProductResult` adds `FetchView`.
