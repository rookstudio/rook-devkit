---
name: rook-game-integration
description: Add or repair a compiled Rook game module end to end: manifest, IGameStatus, targets, ecosystem plan and launch, product commands, consent, tests and packaging. Use for new games in rook-games or a third-party game module.
---

# Adding a game to Rook

A compiled game is a self-contained corner: an ecosystem project, a startup module, tests, a
registry entry and a package. The launcher stays game-free. The only mandatory game contribution is
one `IGameStatus` via `builder.AddGame(...)`; install, launch, content, saves, sharing and netplay
are optional interfaces on that same object.

Every game module — official and third-party — uses the same authoring and `IModuleConfiguration`
API: declarative commands and descriptors plus typed host-owned capabilities and operations.
Ungranted third-party modules run in-process by default with the full API; signed
`sandbox.grants.json` opts a module into guest placement and acceptance. Official status changes
admission, trust and placement only, never the module API surface; in-process execution is a host
placement adapter, not a second module model. Privileged effects — launch/process, content deploy,
accounts/session material, HTTP and selected files — stay host-owned for both placements.
`sandbox.grants.json` is a signed capability declaration for guest execution, not a module-selected
mode or authority grant; official and third-party packages are accepted with or without it, and
host consent, admission and placement decide use. Placement is host policy `modules.placement`
(`RL_MODULE_PLACEMENT`), not a module or manifest choice. Official and third-party modules follow
the same grant/no-grant ladder: `official-guest` (default) runs granted modules in the guest when
available and all others in-process; `official-in-process` runs official add-ons in-process
(third-party modules keep the grant/no-grant ladder); `in-process` disables the guest sandbox for
every admitted module; `force-guest` requires signed grants and the guest runtime and refuses
ungranted modules, missing guest runtime and unsandboxed grants with no in-process fallback.
Ungranted third-party modules run in-process with the full `IModuleConfiguration` API; signed
grants opt them into guest placement and acceptance. Account providers, store integrations and
daemon handlers are in-process only. An explicit per-module unsandboxed grant overrides guest
placement for a granted package outside `in-process`/`force-guest`; protected release members stay
in-process and are not grant-eligible; guest placement is Linux x86-64 only, and `force-guest` refuses grants-bearing modules
with no in-process fallback.

Before this skill: `rook-orientation` (mode and repo) and `rook-module-design` (level and seams).
Do not start with code if the game belongs in the recipe family.

## 1. Pick the archetype

| Archetype | Examples | Store / install | Targets | Launch |
|---|---|---|---|---|
| Recipe data pack (stop here) | Valheim, R.E.P.O., 314 generated Thunderstore packs | Steam + pinned BepInEx/MelonLoader | pack profile | Steam or scripted handoff |
| Launcher-managed instances | Minecraft, Hytale, Sunrise | Rook downloads/metadata | `Instance`/`Isolated` | `ILaunchable`, platform process |
| Store-owned with Rook integration files | Terraria, DRG | Steam owns install/update | `Global` or `Profile` | Steam handoff |
| Store-less / native | RimWorld | Discovery, no download | `Global` + `Profile` | Native `ILaunchable` or detached |
| Server-driven client | SS14 | Rook downloads engine/content | one `Global` | in-process loader |
| Externally owned launcher | HoYo titles | External launcher owns everything | none | launcher handoff |

Read `references/archetypes.md` before choosing. The wrong archetype shows up as fake
capabilities: a store-owned game claiming `ManagesInstall`, or a game with no instances publishing
an empty instance list.

**Stop gate for a pack-eligible game.** Run `rl recipe catalog <game>` first. If it lists the game
with a supported family (`bepinex-thunderstore/v1` or `melonloader-thunderstore/v1`), do not create
a compiled module. Use the pack. A compiled module for such a game is a review blocker unless the
brief includes a `PACK-EXCEPTION.md` that names the exact primitive or behavior the closed family
cannot express and why extending the family is not the right fix. Use
`templates/pack-exception.md`; a compiled shell that only adds a typed command surface over the same
pack behavior is not a pack exception.

A pack-eligible game may only have **one** card owner. Do not add a compiled module with the same
`eco:<id>` as an existing recipe pack: the registry keeps the first card and silently hides the
second. If the typed command surface is the only missing behavior, extend the pack runtime or
replace the pack deliberately; do not ship both. See the hybrid note in `references/archetypes.md`.

## 2. Scaffold

