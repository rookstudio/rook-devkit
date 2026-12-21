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
| Is it an account provider, a store/library provider, a shared capability or a background service? | **Extension module** | `rook-modules/modules/` (or a third-party repo) |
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
| Capabilities | descriptive only; lowercase `domain:name` | `acme:instances` |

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
| Needs a global account provider | `IAccountProvider` + `AddAccountProvider` |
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
- **Secrets.** `SecretRef` in the launch description or an `AccountSessionLease`; resolve only at
  the process boundary. No secret in a plan.
- **Sandbox grants.** Declare `sandbox.grants.json` beside `module.json`; `tools/rook schema --grants`
  prints the v1 schema and `tools/rook grants <dir>` inspects the declaration. Use nouns only:
  `state`, `cache`, `roots`, `origins`, `credentials`, `launchables`, `endpoints`, `exports`. No
  wildcards; `credentials` may reference only origins declared in the same file. The host resolves
  actual paths/targets and asks consent; the declaration is not self-granted authority. Registry
  packages carrying it run in the Linux x86-64 guest runtime when available; unqualified platforms
  refuse guest placement instead of loading them in-process. Never claim or rely on grants as
  authority on a platform without a qualified guest runtime.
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
- [ ] `sandbox.grants.json` declares only nouns, with no wildcards and credential origins declared in the same file.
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
- Treating `sandbox.grants.json` as self-granted authority, or using wildcards or undeclared credential origins.
- A second registration for a capability instead of implementing it on the game status.

## Next

- Game implementation: `rook-game-integration`.
- Content/saves/backup/diagnostics: `rook-content-mods`.
- Accounts: `rook-accounts-identity`.
- Proof: `rook-testing-verification`.
- Ship: `rook-packaging-registry`.

References: [`references/contribution-seams.md`](references/contribution-seams.md),
[`references/design-review.md`](references/design-review.md).
