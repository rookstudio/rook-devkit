# The module development workflow

Status: current · Owner: rook-devkit · Read next: [ONBOARDING.md](ONBOARDING.md), [COMPATIBILITY.md](COMPATIBILITY.md)

A loop from "I have an idea" to "a signed module a user can install" and back to support.

## Phase 0 - Orient

```bash
rl --version
./tools/rook doctor
./tools/rook version
```

On Windows use `.\tools\rook.ps1 doctor`. Read `docs/PLATFORM-MAP.md`, then
[`CAPABILITY-MAP.md`](CAPABILITY-MAP.md) for the exact seam per capability. Run
`./tools/rook capabilities` to see what this host actually declares.

**Output:** one sentence naming the owning repository and the layer (game, module, host, kernel,
contract, docs).

## Phase 1 - Decide the integration level

**Skill:** `rook-module-design`.

1. Typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore game? A **recipe data pack**
   in `rook-modules`, not a compiled module.
2. Launcher-managed install, native process, custom protocol, store handoff or a loader family the
   pack runtime cannot express? A **compiled game** in `rook-games/games/<id>`.
3. Account provider, store provider, library provider or another shared capability? An **extension
   module** in `rook-modules`.
4. Theme or locale? An **asset package** (`kind: "assets"`), not a module.
5. Behavior for every game? A **platform change** in `rook` or `rook-core`, not a module.

**Output:** a filled `templates/module-brief.md` or `templates/game-brief.md`.
**Exit evidence:** the brief names the archetype, reused seams, contributions, targets, effects,
secrets, refusal codes and tests. A missing shared seam gets a `ROOK-FRICTION.md` entry.

## Phase 2 - Design the seam

**Skill:** the chosen integration skill.

- Choose the archetype from `skills/rook-game-integration/references/archetypes.md`.
- Implement only capabilities the game can prove; do not fake an empty capability.
- Map every effect to a seam: kernel plan, launch workflow, content apply, save snapshot, backup or
  daemon operation.
- Map every secret to `LaunchDescription.Secrets` or the account session lease, never to arguments,
  environment literals, facts or JSON.
- Name refusal codes and their `Next` command.
- Name the tests that prove consent refusal, recovery and the happy path.

**Output:** a module design with file layout, ids, contributions and test plan.

## Phase 3 - Scaffold

```bash
rl module new Acme.Game --output ~/src
rl module new Acme.Plugin --output ~/src --template extension
```

The launcher writes the project, schema-5 manifest, generated tests and README from the public SDK
shape. `--template game` adds a catalog card; `--template extension` contributes commands or shared
providers without one. The optional devkit wrapper adds a filled brief and friction log:

```bash
./tools/rook new-module Acme.Game --output ~/src
./tools/rook new-module Acme.Plugin --template extension --output ~/src
```

**Exit evidence:** `rl module check ~/src/Acme.Game --tests` passes.

## Phase 4 - Implement

**Skills:** `rook-game-integration`, then `rook-content-mods` and `rook-accounts-identity`.

Order:

1. Identity and manifest: module id, group, assembly, entry, catalog id, ordering.
2. `ILauncherModule.Configure(IModuleConfiguration)`: resolve only used services through
   `builder.Services`; add plugins, game, probes, daemon handlers, account/share/netplay/browser
   contributions.
3. `IGameStatus.InspectAsync`: local, read-only state with ordered steps, install evidence,
   capabilities, targets, selected identity and a typed next command.
4. Domain/ecosystem: subject kinds, storage boundary, plan, launch description and start.
5. Product commands: `[Command]`, `ProductCommand`, typed results, fetch page, consent flags.
6. Optional capabilities: content, saves, backup, diagnostics, captures, updates, verify, versions,
   share, netplay, server browser. Each must refuse correctly when unsupported. Guest forwarding
   covers share, server-browser (including join), netplay, attachments, launch extensions,
   vocabulary and fixed plugin exports; `accountProvider`, `storeIntegration` and `daemonHandler`
   remain unsupported guest families.
7. Doctor probes and daemon operations for background work.
8. Sandbox grants and guest acceptance are **opt-in** for third-party modules: every game module
   uses the same authoring and `IModuleConfiguration` API, and without `sandbox.grants.json` a
   new third-party module runs in-process with the full API. Add `sandbox.grants.json` beside
   `module.json` with nouns only (`state`, `cache`, `roots`, `origins`, `credentials`,
   `launchables`, `endpoints`, `exports`), no wildcards, and credentials that reference only
   origins declared in the same file when you want guest placement. Run `tools/rook grants
   <dir>`. The declaration is a signed capability declaration for guest execution, not a
   module-selected mode; the host resolves actual paths/targets and asks consent. Placement is
   host policy via `modules.placement` (`RL_MODULE_PLACEMENT`): `official-guest` (default:
   granted modules -> guest when available; ungranted and guest-unavailable -> in-process),
   `official-in-process` (official trusted fast path; third-party modules keep the grant/no-grant
   ladder), `in-process` (compatibility escape hatch: guest sandbox disabled for every admitted
   module) or `force-guest` (all official and third-party modules must carry signed grants and run
   guest; missing grants, missing guest runtime and unsandboxed grants are refused with no
   in-process fallback). The explicit per-module unsandboxed grant (`rl module unsandboxed
   plan|grant|revoke`, typed API and desktop UI) overrides guest placement for a granted package
   outside `in-process`/`force-guest`; protected release members stay in-process and are not
   grant-eligible. Guest placement is Linux x86-64 only. Official and third-party packages are
   accepted with or without grants; official packages without grants are transitional in-process
   only and not `force-guest` eligible. New or migrated official games must ship signed grants and
   pass guest acceptance. Use the generic guest seams (`IExternalHandoff`, `ISelectedFileAccess`,
   launch
   `Arguments`, `IAccountLaunchWorkflow` with manifest-declared account capabilities, `usage: http`
   credential grants with secret-looking declared host settings, supported contributions, contract
   extension points, including ContractGen v2 `extensionPoints` declarations with generated typed
   provider/client adapters); legacy CLR extension points are in-process only
   (`guest.legacy-extension-point`). `usage: launch`/`tool` credential grants and direct guest
   broker material/token calls remain unsupported.

