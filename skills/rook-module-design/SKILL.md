---
name: rook-module-design
description: Design a Rook module before writing code. Chooses data pack vs extension vs compiled game vs platform change, maps requirements to existing contracts, and rejects reinvented installers, launchers, account stores, content databases and UI.
---

# Designing a Rook module

Use this before creating a project. The most expensive mistake is not a wrong API call; it is
building a second launcher inside a module. Rook already owns installation, launch supervision,
accounts, content deployment, saves, sharing, netplay, status projection, CLI generation and the
daemon. A module supplies game-specific facts and decisions to those seams.

## 0. Reuse gate

Before adding a mechanism, answer these four questions. A "no" means stop and reuse or contribute.

1. Does the platform already expose this behavior as a contract (`IGameStatus`, `IContentApply`,
   `ISaveGame`, `IBackupGame`, `IShareGame`, `INetplayGame`, `IServerBrowser`, `IAccountProvider`,
   `AddDaemonHandler`, command declarations, kernel plans)?
2. Does a shared module or `Re.GameKit` already generalize it for a family of games?
3. Is the difference genuinely game-specific data, or is it a missing platform seam?
4. If the seam is missing, can it be added once to `rook`/`rook-core` and used by every game?

A per-game copy is a last resort, not a design. Record the gap without asking:

```bash
./tools/rook friction add "No shared <behavior> seam" --area <area>   --observed "..." --workaround "..." --seam "the general mechanism that should exist"
```

`ROOK-FRICTION.md` stays local; the devkit never uploads it. The platform maintainers use repeated
entries to decide which seam to generalize next.

## 1. Choose the integration level

Answer in order. Stop at the first yes.

| Question | Level | Where |
|---|---|---|
| Typical Steam + BepInEx 5/6 + Thunderstore, or recursive MelonLoader + Thunderstore, with a standard executable/data folder and a closed loader archive? | **Recipe data pack** | `rook-modules/modules/Re.Module.Recipes/packs/` (generated) or a curated entry |
| Does it need a launcher-managed install, a native process, a custom protocol, a store handoff with Rook-owned files, or a loader the pack runtime cannot express? | **Compiled game** | `rook-games/games/<id>/` |
| Is it a game-agnostic/generic account provider, a store/library provider, a shared capability or a background service? | **Extension module** | `rook-modules/modules/` (or a third-party repo) |
| Is it a game-specific privileged helper (account provider, native codec) required by one game? | **Host-trusted package component** | That game's `modules/<...>/components.json` inside the game package |
| Is it a theme or locale with no code? | **Asset package** | `kind: "assets"` registry entry |
| Does every game need the behavior? | **Platform change** | `rook` or `rook-core` |

Scaffold the code shape with `rl module new <Name> --template game` or `--template extension`. A
data pack or asset package is not a compiled scaffold; follow its registry format. Do not create a
compiled corner for a game the recipe family can install. Do not edit a generated
pack; add a reviewed override only when the generator cannot express the game. The catalog in
`rl recipe catalog` already lists every Thunderstore game and its reason.

A pack and a compiled module must not both claim the same `eco:<id>`: the status registry keeps the
first card per id, so the second contribution disappears without a load error. If the ticket needs a
typed per-game command surface but the pack already owns install/content, the choices are: extend
the shared pack runtime (a platform change), or replace the pack for that game with a compiled
module (a `rook-modules` change that removes or excludes the pack). A compiled shell that only
renames `rl recipe` commands is not a reason to duplicate the card. If the missing behavior is
generic to the family (for example `rl content` over every pack profile, or every pack profile as a
target), change `Re.Module.Recipes` once; a per-game compiled module is not the fix.

A recipe pack cannot add code, argv, environment, hosts, paths or install rules. If the game needs
any of those, it is a compiled module.

## 2. Inventory what the platform already provides

Before designing anything, confirm the requirement is not already a service:

