# Platform map

Status: current · Owner: rook-devkit · Read next: [CAPABILITY-MAP.md](CAPABILITY-MAP.md), [WORKFLOW.md](WORKFLOW.md)

A single-page model of Rook for an agent that has to choose an edit location. Details live in the
skills and in the platform's own docs; this page answers "what owns this behavior".

## Repositories

| Repository | Owns | Must never contain |
|---|---|---|
| `rook` | Host, kernel, product workflows, CLI, desktop transport, platform modules (`accounts`, `sharing`), module loader, SDK packaging, sharing | A game module, a game command group, a game name in shared code |
| `rook-core` | ABI, command/kernel/game contracts, vocabulary, conformance stub host | A reference to `rook` |
| `rook-games` | One self-contained corner per compiled game (`games/<id>/{src,modules,tests,registries,scripts}`) | Shared platform logic that another game needs |
| `rook-modules` | Official non-game modules: account providers, Steam, netplay, Discord, recipes family packs, library read model/providers | Game-specific branches |
| `rook-registry` | Signed root index, child registries, revocation feed, recipe feed, release scripts and public keys | Launcher code |
| `rook-devkit` (this repo) | Agent skills, tooling, briefs, compatibility facts | A second implementation of any of the above |

Direction rule: `rook-core` never references `rook`; `rook` references core contracts; a game
module references the SDK and its own ecosystem project. Dependencies between repositories are
path properties in `Directory.Build.props` (`RookRoot`, `CoreRoot`, `ReLibRoot`); Respect.CommandLine
is consumed from NuGet.

## Layers at runtime

```text
rl process
  Re.Cli.App          composition root: paths, store, trust, bundled/user modules, daemon
    Re.Modules        discovery, ordering, admission, contribution application
    Re.Host           plugin host, policy, command registry, lifecycle
    Re.Kernel         journal, capabilities, realms, content store, process supervision
    Re.Product        surface-neutral contracts, presentation, workflows
    Re.Application    reconciliation, supervised launch, operations, diagnostics
    Re.Platform.Local XDG paths, SQLite product store, secret service, process sessions
    Re.Cli / UiKit    terminal surface generated from declarations
  modules/<id>        trusted startup code
```

A module's `Configure(IModuleConfiguration)` runs before the plugin host is built. It resolves seeded
services through `builder.Services`, adds plugins, one `IGameStatus` (for a game), account/share
contributions, doctor probes and daemon handlers. Account/share/game contributions are applied to
live registries only after the whole load is admitted.

## The contracts that matter

| Contract | Assembly / package | What it means |
|---|---|---|
| `ILauncherModule`, `IModuleConfiguration`, `ModuleCommandGroup`, `ModuleServices`, `ModuleOptions` | `Re.Module.Contracts` (`0.1.0-pre`, assembly `5.0.0.0`) | The module entry and configuration seam. `ModuleContract.Version == 5`. |
| `IGameStatus` + capability interfaces | `Re.Module.Contracts` | One game card; content, saves, backup, diagnostics, captures, update, verify, versions, share, netplay, targets are optional interfaces on the same object. |
| Product command ergonomics | `Re.Module.Contracts` (`Re.Abi`, `Re.Contracts.Commands`) | `[Command]`, `ProductCommand<,>`, typed results, `FetchView`, consent metadata. |
| `Re.Module.Sdk` | `Re.Module.Sdk` package | Contracts plus host/kernel/application/platform/UI/GameKit/Steam for a game that opens kernel sessions or renders terminal output. A compile surface, not a sandbox. |
| `Re.Module.Testing` | Project reference or package | Real `PluginHost` and CLI dispatcher over an in-memory platform. |
| Manifest | `module.json` | Identity, kind, distribution, execution, ordering, typed `requires`, settings, capabilities, platforms, catalog and signature fields. Schema 5 is exact and current; package format 2 and signature version 6 are exact. |

## Where behavior belongs

