# Platform map

Status: current · Owner: rook-devkit · Read next: [CAPABILITY-MAP.md](CAPABILITY-MAP.md), [WORKFLOW.md](WORKFLOW.md)

Single-page model for choosing an edit location; details live in skills and platform docs.

## Repositories

| Repository | Owns | Must never contain |
|---|---|---|
| `rook` | Host, kernel, product workflows, CLI, desktop transport, platform modules (`accounts`, `sharing`), loader, SDK packaging, sharing | Game module, game command group or game name in shared code |
| `rook-core` | ABI, command/kernel/game contracts, vocabulary, conformance stub host | A reference to `rook` |
| `rook-games` | One self-contained corner per compiled game (`games/<id>/{src,modules,tests,registries,scripts}`) | Shared logic another game needs |
| `rook-modules` | Official non-game modules: shared account providers, Steam, netplay, Discord, recipes family packs, library read model/providers | Game-specific branches |
| `rook-registry` | Signed root index, child registries, revocation feed, recipe feed, release scripts, public keys | Launcher code |
| `rook-devkit` | Agent skills, tooling, briefs, compatibility facts | A second implementation of the above |

Direction: `rook-core` never references `rook`; `rook` references core contracts; game module references SDK + its ecosystem project. Cross-repo dependencies are path properties in `Directory.Build.props` (`RookRoot`, `CoreRoot`, `ReLibRoot`); Respect.CommandLine comes from NuGet.

## Runtime layers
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
  modules/<id>        host-placed modules: protected release members in-process; guest workers or in-process per placement policy
