# Contribution seams (contract 5)

Exact configuration surfaces and capability interfaces. Paths are in `rook/src/Re.Module.Contracts`
unless marked otherwise. A game implements optional capabilities on the same object registered with
`builder.AddGame(...)`; the platform discovers them by type.

## Entry

```csharp
public interface ILauncherModule
{
    string Id { get; }
    IReadOnlyList<ModuleCommandGroup> Groups { get; }
    void Configure(IModuleConfiguration builder);
}

public interface IModuleConfiguration
{
    ModuleServices Services { get; }
    void AddGame(IGameStatus game);
    void AddGame(IGameStatus game, PluginId owner);
    void Attach(PluginId plugin, IPluginAttachment attachment);
    void AddAccountProvider(IAccountProvider provider);
    void AddShareGame(IShareGame game);
    void AddContentSortProvider(IContentSortProvider provider);
    void AddLaunchExtension(ILaunchExtension extension);
    void AddStoreIntegration(IStoreIntegration integration);
    void AddPlugin(PluginId id, IPlugin plugin);
    void AddDoctorProbe(IDoctorProbe probe);
    void AddDaemonHandler(string kind,
        Func<DaemonRequest, CancellationToken, Task<SubmitResolution>> handler);
}
```

There is no `AddServerBrowser`, `AddNetplayGame` or `AddPartySource`. Use the seeded registries:

```csharp
builder.Services.Require<ServerBrowserRegistry>().Add(browser);
builder.Services.Require<NetplayGameRegistry>().Register(adapter);
builder.Services.Require<IGameStatusRegistry>().AddProvider(provider);
```

`AddGame` is for static game cards. A dynamic source (Steam library, recipe packs) registers an
`IGameStatusProvider`; direct `IGameStatusRegistry.Add` during configuration is refused.

## Game card

```csharp
public interface IGameStatus
{
    string Id { get; }              // eco:<root>
    string DisplayName { get; }
    Task<GameStatus> InspectAsync(CancellationToken ct = default);
}

public sealed record GameStatus(string Id, string DisplayName, bool Ready, string Summary,
    IReadOnlyList<ReadinessStep> Steps, string? Next = null)
{
    IReadOnlyList<LauncherInstanceView> Instances { get; init; }
    IReadOnlyList<GameTarget> Targets { get; init; }
    string? SelectedInstanceId { get; init; }
    string? SelectedAccountId { get; init; }
    GameCapabilities Capabilities { get; init; }
    string InstallState { get; init; }              // LauncherGameInstallState.*
    string? InstallDetail { get; init; }
    LauncherGameInstallEvidence? InstallEvidence { get; init; }
    ImageRef? Image { get; init; }
    GameSubjectRef? SelectedSubject { get; init; }
    LauncherIdentityView? SelectedIdentity { get; init; }
    LauncherNextCommand? NextCommand { get; init; }
    IReadOnlyDictionary<string,string> Facts { get; init; }
}
```

`GameCapabilities`: `ContributesInstances`, `UsesAccounts`, `HasMods`, `ManagesInstall`,
`ManagesLaunch`, `RequiresCurrentVersion`, `ExternalStore`.

Install states: `unknown`, `unavailable`, `not-installed`, `queued`, `installing`,
`update-pending`, `installed`, `files-corrupt`.

`NextCommand = new LauncherNextCommand("re.product/acme.play", ["--allow-launch"])` renders as a
pasteable command; `Next` remains the prose compatibility field.

## Targets

```csharp
enum GameTargetKind { Instance, Profile, Global }
enum GameTargetIsolation { Isolated, Switched, GlobalMutation }

new GameTarget(GameId, GameName, Id, Name, Kind, Isolation,
    Version, ContentCount, Active, Installed: true)
{
    Detail = "...",
    Facts = ...,
    Capabilities = [GameTargetCapabilities.Content, ...],
    Rules = new GameTargetRules(CanSelect: true, CanCreate: true, CanDelete: true,
        RequiresClosedGame: false, AllowsAutoApply: false),
    CheckpointSets = ["state"],
}
```

Rules that matter:

- `AllowsAutoApply` is the only permission the background timer consults.
- Sharing requires a checkpoint for a `Switched` or `GlobalMutation` target that declares
  `Backup`; `CheckpointSets` narrows what is copied.
- A game with one install and no instance model uses one `Global` target and
  `ContentInstanceIds.Single = "install"` as the content profile id.
- `IGameTargetSwitch.SelectTargetAsync` and `IGameTargetLifecycle.Create/DeleteTargetAsync` are the
  mutation seams. A target with `CanSelect: false` refuses `rl targets use` instead of pretending.

## Guest-compatible seams

These host-owned seams work through the guest boundary; use them instead of ambient host paths,
direct process starts or host-only CLR hooks:

- `ApplicationLaunchRequest.Arguments` — optional bounded launch argument overrides through
  `LaunchWorkflow` (<=256 args, <=4096 chars each, no control chars).