| Requirement | Correct seam | Wrong seam |
|---|---|---|
| Install game files | `IReconcilable` plan through `ReconciliationWorkflow`, or the store's own installer | A private downloader with no plan, journal or digest |
| Start a game | `ILaunchable` + approved `LaunchDescription`, or a store handoff | `Process.Start` in a command handler |
| Show a game in `rl status` | `IGameStatus.InspectAsync` + `AddGame` | A hardcoded platform command |
| Add commands | `[Command]` + `ProductCommand` + `ModuleCommandGroup` | Editing `Re.Cli.App` |
| Install/list/apply mods | `IContentGame` + `IContentApply` (+ `IContentEdit`) | A second mod manager with its own store |
| Save snapshots/restore | `ISaveGame`; platform owns capture, manifest and confinement | A module-owned snapshot format |
| User content backup | `IBackupGame`; platform owns archive and digest | Copying files into a module cache |
| Auth | `IAccountProvider` (provider) or `IAccountDirectory`/`IAccountSessionBroker` (consumer) | A game-owned token store |
| Share profiles | `IShareGame`; platform owns codec, revisions and custody | A custom code format |
| Netplay | `INetplayGame`; provider owns tunnel, invites, lifecycle | A module TCP proxy |
| Servers | `IServerBrowser` in `ServerBrowserRegistry` | A static list in the CLI |
| Long background work | `AddDaemonHandler` + `SubmitSpec`/`OperationProgress` | An in-process task with no durable operation |
| Library card | Contribute `IGameStatus`; library projects it | A second library database |
| Playtime | `PlayDescriptor` at launch; platform ledger | A module counter |

## Module lifecycle

1. Discovery reads `modules/*/module.json` from bundled and user roots. `RL_MODULES` replaces the
   user root; when set, the bundled root is not added.
2. Admission checks manifest schema 5, package format 2, host API, `kind`, identity,
   dependencies, contributions and declaration signature version 6, then the PE reference to
   `Re.Module.Contracts` major 5, then the assembly stamp
   `[assembly: LauncherModuleContract(ModuleContract.Version)]` (5), then digest/signature/revocation
   under the trust policy, then placement.
3. Ordering uses `after` (required) and `afterOptional` (hint), normalized with typed `requires`. A
   missing required dependency skips the module and its dependents; a cycle is a diagnostic, not a
   crash.
4. `Configure` runs during load: in-process for bundled release members and approved official
   add-ons, or through the guest shim for registry packages carrying `sandbox.grants.json` when the
   Linux x86-64 guest runtime is available. Unqualified platforms refuse guest placement instead of
   loading those packages in-process. The loader stages contributions and forks services per module;
   only a fully admitted module's contributions are absorbed.
5. Plugins are configured, activated and added to the host. Static game statuses seed the registry;
   account/share contributions apply after the whole load.
6. A daemon reload drains sessions, loads a fresh generation into a collectible load context,
   reactivates, then unloads the old generation. A one-shot CLI exits.

## Runtime state

| Path | Content |
|---|---|
| `$XDG_DATA_HOME/rook/cli` | Installed CLI and bundled modules |
| `$XDG_DATA_HOME/rook/user-modules` | User and registry-installed modules (`RL_MODULES` overrides) |
| `$XDG_DATA_HOME/rook` | Product data (`product.db`, kernel world, library overlay) |
| `$XDG_CONFIG_HOME/rook` | Configuration |
| `$XDG_CACHE_HOME/rook` | Metadata, artwork, module registry cache |
| `$XDG_RUNTIME_DIR/rook` | Daemon socket/token and runtime sessions |

The product store uses SQLite `PRAGMA user_version = 1` and refuses an unknown schema instead of
migrating it. A module that writes its own durable data owns that format and its recovery; a module
that uses the kernel journal gets the kernel's guarantees.

## Documentation index in the platform

| Question | File |
|---|---|
| Architecture and components | `rook/docs/architecture.md` |
| Module SDK, manifest, signing | `rook/docs/module-sdk.md` |
| Game module checklist | `rook/docs/game-module.md` |
| Invariants and structural rules | `rook/docs/app-invariants.md` |
| Accounts | `rook/docs/accounts.md` |
| Sharing | `rook/docs/sharing.md` |
| Netplay | `rook/docs/netplay.md` |
| CLI and JSON | `rook/docs/cli.md` |
| Known gaps | `rook/docs/known-gaps.md` |
| Workspace conductor | `rook/workspace/README.md` |
| Friction register | `rook/workspace/friction/INDEX.md` |