| Capability | Platform owner | Do not build |
|---|---|---|
| Effect planning, journal, recovery, content store, realms, process supervision | `Re.Kernel` | A private plan/journal/downloader |
| Supervised launch, consent, play-time recording, detached sessions | `LaunchWorkflow` + `ILaunchable` | `Process.Start` in a handler |
| Account records, broker, vault, bindings, offline identity | `Re.Accounts` | A token file or a provider switch in a game |
| Content list/plan/apply/edit/update, deployment journal, archive/FOMOD install | `IContentGame`/`IContentApply`/`IContentEdit`/`IContentUpdate`, `Re.GameKit` | A second mod manager |
| Save snapshots, restore confinement, `platform/save-snapshot` | `ISaveGame` + `SaveSnapshotWorkflow` | A module-owned snapshot format |
| Backup archive, manifest, digest verification, remote re-fetch | `IBackupGame` | Copying bytes into a module cache |
| Sharing codec, revisions, custody, feeds, rollback | `IShareGame` + `Re.Sharing` | A custom `SHARE` code |
| Netplay tunnel, invite, admission, reconnect | `INetplayGame` + netplay provider | A module TCP proxy |
| Servers | `IServerBrowser` + `ServerBrowserRegistry` | A static server list |
| Library cards, overlay, play stats, launch routing | `IGameStatusRegistry` + library modules | A second library store |
| CLI/GUI pages | command declarations + `FetchView`/payload types | A renderer inside the module |
| Background work, progress, cancel, recovery | `AddDaemonHandler` + `SubmitSpec`/`OperationProgress` | A fire-and-forget task |
| Local recipes for native games | `library.local` + `ILibraryRecipeAuthority` | A private recipe store |
| Steam discovery/manifests/launch requests | `Re.Steam` (`SteamEnvironment`, `SteamClient`) | A Steam library parser, or starting the game executable directly (bypasses Steam auth/updates/ownership) |
| External store/URI handoff | `IExternalHandoff` + declared `sandbox.grants.json` `launchables` | A module-owned process start or arbitrary URI opener |
| Selected input/output files | `ISelectedFileAccess` (one file, exact per-dispatch consent) / `IImportStaging` (directory import) | Ambient host paths or copying host files directly |
| Launch argument overrides | `ApplicationLaunchRequest.Arguments` | Rebuilding a process invocation outside `LaunchWorkflow` |
| Module-defined contract extension points | `DefineExtensionPoint(ExtensionPointContractDeclaration, …)` + `Contribute(…, ExtensionContractContribution, …)` + `IExtensionContractRuntime` (bounded opaque strict JSON) | A fixed host point allowlist or CLR callbacks (legacy CLR extension points are in-process only; guests reject them with `guest.legacy-extension-point`) |

The full matrix is in `references/contribution-seams.md`.

## 3. Define the module identity

Fill this before scaffolding:

| Field | Rule | Example |
|---|---|---|
| Module id | stable lowercase token, same as the directory and manifest | `acme` |
| Kind | `game` for a playable ecosystem, `extension` for everything else | `game` |
| Command group | one root per module; commands live under it | `acme` |
| Command route | `re.product/<root>.<path>` | `re.product/acme.status` |
| Ecosystem id | `eco:<module-id>` for a game | `eco:acme` |
| Plugin ids | `eco.<id>` and `re.product.<id>` | `eco.acme` |
| Game catalog | schema 5 `contributes.games` matching `AddGame` exactly | `{"id":"eco:acme","name":"Acme"}` |
| Ordering | `after` only for a hard dependency; `afterOptional` for ordering without a dependency | `afterOptional: ["accounts"]` |
| Settings | exact environment names the module reads | `RELIB_ACME_ROOT` |
| Capabilities | lowercase `domain:name`; descriptive metadata, except a guest account launch requires the requested capability to be declared here | `acme:instances` |

Do not reuse another module's command root, game id or plugin id. The loader grants a root and
refuses a duplicate contribution.

## 4. Decide the contribution set

A game module must contribute one `IGameStatus`. Everything else is optional and additive on the
same object.

| Requirement | Implement |
|---|---|
| Appears in `rl status`/`rl overview`/library | `IGameStatus` + `AddGame` |
| Has instances, profiles or one global state | `GameStatus.Targets` (+ `IGameTargetSwitch`, `IGameTargetLifecycle` when mutable) |
| Installs/updates the client itself | `GameCapabilities.ManagesInstall`, `IGameUpdate`, `IGameVersions`, `IGameVerify` |
| Lets the platform list/plan/apply mods | `IContentGame`, `IContentApply`, optionally `IContentEdit`, `IContentUpdate` |
| Has user saves | `ISaveGame` |
| Can be archived/restored as a whole | `IBackupGame` |
| Has logs/crashes | `IDiagnostics` |
| Has screenshots/clips | `ICaptureSource` |
| Can export/import profiles | `IShareGame` + `AddShareGame` |
| Has co-op join | `INetplayGame` into `NetplayGameRegistry` |
| Has a server list | `IServerBrowser` into `ServerBrowserRegistry` |
| Needs a global/shared account provider | `IAccountProvider` + `AddAccountProvider` |
| A game-specific account provider required by that game | Host-trusted package component in the game package (`components.json`) |
| Needs a long operation | `AddDaemonHandler` |
| Needs health checks | `AddDoctorProbe` |
| Cards come from an external library | `IGameStatusProvider` into `IGameStatusRegistry` |

An unavailable capability is declared absent, not stubbed. A game with no user-owned mod set does
not implement `IContentGame`. A store-owned game does not fake `ManagesInstall` or `ManagesLaunch`.