- `IExternalHandoff` — `HandoffAsync(ExternalHandoffRequest, ct)` for declared `store-app` and
  `external-uri` `sandbox.grants.json` `launchables`; one-shot per-dispatch process consent;
  URI handoffs refuse arguments and block local/file/network schemes; store-app executables must be
  absolute or host-allowlisted, regular, outside guest-writable roots and inside a granted read root.
- `ISelectedFileAccess` — `StageInputAsync(SelectedFileStageRequest, ct)` and
  `ExportOutputAsync(SelectedFileExportRequest, ct)` for one exact user-selected regular file
  (2 GiB bound, no links/special files); guest consent derives from `ParamControl.File`/`Directory`
  (read exact path) and `ParamEffect.Write`/`Delete` (write exact path); CLI paths must be fully
  qualified. Directory import staging remains `IImportStaging`.
- Contract extension points — `IPluginBuilder.DefineExtensionPoint(ExtensionPointContractDeclaration,
  ExtensionPointPolicy)` and `Contribute(ExtensionPointId, ExtensionContractContribution,
  ContributionMeta)`; consumers use `IExtensionContractRuntime` (`Resolve`, `TryResolve`,
  `InvokeAsync`). Bounded opaque strict JSON (descriptor <=16 KiB, request/reply <=48 KiB,
  host-call envelope <=64 KiB), host-owned ordering/priority/conflict/trust/ownership/status,
  stable `<pluginId>/<key>` contribution ids, no fixed point/operation allowlist. Guest provider
  operations run in a fresh confined worker with the current outer dispatch consent forwarded (never
  minted). Legacy CLR generic extension points (`DefineExtensionPoint<T>`/`Contribute<T>`) remain
  in-process only and guest registration rejects them with `guest.legacy-extension-point`.
  ContractGen schema v2 accepts optional `extensionPoints` declarations and generates typed
  provider/client adapters with payload validation for their named operations; the generic lane
  still carries bounded opaque strict JSON, and `sandbox.grants.json` `exports` is not generic
  contract enforcement.
- Account launch materials — `IAccountLaunchWorkflow.LaunchAsync(ApplicationLaunchRequest,
  AccountLaunchMaterialRequest, ct)` in `Re.Application.Launching`; bounded account id/capability/
  parameters and distinct material-name to placeholder map; host acquires material, injects
  `LaunchSecretMaterial` placeholders at the process boundary, returns only explicitly `Secret:
  false` visible facts, disposes the lease. Guest launch: requires selected/authorized account,
  manifest `capabilities` declaration, launch dispatch consent for `AllowLaunch`; direct guest
  `IAccountSessionBroker.AcquireAsync`/`AcquireMaterialAsync`/`ReadAccessTokenAsync` calls remain
  refused.
- HTTP credential grants — `sandbox.grants.json` `credentials[]` with `usage: "http"` requires
  `header` and a secret-looking host `setting` declared in manifest `settings`, optional
  printable-ASCII `prefix`; host resolves `RL_*`/`RELIB_*`, injects per request/redirect hop only
  for matching granted origins, refuses guest same-name header, never exposes the value; missing
  required/invalid/overlapping fail closed. `usage: launch`/`tool` grants declare a secret-looking
  host `setting` and distinct bounded `placeholder`; launch injects `LaunchSecretMaterial` through
  approved launch workflows (merged with account material), tool substitutes/censors placeholders
  at `process-session.start`, and `launchable.process-start` does not inject credentials.

Guest contribution support: supported are commands, game/status providers, doctor probes,
content-sort, share, netplay, server-browser (including join), launch extensions, plugin
attachments, vocabulary and fixed plugin exports; unsupported are `accountProvider`,
`storeIntegration` and `daemonHandler`. Large share payloads and documents use host-owned chunked
blob staging under the unchanged 48 KiB inner request and 64 KiB host-call envelopes; guest share
apply receives host-derived one-shot dispatch consent only for declared source prefixes and
launchables needed by the approved apply, and preview never receives process consent.

## Capability interfaces

All methods are async unless shown; every one carries `CancellationToken` last. Every `GameId`
must equal `IGameStatus.Id`.