```bash
rl module new Acme.Game --output ~/src
```

The launcher writes the project from the published SDK shape: schema 5 (package format 2,
`in-process`, `minHostApi` 5) with `contributes.games`, a command root derived from the module id,
`sandbox.grants.json`, generated conformance tests and a README. The optional
devkit wrapper adds `GAME-BRIEF.md` and `ROOK-FRICTION.md`:

```bash
./tools/rook new-game Acme.Game --output ~/src
```

No source checkout is required. Platform contributors can pass `--source <rook-checkout>` for local
project references; external authors should use the launcher release.

Recommended layout in `rook-games`:

```text
games/<id>/
  src/Re.Eco.<Game>/          domain: discovery, layout, plan, launch, state
  modules/Re.Module.<Game>/   ILauncherModule, IGameStatus, product commands, adapters
  tests/Re.Eco.<Game>.Tests/
  tests/Re.Module.<Game>.Tests/
  registries/<id>/            source.json, modules/<id>.json
  scripts/package-module.sh
  docs/                       live/parity notes when needed
```

For a third-party module outside `rook-games`, keep the same project split if the game has a real
domain; the only difference is packaging and hosting (your own publisher key and registry, install
under `$XDG_DATA_HOME/rook/user-modules`). A one-file module is acceptable only for a trivial
extension. See `rook-packaging-registry`.

## 3. Manifest and identity

`module.json` beside the module csproj, copied to output:

```json
{
  "schemaVersion": 5,
  "packageFormat": 2,
  "kind": "game",
  "distribution": "registry",
  "execution": "in-process",
  "id": "acme",
  "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll",
  "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 5,
  "permissions": [],
  "afterOptional": ["accounts"],
  "settings": ["RELIB_ACME_ROOT"],
  "capabilities": ["acme:instances", "acme:mods", "acme:launch"],
  "contributes": {
    "games": [{ "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }]
  }
}
```

Rules:

- `id` equals `ILauncherModule.Id`, the group root and the directory.
- `assembly` and `entry` must name the real type; `verify` checks the manifest and structural entry
  metadata without loading the assembly.
- Schema 5 is exact and current; schema 1-4 are refused. Package format 2 and signature version 6
  are exact; `execution` accepts only `in-process`. A game declares `contributes.games`, and the
  loader compares the exact id set with `AddGame`. Typed `requires` dependencies are normalized with
  legacy `after`/`afterOptional`.
- `after` is for a hard dependency (a game that cannot even register without accounts). An
  offline-capable game uses `afterOptional: ["accounts"]`.
- `settings` is an allowlist. `ModuleOptions.Setting("X")` throws if `X` is not declared; passing a
  bare environment variable is not the contract.
- `version` drives the assembly version and archive name. Do not set a separate `Version` property.
- Every game module — official and third-party — uses the same authoring and `IModuleConfiguration`
  API; official status changes admission, trust and placement only. The scaffold deliberately ships
  **without** `sandbox.grants.json`: an ungranted module runs in-process with the full API by
  default. Add `sandbox.grants.json` (a signed capability declaration for guest execution, not a
  module-selected mode or authority grant) only when the module is ready for guest placement and
  acceptance. Placement is host policy `modules.placement` (`RL_MODULE_PLACEMENT`):
  `official-guest` default (granted modules -> guest when available; ungranted and guest-unavailable
  -> in-process), `official-in-process` (official add-ons trusted fast path; third-party modules
  keep the grant/no-grant ladder), `in-process` (compatibility escape hatch disabling the guest
  sandbox for every admitted module) or `force-guest` (signed grants and guest runtime required,
  no in-process fallback). Account providers, store integrations and daemon handlers are
  in-process only. An explicit per-module unsandboxed grant overrides guest placement for a granted
  package outside `in-process`/`force-guest`; protected release members stay in-process and are not
  grant-eligible. Guest placement is Linux x86-64 only. Official packages without grants are
  transitional in-process only and not `force-guest` eligible; new/migrated official games must
  ship signed grants and pass guest
  acceptance, and CI covers both placements. Sunrise, SS14, the HoYo family (Genshin, Honkai, HSR,
  ZZZ), RimWorld, Terraria, Minecraft, Hytale and DRG are guest-migrated. Hytale's
  `accounts.hytale` and SS14's `accounts.ss14` account providers are host-trusted components
  inside the single `hytale` and `ss14` game packages (`components.json`), not guest
  contributions; those components are skipped under `force-guest`. DRG's required `drg-codec` pak codec is a host-trusted
  component inside the single `drg` package (`components.json`) using `ExtensionOperationScope`
  for on-disk files; `force-guest` refuses/skips it, so DRG pak operations fail closed there while
  the main guest module still loads. `drg-mint` is an independent optional package contributing
  through `drg/integration@2` without modifying DRG source.