**Exit evidence:** the module builds with warnings as errors; conformance and the first host test
pass; every refusal returns a typed code and a `Next` command.

## Phase 5 - Prove behavior

| Rung | Command | Proves |
|---|---|---|
| Source gate | `rl module check <dir> --tests` | Manifest, build, tests, entry/dependency ABI |
| Load probe | `rl module check <dir> --tests --load` | Structural entry metadata check; no assembly is loaded or module code executed |
| Acceptance | module-owned tests with temp root, kernel workspace, fake HTTP/process | Install, launch, content, save, refusal and recovery |
| Guest acceptance | module-owned guest-runtime registration and acceptance tests in CI (Linux x86-64) | Same code passes guest acceptance; CI covers both guest and in-process placements for grants-bearing official games |
| Package gate | `rl dev audit <dir>` or `tools/rook audit <dir>` | Source policy, check, pack, verify and a native registry gate in one scorecard |
| Repository | owning repo gate (`rook/gate.sh`, `rook-games/gate.sh`, ...) | The whole repository's contract |

Every rung must pass after the last edit. A skipped rung names why. A green unit test is not a live
install or launch claim.

## Phase 6 - Package and publish

```bash
rl module check ~/src/Acme.Game --tests --load
tools/rook dev ~/src/Acme.Game -- --json commands
tools/rook audit ~/src/Acme.Game
rl module pack ~/src/Acme.Game --key publisher.pem
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned
rl dev registry check ~/registry --trust-key publisher-public.pem
```

`tools/rook dev` delegates to `rl dev run`: the native module packs the exact archive, stages it
beside the bundled modules and runs the nested launcher. `tools/rook audit` delegates to
`rl dev audit` and prints its native checks, hard failures and warnings; `--report FILE` keeps the
JSON scorecard. Both commands need the optional native `dev` module (`rl module registry install dev`,
or build and install the package from a `rook-modules` checkout). Without it they fail with that
install path instead of falling back to a second policy.

The launcher builds, publishes, strips host-owned assemblies, writes `provenance.json`, signs the
canonical descriptor (signature version 6) when a key is supplied, and writes an archive with stable
ordering and timestamps. The registry check reads the exact archive bytes, manifest, ABI, provenance
and signature before a builder signs the child document. Hosting and registry publication follow
`rook-packaging-registry`; the official registry builder remains in `rook-registry`.

**Exit evidence:** pinned verification passes; a clean `RL_MODULES` root installs and lists the
module.

## Phase 7 - Support and feed the platform

**Skill:** `rook-troubleshooting`.

- Reproduce with `--json`, `rl doctor`, `rl module list --health` and the narrow test.
- Classify: module author error, platform defect, documentation gap or environment skew.
- If the platform made the correct path harder, add a platform friction entry. If the devkit
  guidance was wrong, fix the skill and run the persona simulation that covers it. The role-bound
  protocol, scorecard and red-result triage are in
  [`AGENT-SIMULATION.md`](AGENT-SIMULATION.md).

**Exit evidence:** the original failing command succeeds, or the report names the platform defect,
the evidence and the workaround with a removal condition.

## Prove the external path

`tests/external.sh` exercises the whole loop without a Rook source checkout: it scaffolds a module
from the packaged SDK feed, asserts package-only references, restores and tests it with an isolated
cache, then runs `rl module check --tests` and `rl module pack`. It needs only a contract-5 `rl` and
its `sdk-feed/`:

```bash
RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed ./tests/external.sh
```

A green run prints one `EXTERNAL GREEN` line. Scope, exit codes and the deliberate exclusions are
in [`EXTERNAL.md`](EXTERNAL.md). The source-checkout path remains `tests/platform.sh`.

## Manifest and host pre-flight

```bash
./tools/rook schema --output module.schema.json
./tools/rook schema --grants
./tools/rook grants ~/src/Acme.Game
./tools/rook compat ~/src/Acme.Game
./tools/rook logs --profile /tmp/rook-dev
```

`schema` emits the exact manifest JSON Schema from the launcher (`--grants` emits the sandbox grants schema). `grants` delegates to `rl module grants` and displays the declared noun grants; it does not validate a second policy, and the declaration is not self-granted authority or a placement selector. `compat` checks a source tree or
archive against the running host's contract, schema, `minHostApi`, execution mode and platform
without loading it. `logs` reads the profile daemon log or lists child process logs; a missing log is
a normal result, not an error.

## Parallel work

The workspace is a multi-repository product. Parallel agents get disjoint files; one integration
owner per repository reconciles the tree. Never run `dotnet build` or `dotnet test` in parallel in
the same tree: shared `obj/`/`bin/` and MSBuild node reuse make results untrustworthy. Run the owning
gate once, at the join.

## Why the loop works

1. `doctor` turns environment confusion into one line with a fix.
2. The decision tree prevents building a compiled module for a game that should be a data pack.
3. `rl module new --template game|extension` produces a project that restores the bundled SDK feed.
4. The brief forces design questions before code.
5. The skills name the exact seam for each requirement.
6. `rl module check`, `pack` and `verify` make "it works" a command.
7. Troubleshooting turns a failure into a fix or a recorded platform gap.