```
`Configure(IModuleConfiguration)` runs before host build: resolve seeded services via `builder.Services`, add plugins, one `IGameStatus` for a game, account/share contributions, doctor probes, daemon handlers. Account/share/game contributions apply only after whole load admitted.

## Contracts that matter

| Contract | Package / assembly | Meaning |
|---|---|---|
| `ILauncherModule`, `IModuleConfiguration`, `ModuleCommandGroup`, `ModuleServices`, `ModuleOptions` | `Re.Module.Contracts` (`0.1.0-pre`, assembly `5.0.0.0`) | Entry/configuration seam; `ModuleContract.Version == 5` |
| `IGameStatus` + capability interfaces | `Re.Module.Contracts` | One game card; content, saves, backup, diagnostics, captures, update, verify, versions, share, netplay, targets optional interfaces on same object |
| Product command ergonomics | `Re.Module.Contracts` (`Re.Abi`, `Re.Contracts.Commands`) | `[Command]`, `ProductCommand<,>`, typed results, `FetchView`, consent metadata |
| Account launch materials / credentials | `Re.Application.Launching` (`IAccountLaunchWorkflow`, `AccountLaunchMaterials`) and `sandbox.grants.json` `credentials[]` | Host-owned lease → placeholder injection; only explicit non-secret visible facts; `usage: http`/`launch`/`tool` injected/censored host-side; `launchable.process-start` injects none |
| `Re.Module.Sdk` | `Re.Module.Sdk` package | Contracts plus host/kernel/application/platform/UI/GameKit/Steam for kernel sessions/terminal; compile surface, not sandbox |
| `Re.Module.Testing` | Project reference or package | Real `PluginHost` and CLI dispatcher over in-memory platform |
| Manifest | `module.json` | Identity, kind, distribution, execution, ordering, typed `requires`, settings, capabilities, platforms, catalog, signatures; schema 5/format 2/signature v6 exact |

Official and third-party game modules share one authoring/`IModuleConfiguration` API; official status changes admission, trust, placement only. Grant/placement policy, guest seams, trust and migration status: [`COMPATIBILITY.md`](COMPATIBILITY.md).

## Where behavior belongs

| Requirement | Correct seam | Wrong seam |
|---|---|---|
| Install game files | `IReconcilable` plan via `ReconciliationWorkflow`, or store installer | Private downloader without plan/journal/digest |
| Start a game | `ILaunchable` + approved `LaunchDescription`, or store handoff | `Process.Start` in command handler |
| Show game in `rl status` | `IGameStatus.InspectAsync` + `AddGame` | Hardcoded platform command |
| Add commands | `[Command]` + `ProductCommand` + `ModuleCommandGroup` | Editing `Re.Cli.App` |
| Install/list/apply mods | `IContentGame` + `IContentApply` (+ `IContentEdit`) | Second mod manager/store |
| Save snapshots/restore | `ISaveGame`; platform owns capture/manifest/confinement | Module-owned snapshot format |
| User content backup | `IBackupGame`; platform owns archive/digest | Copying files into module cache |
| Auth | `IAccountProvider` or `IAccountDirectory`/`IAccountSessionBroker` | Game-owned token store |
| Share profiles | `IShareGame`; platform owns codec/revisions/custody | Custom code format |
| Netplay | `INetplayGame`; provider owns tunnel/invites/lifecycle | Module TCP proxy |
| Servers | `IServerBrowser` in `ServerBrowserRegistry` | Static CLI list |
| Long background work | `AddDaemonHandler` + `SubmitSpec`/`OperationProgress` | In-process task without durable operation |
| Library card | Contribute `IGameStatus`; library projects it | Second library database |
| Playtime | `PlayDescriptor` at launch; platform ledger | Module counter |

## Module lifecycle
1. Discovery reads `modules/*/module.json` from bundled and user roots. `RL_MODULES` replaces user root; bundled root not added when set.
2. Admission: manifest schema 5, package format 2, host API, kind, identity, deps, contributions, declaration signature v6; PE reference to `Re.Module.Contracts` major 5; assembly stamp `[assembly: LauncherModuleContract(ModuleContract.Version)]` (5); digest/signature/revocation under trust policy; placement.
3. Ordering uses `after` (required) and `afterOptional` (hint), normalized into typed `requires`. Missing required dependency skips module/dependents; cycle is diagnostic, not crash.
4. `Configure` runs during load. Protected release members and in-process modules run in host; grants-bearing modules selected for guest run through guest shim/worker (Linux x86-64 only; `force-guest` refuses ungranted with no fallback). Loader stages contributions and forks services per module; only fully admitted contributions absorbed.
5. Plugins configure/activate/add to host; static game statuses seed registry; account/share apply after load.
6. Daemon reload drains sessions, loads fresh generation into collectible load context, reactivates, unloads old generation. One-shot CLI exits.

## Runtime state

| Path | Content |
|---|---|
| `$XDG_DATA_HOME/rook/cli` | Installed CLI and bundled modules |
| `$XDG_DATA_HOME/rook/user-modules` | User/registry-installed modules (`RL_MODULES` overrides) |
| `$XDG_DATA_HOME/rook` | Product data (`product.db`, kernel world, library overlay) |
| `$XDG_CONFIG_HOME/rook` | Configuration |
| `$XDG_CACHE_HOME/rook` | Metadata, artwork, module registry cache |
| `$XDG_RUNTIME_DIR/rook` | Daemon socket/token and runtime sessions |

Product store uses SQLite `PRAGMA user_version = 1`, refuses unknown schema, never migrates. Module writing durable data owns format/recovery; kernel journal users get kernel guarantees.

## Platform docs index
Architecture/components `rook/docs/architecture.md`; module SDK/manifest/signing `rook/docs/module-sdk.md`; game module checklist `rook/docs/game-module.md`; invariants/structural rules `rook/docs/app-invariants.md`; accounts/sharing/netplay `rook/docs/accounts.md`, `sharing.md`, `netplay.md`; CLI/JSON `rook/docs/cli.md`; known gaps `rook/docs/known-gaps.md`; workspace conductor/friction register `rook/workspace/README.md`, `rook/workspace/friction/INDEX.md`.