## 4. Module entry

```csharp
using Re.Abi;
using Re.Module.Sdk;
using Re.Product;

[assembly: LauncherModuleContract(ModuleContract.Version)]

namespace Re.Module.Acme;

public sealed class AcmeModule : ILauncherModule
{
    public string Id => "acme";

    public IReadOnlyList<ModuleCommandGroup> Groups =>
    [
        new("acme", "Set up, install and play Acme", 40),
    ];

    public void Configure(IModuleConfiguration builder)
    {
        var services = builder.Services;
        var paths = services.Require<ProductPaths>();
        var store = services.Require<IStore>();
        var workspace = services.Require<KernelWorkspace>();
        var reconciliation = services.Require<ReconciliationWorkflow>();
        var launch = services.Require<LaunchWorkflow>();
        var options = services.Require<ModuleOptions>();

        var game = new AcmeGame(paths, store, options);
        var ecosystem = new AcmePlugin(game);
        var operations = new AcmeOperations(game, launch, reconciliation);

        builder.AddPlugin(AcmePlugin.Id, ecosystem);
        builder.AddPlugin(AcmeProductPlugin.Id,
            new AcmeProductPlugin(operations));
        builder.AddGame(new AcmeGameStatus(game, operations));
        builder.AddDoctorProbe(new AcmeDoctorProbe(game));

        // Optional, only when the game has background work:
        // builder.AddDaemonHandler("acme-install", SubmitAsync);

        // Optional global contributions:
        // builder.AddShareGame(new AcmeShareGame(game));
        // services.Require<NetplayGameRegistry>().Register(new AcmeNetplayGame(game));
        // services.Require<ServerBrowserRegistry>().Add(new AcmeServerBrowser(game));
    }
}
```

Rules:

- Resolve only the services you use with `Require<T>`; use `Find<T>` for optional services.
- `Configure` runs before the plugin host; account/share/game contributions are staged and applied
  only after a successful load.
- Do not write to disk in `Configure`. Conformance re-runs it, and a failed load must not leave
  state.
- Required shared services are seeded by `Re.Cli.App`: `IStore`, `IJobs`, `KernelWorkspace`,
  `ReconciliationWorkflow`, `LaunchWorkflow`, `DaemonGateway`, `HttpClient`, `ModuleOptions`,
  `TimeProvider`, `IPlatformEnvironment`, `IProcessQuery`, `IJavaRuntimeProbe`, account contracts.
- A module-owned service can be published with `services.Provide<T>` for a dependent module.

### Guest seams and contributions

Use the host-owned generic seams; do not branch on sandbox placement or read ambient host paths:

- Launch requests carry optional bounded `Arguments` through `LaunchWorkflow`.
- Use `IExternalHandoff` for declared `store-app` and `external-uri` launchables (one-shot per
  dispatch process consent; target must match signed `sandbox.grants.json` `launchables`; URI
  handoffs refuse arguments and block local/file/network schemes).
- Use `ISelectedFileAccess` for one user-selected file (`StageInputAsync` into a module-writable
  root, `ExportOutputAsync` to an exact selected destination; 2 GiB bound, no links/special files).
  Map paths to `ParamControl.File`/`Directory`; output parameters also need
  `ParamEffect.Write`/`Delete`. The CLI resolves relative selected-file parameters against host
  cwd while daemon-originated relative invocations remain uncovered; directory
  import staging remains `IImportStaging`.
- Use `IAccountLaunchWorkflow` for account-derived launch secrets: pass
  `AccountLaunchMaterialRequest(accountId, capability, parameters?, placeholders?)` with the
  capability declared in `module.json` `capabilities`, each secret material name mapped to a
  distinct placeholder. The host checks a selected/authorized account and launch dispatch consent,
  injects `LaunchSecretMaterial` placeholders at the process boundary, returns only explicitly
  non-secret `VisibleValues`, and disposes the lease. Direct guest `IAccountSessionBroker`
  material/token calls are refused.