| Interface | Members that matter | Consent / refusal |
|---|---|---|
| `IContentGame` | `ListProfilesAsync`, `SearchAsync(ContentQuery)`, `ResolveAsync(ContentPlanRequest)` | read + plan only |
| `IContentApply` | `ApplyAsync(ContentApplyRequest, IProgress<ContentApplyProgress>?, ct)` | `Confirmed`; `AllowDownload` for network; refuse before effect |
| `IContentEdit` | `Edits` view, `SetEnabledAsync`, `ReorderAsync`, `SortAsync` | declared view only; unsupported method throws `ContentCapabilityException` |
| `IContentUpdate` | `CheckAsync(instanceId)`, `ApplyAsync(ContentUpdateApplyRequest, progress)` | reuses the game's governed mutation; policy/window |
| `IGameUpdate` | `RequiresCurrentVersion`, `CheckAsync`, `ApplyAsync(GameUpdateRequest, progress)` | `Confirmed`; `AllowDownload`; store-owned refuses `game-update.not-owned` |
| `IGameVerify` | `VerifyAsync`, `RepairAsync(GameRepairRequest, progress)` | read-only verify; repair only found files; `AllowDownload` |
| `IGameVersions` | `ListAsync(instanceId)` | empty list is honest |
| `IGameLaunchGate` | `PrepareLaunchAsync(gameId, instanceId)` | composes content policy and mandatory update |
| `ISaveGame` | `ListAsync`, `GetAsync(instanceId)` | declares absolute roots; platform owns snapshots |
| `IBackupGame` | `DescribeBackupAsync`, `RestoreAsync(BackupRestoreContext)` | platform owns archive/digests; game re-fetches remote |
| `IDiagnostics` | `ListSourcesAsync(instanceId)`, `DiagnoseAsync(DiagnosticRequest)` | bounded reads, redact credentials, no writes/network |
| `ICaptureSource` | `ListRootsAsync(CaptureSourceRequest)` | metadata only; suffixes, no reparse points |
| `IShareGame` | `ListTargetsAsync`, `CaptureAsync`, `PreviewAsync`, `ApplyAsync`, `FingerprintAsync` | preview read-only; apply honors grants; checkpoint for mutation |
| `IGameStatusProvider` | `ListAsync(ct)` | cheap local read; registry re-queries every call |
| `INetplayGame` | `DiscoverHostAsync`, `LaunchJoinAsync(instance, host, port, context, ct)` | provider owns tunnel/invite |
| `IServerBrowser` | `ListAsync(ServerBrowserQuery)` | read-only, no install/launch |
| `IAccountProvider` | `Id`, `DisplayName`, `Capabilities`, `LoginAsync`, `RefreshAsync` | challenge prompts only; no env credentials |
| `IExternalStoreGame` | `ExternalStore` | marks a store-owned card's backup omission as expected |

Supporting records worth opening in the source:

- `ContentProfile`, `ContentEntry`, `ContentPlanRequest`, `ContentResolution`, `ContentApplyRequest`,
  `ContentApplyResult`, `ContentApplyStages`, `ContentErrorCodes` -
  `Product/ContentContracts.cs`.
- `SaveSet`, `SaveRoot`, `SaveSnapshot` - `Product/SaveContracts.cs`.
- `BackupSet`, `BackupItem`, `BackupContentClass` - `Product/BackupContracts.cs`.
- `DiagnosticSource`, `DiagnosticFinding`, `DiagnosticReport` - `Product/DiagnosticContracts.cs`.
- `CaptureRoot` - `Product/CaptureContracts.cs`.
- `ShareLocalTarget`, `ShareCapture`, `SharePreview`, `ShareApplyRequest` -
  `Product/SharingContracts.cs`.
- `NetplayHostEndpoint`, `NetplayJoinResult`, `NetplayGameRegistry` - `NetplayContracts.cs`.
- `LauncherServerBrowserView`, `LauncherServerBrowserList` - `Product/ServerBrowserContracts.cs`.
- `AccountSessionLease`, `AccountSecretMaterial`, `IAccountSessionBroker` -
  `rook/src/Re.Accounts/`.

## Product commands

```csharp
[Payload(typeof(AcmeStatus))]
[Command("re.product/acme.status", Summary = "Show Acme status",
    Examples = new[] { "rl acme status" })]
public sealed class StatusCommand(IAcmeOperations service)
    : ProductCommand<IAcmeOperations, StatusInput>(service, "acme.status");

internal sealed record StatusInput();
```

`[Command]` fields: `Id`, `Summary`, `Description`, `Examples`, `Stability`, `Execution`
(`Standard`, `ReadOnly`, `LongRunning`, `ExternalHandoff`), `Preflight`, `Visibility` (`Normal`,
`Hidden`, `Deprecated`). `[Payload(typeof(...))]` declares the typed machine payload.

Parameters: `[Argument]`, `[Option]`, `[Flag]`, `[Completer]`, `[Passthrough]`. `ParamEffect`
(`Network`, `Process`, `Write`, `Delete`) is surface metadata. `Requires` is enforced as a
dependency before the handler runs.

Results: `ProductCommandResult(bool Succeeded, IReadOnlyList<ResultField> Fields, object? Payload)`
with `Error`, `Refusal(code, message)`, `Failed(ProductError)`; `RichProductResult` adds a
`PresentationView`; `FetchProductResult` adds a `FetchView`.

## Loader and registries

| Registry | Seed source | Registration rule |
|---|---|---|
| `IGameStatusRegistry` | composition / test host | static via `AddGame`; dynamic via `AddProvider` |
| `AccountProviderRegistry` | composition | `AddAccountProvider`, applied after load |
| `ShareGameRegistry` | composition | `AddShareGame`, applied after load |
| `NetplayGameRegistry` | `ModuleServices` ctor | require and `Register` |
| `ServerBrowserRegistry` | composition | require and `Add` |
| `PartyInviteRegistry` | composition | provider/joiner contributions |

A duplicate id is a diagnostic, not a crash; the first card wins for `IGameStatus`. A module's
`Configure` may run twice (conformance re-runs it), so configuration must be idempotent and side-effect free.