## 5. Design state, effects and secrets

- **State.** Product-level state goes through `IStore` with a component schema; game-owned data
  lives under `ProductPaths.Data/<id>` and owns its format. Never write at registration time;
  defer filesystem work to activation or a command.
- **Effects.** A launcher-managed install is a `PlannedStep` with declared effects, target root,
  digest and reversal. A store handoff names the store command. A module-owned effect names its
  recovery.
- **Network.** Declare every source prefix before consent. The planner must not reach a host it did
  not declare.
- **Secrets.** `SecretRef` in the launch description, an `AccountSessionLease`, or the host
  `IAccountLaunchWorkflow` seam (guest-safe: bounded request + placeholder map, manifest-declared
  capability, host injection, only explicitly `Secret: false` visible facts, lease disposed);
  resolve only at the process boundary. No secret in a plan, guest config or HTTP request JSON.
  For granted external origins use `sandbox.grants.json` `credentials[]` `usage: "http"` with
  required `header`, optional printable-ASCII `prefix`, and a secret-looking host `setting`
  declared in manifest `settings`; the host injects it per request/redirect hop, never exposes it,
  and refuses a guest-supplied same-name header. `usage: launch`/`tool` credentials declare a
  secret-looking host `setting` and distinct bounded `placeholder`; launch injects
  `LaunchSecretMaterial` through approved launch workflows (merged with account material) and tool
  substitutes/censors placeholders at `process-session.start`; values stay host-side.
- **Sandbox grants and placement.** Every game module — official and third-party — uses the same
  authoring and `IModuleConfiguration` API; guest placement and acceptance are opt-in through
  signed `sandbox.grants.json`. Official status changes admission, trust and placement only,
  never the API surface. Ungranted third-party packages run in-process by default. Declare
  `sandbox.grants.json` beside `module.json` when opting into guest placement;
  `tools/rook schema --grants` prints the v1 schema and `tools/rook grants <dir>` inspects the
  declaration. Use nouns only: `state`, `cache`, `roots`, `origins`, `credentials`, `launchables`,
  `endpoints`, `exports`. No wildcards; `credentials` may reference only origins declared in the
  same file. The declaration is a signed capability declaration for guest execution, not a
  module-selected mode and not an authority grant; the host resolves actual paths/targets, asks
  consent, and host consent, admission and placement decide use. A new module ships without grants
  and runs in-process with the full `IModuleConfiguration` API by default. Host policy
  `modules.placement` (`RL_MODULE_PLACEMENT`) selects `official-guest` (default: granted modules ->
  guest when available; ungranted and guest-unavailable -> in-process), `official-in-process`
  (official add-ons trusted fast path; third-party modules keep the grant/no-grant ladder),
  `in-process` (compatibility escape hatch disabling the guest sandbox for every admitted module)
  or `force-guest` (signed grants and guest runtime required, no in-process fallback). Account
  providers, store integrations and daemon handlers are in-process only. An explicit per-module
  unsandboxed grant (`rl module unsandboxed plan|grant|revoke`, typed API and desktop UI) overrides
  guest placement for a granted package outside `in-process`/`force-guest`, requiring a reviewed
  plan hash + explicit confirmation (API `ConsentGrant` with `Write` + `Execute`), bound to exact
  module identity/profile, invalidated by any update/identity change, fail-closed on malformed
  store and no guest-failure fallback. It is dangerous: an in-process module has full launcher-user
  rights and a signature is admission control, not a sandbox; `force-guest` ignores every grant
  and fails closed. Protected release members stay in-process and are not grant-eligible; guest
  placement is Linux x86-64 only. On platforms without a guest runtime, granted and ungranted
  modules resolve in-process under the non-strict policies while `force-guest` refuses with no
  in-process fallback. Official packages are accepted with or without grants; official packages
  without grants are transitional in-process only (not `force-guest` eligible); new/migrated
  official games must ship signed grants and pass guest acceptance, and CI covers both placements.
  Guest contribution support: game/status, doctor probes, content-sort, share, netplay,
  server-browser (including join), launch extensions, plugin attachments, vocabulary and fixed
  plugin exports; unsupported are `accountProvider`, `storeIntegration` and `daemonHandler`.
  Large share payloads and documents use host-owned chunked blob staging under the unchanged 48 KiB
  inner request and 64 KiB host-call envelopes; guest share apply receives host-derived one-shot
  dispatch consent only for declared source prefixes and launchables needed by the approved apply.
  Never claim or rely on grants as authority or guest
  capability on a platform without a qualified guest runtime.
- **Refusals.** Every failure is `ProductError(Code, Message, Next, Details)` or a typed
  capability exception. No bare prose and no exit-code-only failure.