- HTTP auth for a granted origin uses `sandbox.grants.json` `credentials[]` with `usage: "http"`,
  required `header`, secret-looking declared host `setting`, and optional printable-ASCII `prefix`.
  The host resolves the `RL_*`/`RELIB_*` value, injects it per request/redirect hop only for the
  granted origin, refuses a guest-supplied same-name header, and never exposes the secret; missing
  required, invalid or overlapping bindings fail closed. `usage: "launch"` and `usage: "tool"`
  grants declare a secret-looking host `setting` and distinct bounded `placeholder`: launch
  injects `LaunchSecretMaterial` into approved launch workflows (merged with account material),
  while tool substitutes/censors placeholders at `process-session.start`; values stay host-side
  and `launchable.process-start` does not inject credentials.
- Supported guest contributions: game/status, doctor probes, content-sort, share, netplay,
  server-browser (including join), launch extensions, plugin attachments, vocabulary and fixed
  plugin exports. Unsupported families remain `accountProvider`, `storeIntegration` and
  `daemonHandler`. Large share payloads and documents use host-owned chunked blob staging under the
  unchanged 48 KiB inner request and 64 KiB host-call envelopes; guest share apply receives
  host-derived one-shot dispatch consent only for declared source prefixes and launchables needed by
  the approved apply, and preview never receives process consent.
- Module-defined contract extension points use `DefineExtensionPoint(ExtensionPointContractDeclaration,
  policy)` + `Contribute(..., ExtensionContractContribution, ...)` and `IExtensionContractRuntime`;
  there is no fixed point/operation allowlist and the generic lane carries bounded opaque strict
  JSON; ContractGen schema v2 accepts optional `extensionPoints` declarations and generates typed
  provider/client adapters with payload validation for their named operations. Legacy CLR generic extension points
  (`DefineExtensionPoint<T>`/`Contribute<T>`) are in-process only and guest registration rejects them
  with `guest.legacy-extension-point`.
- Persistent setup roots for RimWorld/Terraria require explicit settings (`RL_RIMWORLD_DIR`,
  `RL_RIMWORLD_CONFIG`, `RL_TERRARIA_DATA`, `RELIB_STEAM_ROOT`/`RL_STEAM_ROOT`) because a guest
  cannot use ambient home paths.

## 5. Ecosystem: plan and launch

Keep game-specific planning out of the module class. The ecosystem project declares one or more
subject kinds and the verbs it claims:

```csharp
builder.Contribute(VocabularyPoints.SubjectKinds,
    new SubjectKindDeclaration(AcmePlugin.Kind,
        [Aspects.Reconcilable, Aspects.Launchable], "Acme instance"));
builder.Component<AcmeInstance>();
builder.Export<IStorageBoundaryProvider>(_ => new AcmeStorageBoundary(layout));
builder.Export<IReconcilable>(_ => new AcmePlan(layout));
builder.Export<ILaunchable>(_ => new AcmeLaunch(layout));
```

### Plan

A plan returns `PlannedStep`s with declared effects, a root, a digest/promise and a reversal. It
must not write outside its declared storage boundary or reach an undeclared network prefix.

```csharp
new PlannedStep(
    new StepEnvelope(
        new StepId("acme:config"),
        [new Effect(EffectKinds.FileSystem, relativeTarget, Write: true)],
        Reversibility.Compensable,
        Interruptible: true,
        new Payload("acme/config@1", bytes))
    { Root = layout.DataRoot },
    new Dictionary<string, string>(StringComparer.Ordinal) { [relativeTarget] = Promise.Of(bytes) })
```

If the game cannot express an effect as a step, it is not reconcilable. It can still expose a
command or a store handoff.

### Launch

`DescribeAsync` returns the exact process; `StartAsync` receives the approved description and must
start it verbatim. Re-planning in the start path makes a network read part of consent and lets the
started process diverge from the preview.

```csharp
new LaunchDescription(
    executable.Program,
    [.. executable.Arguments, .. extra],
    workingArea,
    new Dictionary<string, string>(StringComparer.Ordinal),
    new Dictionary<string, SecretRef>(StringComparer.Ordinal),
    ProcessOwnership.Platform,
    Caveat: null,
    Play: new PlayDescriptor("eco:acme", "Acme", subject.Id, subject.Id,
        request.Identity?.Id, Tracking: PlayTracking.Supervised))
```

- `ProcessOwnership.Platform` for a supervised client; `Detached` for a client the daemon should
  watch without waiting; `External` for a store Rook does not supervise.
- Set `Play` always. The platform records the session; do not keep a second playtime counter.
- A game whose client is started by Steam or another launcher returns a handoff command instead of
  an `ILaunchable`, and marks `CommandExecution.ExternalHandoff`.

Read `references/launch-and-install.md` for the full rules, detached launches and hooks.

## 5b. Target and identity decision table

| What exists | Publish | Do not publish |
|---|---|---|
| A separately materialized copy that Rook installs | `Instance`/`Isolated` target, `Instances` row | A `Global` alias for the same tree |
| A named mod set/load order inside one install | `Profile`/`Switched` target (+ `IGameTargetSwitch`) | An `Instance` row |
| One live state (enabled set, server list, one install) | one `Global`/`GlobalMutation` target, id often `install` | `Global` + `Instance` for the same tree |
| A player identity/profile | `SelectedIdentity` (`Account` or `Profile`) with `IOfflineIdentities` or a module record | An instance row or a `Facts` token |
| A selected server/bundle without an install model | `SelectedSubject` | A fake instance |
| Content for any of the above | `ContentProfile.InstanceId` equal to a published target id, or `ContentInstanceIds.Single` for one `Global` install | A content id the card does not publish |

One install has one target family. `Instances` is a legacy home-card projection, not a second target
list; a new module publishes `Targets` explicitly.

## 6. Game status

The card is the product. Local, read-only, cheap:

```csharp
public sealed class AcmeGameStatus(AcmeGame game) : IGameStatus
{
    public string Id => "eco:acme";
    public string DisplayName => "Acme";

    public async Task<GameStatus> InspectAsync(CancellationToken ct = default)
    {
        var state = await game.InspectAsync(ct); // no network, no writes

        var steps = new List<ReadinessStep>
        {
            new("Client installed", state.Installed, state.Installed ? null : "rl acme install --allow-network --allow-write"),
            new("Instance selected", state.Selected is not null, state.Selected is null ? "rl acme instance create Default --yes" : null),
            new("Ready to play", state.Ready, state.Ready ? null : "rl acme play --allow-launch"),
        };

        return new GameStatus(Id, DisplayName, state.Ready, state.Summary, steps,
            state.Ready ? "rl acme play --allow-launch" : "rl acme setup")
        {
            Instances = state.Instances,
            Targets = state.Targets,
            SelectedInstanceId = state.Selected?.Id,
            SelectedIdentity = state.Identity,
            NextCommand = state.NextCommand,
            Capabilities = new GameCapabilities
            {
                ContributesInstances = true,
                UsesAccounts = false,
                HasMods = true,
                ManagesInstall = true,
                ManagesLaunch = true,
            },
            InstallState = state.Installed
                ? LauncherGameInstallState.Installed
                : LauncherGameInstallState.NotInstalled,
            InstallDetail = state.InstallDetail,
            InstallEvidence = state.Evidence,
            Facts = state.Facts,
        };
    }
}
```

Capability ownership is not a preference:

| Flag | Set it true only when |
|---|---|
| `ManagesInstall` | Rook writes the install and owns install/update/verify (an `IReconcilable` or a real module installer) |
| `ManagesLaunch` | Rook supervises the process through `ILaunchable`/`LaunchWorkflow` |
| `ContributesInstances` | `Instances` contains real, separately materialized copies |
| `UsesAccounts` | The game consumes the platform account broker |
| `HasMods` | The game has a user-owned mod/content set |
| `ExternalStore` | A store (Steam/GOG/launcher) owns install and launch; set it and keep both `Manages*` false |

A store-owned card that sets `ManagesInstall`/`ManagesLaunch` true will be classified as a launcher
game, not a passive store card, and will be asked to perform work it does not own. The correct
store-owned shape:

```csharp
Capabilities = new GameCapabilities
{
    HasMods = true,
    ExternalStore = "steam",
    ManagesInstall = false,
    ManagesLaunch = false,
    ContributesInstances = false,
},
InstallState = !storeAvailable
    ? LauncherGameInstallState.Unavailable
    : installed
        ? LauncherGameInstallState.Installed
        : LauncherGameInstallState.NotInstalled,
```

`Unavailable` means the store itself is absent; `NotInstalled` means the store is present and the
game is not. Do not collapse them.

Rules:

- Do not invent an instance, account binding or install evidence. An external store owns identity
  and install; say so with `ExternalStore`.