- **Progress.** Use the shared stage tokens (`resolve`, `download`, `write`, `verify`, `complete`)
  or a documented game token. A surface must not parse game prose.

## 6. Design the proof

Name these before implementation:

1. The conformance test (`ModuleConformance.Inspect`, `kind: ModuleKind.Game` for a game).
2. The host journey (`ModuleTestHost`): load, command listing, game status, one successful command,
   one typed refusal.
3. The acceptance journey: temp product paths, kernel workspace, fake HTTP/process/accounts;
   install plan, applied bytes, launch description, content apply, save/backup round trip.
4. The crash/recovery case when the module writes or launches.
5. The package check: `rl module verify` under the intended trust mode.
6. Guest-runtime registration and acceptance with the same code; for grants-bearing official
   games, CI covers both guest and in-process placements.

If a requirement cannot be observed in one of these, the design is not testable enough.

## 7. Design review checklist

- [ ] Integration level is the cheapest one that expresses the behavior.
- [ ] Every mechanism was found in the platform or a shared module first; no per-game copy.
- [ ] Missing seams are recorded in `ROOK-FRICTION.md` with the generalized fix.
- [ ] No game name enters shared code.
- [ ] Exactly one `AddGame`; catalog ids match; manifest schema 5.
- [ ] Command ids share the declared group root; every command declares a summary and examples.
- [ ] Status inspection is local, read-only and does not throw for a missing install.
- [ ] Install/launch route through the kernel or explicitly hand off to a store.
- [ ] Every network source is declared; every effect has consent and a refusal code.
- [ ] Targets publish stable ids; content/saves/share/launch use the same ids.
- [ ] Secrets stay out of facts, JSON, argv, environment literals and logs.
- [ ] `sandbox.grants.json` declares only nouns, with no wildcards and credential origins declared in the same file; `usage: "http"` credentials declare `header` and a secret-looking host `setting` (optional `prefix`), while `launch`/`tool` declare a secret-looking host `setting` and distinct bounded `placeholder`, never a literal secret; it is a capability declaration for guest execution, not a placement selector or authority grant.
- [ ] Account-derived launch secrets use `IAccountLaunchWorkflow` with a manifest-declared capability and distinct placeholder map, not direct guest broker material/token calls; HTTP auth uses host-injected credential grants, not guest-held secret settings.
- [ ] Game modules plan guest-runtime acceptance with the same code; new/migrated official games ship signed grants and cover both placements in CI.
- [ ] Guest-facing work uses the generic seams (`IExternalHandoff`, `ISelectedFileAccess`, launch `Arguments`, supported contributions, contract extension points); no ambient host paths, no legacy CLR extension points in guests; CLI resolves relative selected-file parameters against host cwd while daemon-originated relative invocations remain uncovered.
- [ ] Any unsandboxed opt-in use is treated as dangerous: full launcher-user rights, explicit plan/grant/revoke, exact identity binding, no automatic fallback, and `force-guest` overrides it.
- [ ] Capabilities reflect reality; no fake empty instance list or account chooser.
- [ ] Configuration is idempotent and side-effect free: conformance re-runs `Configure`
      without activation services. Use `Find<T>()` for optional services; a module that uses
      `Require<T>()` supplies seeded `ModuleServices` to conformance and mounts the required work
      after the host has seeded those services.
- [ ] Command option names avoid launcher globals (`--profile`, `--root`, `--json`, `--no-color`,
      `--help`); nested `rl dev` commands inject profile/JSON flags and a collision exits 2.
- [ ] Tests cover the shape, the journey, consent refusal and one recovery path.
- [ ] Package/version/trust mode are named and verified.

## Red flags

- A new `HttpClient` downloader with its own retry, cache and digest scheme.
- A game token stored in `Facts`, a JSON component or an environment variable.
- A command handler that calls `Process.Start` instead of an approved `LaunchDescription`.
- A module-owned SQLite database for content that the platform already models.
- A custom renderer or ANSI logo inside a product plugin.
- `AddGame` returning a fake instance for a game with no instance model.
- Writing directories in `Configure` so conformance has side effects.
- A manifest that declares capabilities the code never implements.
- Treating `sandbox.grants.json` or manifest `execution` as self-granted authority or a placement selector, using wildcards or undeclared credential origins.
- An official-only API path, second module model or direct privileged effect; in-process official placement is a trusted host adapter, and privileged effects stay host-owned in both placements.
- A second registration for a capability instead of implementing it on the game status.

## Next

- Game implementation: `rook-game-integration`.
- Content/saves/backup/diagnostics: `rook-content-mods`.
- Accounts: `rook-accounts-identity`.
- Proof: `rook-testing-verification`.
- Ship: `rook-packaging-registry`.

References: [`references/contribution-seams.md`](references/contribution-seams.md),
[`references/design-review.md`](references/design-review.md).