- `Facts` are machine keys, not presentation. Stable keys: `source`, `kind`, `loader`, `java`,
  `memory`, `branch`, `playtimeSeconds`, `lastLaunchedAt`.
- `LauncherInstanceView.Facts` is per instance; top-level `Facts` is for non-instance state.
- A game with a selected subject but no instance model uses `SelectedSubject` and no fake instance
  row.
- `InstallEvidence` names the local evidence (`steam-appmanifest`, verified manifest, discovery
  result). A network request that was merely accepted is not `installed`.
- `Unavailable` means the store/runtime itself is absent; `NotInstalled` means the store is present
  and the game is not. A store-owned card that conflates them sends the user to the wrong fix.

## 7. Product commands

One group, declarative commands, a thin adapter over a product service:

```csharp
[Payload(typeof(AcmeStatusView))]
[Command("re.product/acme.status", Summary = "Show Acme status",
    Examples = new[] { "rl acme status" })]
public sealed class AcmeStatusCommand(IAcmeOperations service)
    : ProductCommand<IAcmeOperations, AcmeStatusInput>(service, "acme.status");

public sealed record AcmeStatusInput();

public sealed record AcmeStatusView(string Version, bool Installed);

internal sealed class AcmeOperations(...) : IAcmeOperations
{
    public Task<ProductCommandResult> ExecuteAsync(string operation, object input,
        IExecutionContext context, CancellationToken ct) => (operation, input) switch
    {
        ("acme.status", AcmeStatusInput) => StatusAsync(ct),
        _ => Task.FromResult(ProductCommandResult.Failure($"Unknown operation '{operation}'.")),
    };
}
```

- `builder.AddCommandsFromAssembly(typeof(AcmeProductPlugin).Assembly, typeof(IAcmeOperations))`
  registers every attributed command whose constructor takes the service.
- Return `ProductCommandResult` or `FetchProductResult`; on failure return
  `Refusal(code, message)` or `Failed(new ProductError(code, message, next, details))`.
- Every command declares `Summary` and `Examples`; every typed payload declares
  `[Payload(typeof(...))]`.
- Consent flags: `[Flag("--allow-launch", Effect = ParamEffect.Process)]`,
  `[Flag("--allow-network", Effect = ParamEffect.Network)]`, `[Flag("--yes", Effect = ParamEffect.Write | ParamEffect.Delete, Requires = [...])]`.
  `ParamEffect` is a surface warning, not enforcement. The handler still refuses.
- Use `CommandExecution.ReadOnly` for status/list, `LongRunning` for a streamed operation,
  `ExternalHandoff` for a store launch. Use `Preflight` when a consent flag needs a read-only
  preview.
- `--json` must carry the same facts; the fetch view is never serialized.

The full command and fetch-page contract is in `references/status-and-commands.md`.

## 8. Optional capabilities

Implement only what the game can prove. Each is an interface on the status object:

| Need | Interface | Skill |
|---|---|---|
| Mods/packs, apply, edit, update | `IContentGame`, `IContentApply`, `IContentEdit`, `IContentUpdate` | `rook-content-mods` |
| Client update, verify, versions | `IGameUpdate`, `IGameVerify`, `IGameVersions`, `IGameLaunchGate` | `rook-content-mods` |
| Saves | `ISaveGame` | `rook-content-mods` |
| Whole-game backup | `IBackupGame` | `rook-content-mods` |
| Logs/crashes | `IDiagnostics` | `rook-content-mods` |
| Screenshots/clips | `ICaptureSource` | `rook-content-mods` |
| Profile sharing | `IShareGame` + `AddShareGame` | `rook-content-mods` |
| Co-op join | `INetplayGame` + registry | `rook-content-mods` |
| Server list | `IServerBrowser` + registry | `rook-game-integration` |
| Account provider | `IAccountProvider` + `AddAccountProvider` | `rook-accounts-identity` |
| Use existing accounts | `IAccountDirectory`, `IAccountSessionBroker` | `rook-accounts-identity` |

A game with no user content does not implement `IContentGame`. A store-owned game schedules its own
mod updates via `IContentUpdate` while Steam owns the binary. A game with one install and no
instance model uses `ContentInstanceIds.Single`.

## 9. Tests

Minimum for a game:

```csharp
[Fact]
public void PassesConformance()
{
    var report = ModuleConformance.Inspect(new AcmeModule(), services, ModuleKind.Game);
    report.IsValid.Should().BeTrue(string.Join("; ", report.Issues.Select(i => i.Message)));
    report.ModuleId.Should().Be("acme");
}

[Fact]
public async Task LoadsAndShowsStatus()
{
    await using var host = await ModuleTestHost.StartAsync(new AcmeModule(),
        new ModuleTestHostOptions { MachineReadable = true });
    host.Games.Should().ContainSingle().Which.Id.Should().Be("eco:acme");
    var run = await host.RunAsync("acme", "status");
    run.Succeeded.Should().BeTrue(run.StandardError);
}
```

Add a module-owned fixture that seeds `ProductPaths`, a temp `KernelWorkspace`, a fake HTTP handler,
a scripted `IProcessQuery`/`TestAccounts`, and asserts the acceptance journey: install plan,
applied files, launch description, status projection, one typed refusal. Use `ModuleTestHost`, not
a hand-built host, unless the test is about the host itself.

A module that opts into guest placement by shipping `sandbox.grants.json` must pass guest-runtime
registration and acceptance with the same code; an in-process host test is not guest acceptance.
Ungranted third-party modules run in-process by default and should be covered by an in-process host
test with the full `IModuleConfiguration` API. Official grants-bearing games must pass both guest
and in-process placements in CI. Guest placement is Linux x86-64 only; on platforms without a guest
runtime, granted and ungranted modules resolve in-process under the non-strict policies while
`force-guest` refuses with no in-process fallback. Official packages without grants are transitional
in-process only (not `force-guest` eligible); new/migrated official games must ship signed grants
and pass guest acceptance.

Read `rook-testing-verification` before claiming behavior.

## 10. Package and registry

In `rook-games`:

```bash
./scripts/package-all.sh acme
# or
./scripts/package-game-module.sh acme games/acme/modules/Re.Module.Acme/Re.Module.Acme.csproj
```

The script publishes Release, strips host-owned DLLs, writes provenance, optionally signs with
`RL_MODULE_SIGNING_KEY`, creates `artifacts/modules/acme-<version>.tar.gz`, and copies it into
`registries/acme/packages/`. The registry source entry must name the same version and filename or
packaging fails.

Third-party: `rl module pack` is the same packer without the game-repository wrapper. Follow
`rook-packaging-registry`; the registry source entry must still match the archive id/version.
Every new or migrated official game ships signed grants and has guest acceptance evidence; CI
exercises both placements for grants-bearing official games.

## 11. Definition of done

- [ ] `rl status` lists the game with a real next command.
- [ ] `rl acme --help` lists every command; `--json` returns the same facts.
- [ ] Install, launch and one capability journey are covered by tests.
- [ ] Every refusal is typed with a `Next` command.
- [ ] A crash or cancel leaves a recoverable state, or the module documents that it owns none.
- [ ] Removing the module removes its commands and ecosystem and leaves `rl status` usable.
- [ ] The manifest is schema 5 with a catalog matching `AddGame`, and the package verifies.
- [ ] The package carries signed `sandbox.grants.json`; the same code passes guest-runtime
      acceptance (transitional exception only for existing official packages without grants, never
      for new/migrated official games or publisher/third-party registry modules).
- [ ] For an official grants-bearing game, both guest and in-process placements were proved in CI.
- [ ] Missing shared seams are recorded in `ROOK-FRICTION.md`, not hidden in a per-game copy.
- [ ] The full gate for the owning repository passes after the last edit.

## Red flags

- A game status that calls the network, starts a process or writes files.
- A store-owned game that claims `ManagesInstall`/`ManagesLaunch`.
- A private token store, cache database or playtime counter.
- A command list registered by hand in a second place; the declaration is the route.
- `Process.Start` in a command instead of an approved launch.
- A manifest catalog that does not match `AddGame`.
- Treating `sandbox.grants.json` or manifest `execution` as a placement selector, or assuming
  official status permits a second API model or direct privileged effects.
- Claiming guest isolation on a platform without a guest runtime or calling an in-process module sandboxed.
- Tests that only assert "does not throw".

## References

- [`references/archetypes.md`](references/archetypes.md) - per-archetype shape and shipped examples.
- [`references/status-and-commands.md`](references/status-and-commands.md) - status projection,
  fetch page, command metadata, consent.
- [`references/launch-and-install.md`](references/launch-and-install.md) - kernel plan, launch
  description, detached sessions, store handoffs, external installs.
