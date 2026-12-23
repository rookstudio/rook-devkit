---
name: rook-orientation
description: Start here for any Rook task. Identifies the owning repository, establishes the launcher, states the platform's reuse and friction rules, and routes to the right development skill.
---

# Rook orientation

Rook is a local-first, modular gaming platform. The launcher (`rl`) is a host; games, account
providers and other capabilities arrive as startup modules. The base artifact is deliberately
game-free. This skill is the map and the router. Load one implementation skill after it, not all
of them.

## 1. Establish the environment before reading code

```bash
./tools/rook doctor
rl --version
# rl <version> (module contract 5; contracts 5.0.0)
```

Module work uses the installed launcher release; a source checkout is only for platform work. A
module built for another contract major is refused by the loader before its type is constructed
(`MODULE_ABI_MISMATCH`); there is no negotiation. Read `docs/COMPATIBILITY.md`.

For a clean smoke root, run commands with an empty module root:

```bash
clean=$(mktemp -d)
RL_MODULES="$clean" rl status
```

## 2. Find the owning repository

| Change | Repository | Path |
|---|---|---|
| A compiled game's install, launch, mods, status, commands | `rook-games` | `games/<id>/` |
| A shared/generic account provider, store provider, library provider, family data pack | `rook-modules` | `modules/`, `src/`, `registries/` |
| A game-specific account provider, native codec or required privileged helper | The game package | `games/<game>/modules/...` + `components.json` |
| Host, kernel, CLI, platform modules, module loader | `rook` | `src/`, `modules/` |
| ABI, command/kernel/game contracts, vocabulary | `rook-core` | `src/` |
| Signed index, child registries, revocation/feed | `rook-registry` | `registries/`, `index.json` |
| Agent environment and compatibility guidance | `rook-devkit` | `skills/`, `docs/`, `tools/` |

Hard rule: no game name, game package, game adapter or game-specific branch in `rook/`,
`rook-core/` or `rook/src/Re.Module.Sdk`. If two games need the same primitive, the primitive moves
to the SDK or a shared module first.

## 3. Route the task

| Task | Skill |
|---|---|
| Decide data pack vs extension vs compiled game vs platform change; pick contracts | `rook-module-design` |
| Add or fix a compiled game | `rook-game-integration` |
| Loaders, mods, content apply/edit/update, saves, backups, diagnostics, captures | `rook-content-mods` |
| Account providers, offline identities, session broker, launch credentials | `rook-accounts-identity` |
| Conformance, host tests, acceptance, gates, baselines | `rook-testing-verification` |
| Sign, package, registry, trust, release | `rook-packaging-registry` |
| Change Rook itself, contracts, workspace conductor | `rook-platform-contrib` |
| A module does not load, a command is missing, a launch is refused | `rook-troubleshooting` |
| Deliver end to end with no human answering design questions | `rook-autonomous-delivery` |

If the task is a typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore game, stop:
the answer is a recipe data pack, not a compiled module. Read `rook-module-design` section 1.

## 4. Golden rules

1. **Reuse before build.** Search the platform for an existing general seam before adding a
   mechanism. A module owns game-specific facts; Rook owns install, launch, accounts, content,
   saves, updates, diagnostics, status projection and CLI/GUI generation. If the seam is missing or
   awkward, record it in `ROOK-FRICTION.md` and propose the generalized mechanism instead of
   copying a per-game implementation.
2. **Declarations, not branches.** A module declares command groups, commands, payload types,
   game status and capabilities. The CLI and GUI are generated. A new game never edits
   `Re.Cli.App` or adds a core command.
3. **One game card.** A `kind: "game"` module contributes exactly one `IGameStatus` via
   `builder.AddGame(...)`. Every optional capability (content, saves, backup, diagnostics,
   captures, updates, share, netplay, targets) is implemented on that same object. There is no
   second registration.
4. **Inspect is local and read-only.** `IGameStatus.InspectAsync` reads durable local state. No
   network, no writes, no process start. It is called for `rl status`, `rl overview` and the GUI.
5. **Consent is typed.** Network needs `--allow-sources`/`--allow-network`, process start needs
   `--allow-launch`, destruction needs `--yes`, downloads need `--allow-download`. Declare flags
   with `ParamEffect` for the surface; the handler must still refuse without them.
6. **Effects have an owner.** Use the kernel plan/workflow for install and launch when the game is
   launcher-managed. Store-owned handoffs say so. A module that writes or starts a process itself
   owns its recovery and must not pretend the kernel covered it.
7. **Secrets stay at the process boundary.** Account tokens and credentials go through the scoped
   vault, `AccountSessionLease` or `LaunchDescription.Secrets`. Never in argv, environment
   literals, facts, JSON, logs or the journal.
8. **Placement is host policy after admission.** Signatures and manifests are admission control.
   Every game module — official and third-party — uses the same authoring and
   `IModuleConfiguration` API; official status changes admission, trust and placement only, never
   the module API surface. `sandbox.grants.json` is a signed capability declaration for guest
   execution, not a module-selected mode and not an authority grant; host consent, admission and
   placement decide use. Third-party modules without grants run in-process with the full API by
   default; signed grants opt them into guest placement and acceptance. `modules.placement`
   (`RL_MODULE_PLACEMENT`) selects `official-guest` (default: granted modules -> guest when
   available; ungranted and guest-unavailable -> in-process), `official-in-process` (official
   add-ons trusted fast path; third-party modules keep the grant/no-grant ladder), `in-process`
   (compatibility escape hatch disabling the guest sandbox for every admitted module) or
   `force-guest` (signed grants and guest runtime required, no in-process fallback). Account
   providers, store integrations and daemon handlers are in-process only. An explicit per-module
   unsandboxed grant (CLI/API/backend/desktop UI) overrides guest placement for a granted package
   outside `in-process`/`force-guest`; protected release members stay in-process and are not
   grant-eligible; guest placement is Linux x86-64 only. On platforms without a guest runtime,
   granted and ungranted modules resolve in-process under the non-strict policies; `force-guest`
   refuses with no in-process fallback. Official packages are accepted with or without grants;
   official packages without grants are transitional in-process only (not `force-guest` eligible);
   new/migrated official games must ship signed grants and pass guest acceptance, and CI covers both
   placements. Do not describe an in-process module as sandboxed or claim guest isolation on a
   platform without a guest runtime. A dangerous unsandboxed opt-in has full launcher-user rights;
   signature is
   admission control, not a sandbox. Use generic guest seams (`IExternalHandoff`,
   `ISelectedFileAccess`, launch `Arguments`, supported contributions, contract extension points);
   legacy CLR extension points are in-process only (`guest.legacy-extension-point`).
9. **The gate is the authority.** A green build is not a green platform claim. Run the narrow
   tests first, then the owning repository gate once, after the last edit.
10. **English only.** Docs, comments, test names and commit messages.

### Friction log

When a shared seam is missing, awkward, or forces a duplicate, append an entry without asking:

```bash
./tools/rook friction add "Short title" --area install   --observed "what happened" --seam "the generalized mechanism Rook should own"
```

`ROOK-FRICTION.md` is local and append-only. The devkit never uploads it. Remove secrets and
personal paths before sharing it; a repeated workaround is platform evidence, not a module feature.

## 5. Current contract facts

- `ModuleContract.Version` is `5`.
- `Re.Module.Contracts` / `Re.Module.Sdk`: the launcher's published package line (`0.1.0-pre`), assembly `5.0.0.0`.
- Manifest schema 5 is exact and current; schema 1-4 are refused. Unknown fields are rejected. Schema 5 carries typed `requires` dependencies, package format 2 and signature version 6.
- A game manifest declares `kind: "game"` and schema 5 `contributes.games`; the loader compares
  declared ids with `AddGame` exactly.
- A module implements `ILauncherModule.Configure(IModuleConfiguration)`; commands use `[Command]` with typed payloads.
- `rl module new --template game|extension` writes both shapes; a game owns one catalog card, an
  extension contributes commands or shared providers without one. The scaffold writes schema 5,
  package format 2, `minHostApi` 5, generated tests, `AGENTS.md` and README, and ships **without**
  `sandbox.grants.json` so it starts in-process with the full API.
- Placement is host policy, not a manifest or grants choice: `modules.placement`
  (`RL_MODULE_PLACEMENT`) is `official-guest` (default: granted -> guest when available; ungranted
  and guest-unavailable -> in-process), `official-in-process`, `in-process` (guest sandbox
  disabled for every admitted module) or `force-guest` (signed grants and guest runtime required,
  no in-process fallback). Official and third-party modules follow the same grant/no-grant ladder;
  ungranted third-party modules run in-process with the full `IModuleConfiguration` API, and signed
  grants opt them into guest placement. An explicit per-module unsandboxed grant (`rl module
  unsandboxed plan|grant|revoke`, typed API and desktop UI) overrides guest placement for a granted
  package outside `in-process`/`force-guest`; protected release members stay in-process and are not
  grant-eligible; guest placement is Linux x86-64 only. On platforms without a guest runtime,
  granted and ungranted modules resolve in-process under the non-strict policies; `force-guest`
  refuses grants-bearing modules with no in-process fallback. Official packages are accepted with or
  without grants; official packages without grants are transitional in-process only and not
  `force-guest` eligible; new or migrated official games must ship signed grants and pass guest
  acceptance, with CI covering both placements.
- Official migration status: Sunrise, SS14, the HoYo family (Genshin, Honkai, HSR, ZZZ), RimWorld,
  Terraria, Minecraft, Hytale and DRG carry grants and guest tests. Hytale's `accounts.hytale`
  and SS14's `accounts.ss14` account providers are host-trusted components inside the single
  `hytale` and `ss14` game packages (`components.json`), not guest contributions; those
  components are skipped under `force-guest`. DRG's required `drg-codec` pak codec is a host-trusted component inside the
  single `drg` package (`components.json`) using `ExtensionOperationScope` for on-disk files;
  `force-guest` refuses/skips it and DRG pak operations fail closed there while the main guest
  module still loads. `drg-mint` is an independent optional package contributing through
  `drg/integration@2` without modifying DRG source.
- Guest seams: launch `Arguments`, generic `IExternalHandoff` (declared `store-app`/
  `external-uri` launchables + one-shot dispatch consent), `ISelectedFileAccess` (exact selected
  input/output paths; `ParamControl.File`/`Directory`, output needs `ParamEffect.Write`/`Delete`;
  CLI resolves relative parameters against host cwd while daemon-originated relative invocations
  remain uncovered), `IAccountLaunchWorkflow` (bounded account id + manifest-declared
  capability + parameters + distinct material-name→placeholder map; host injects
  `LaunchSecretMaterial` placeholders at the process boundary and returns only explicitly `Secret:
  false` visible facts; direct guest broker material/token calls refused), `sandbox.grants.json`
  credentials (`usage: "http"` header bindings with secret-looking declared host `setting` and
  optional `prefix`, injected per request/redirect hop; `usage: "launch"`/`"tool"` secret-looking
  declared host settings with bounded placeholders injected/substituted and censored host-side;
  values never guest-visible and `launchable.process-start` does not inject), forwarded
  share/server-browser(+join)/netplay/attachments, and the generic bounded-JSON contract
  extension-point lane (`IExtensionContractRuntime`; legacy CLR extension points are in-process
  only and guests reject them with `guest.legacy-extension-point`). Supported guest contributions
  include launch extensions; unsupported guest families:
  `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads and documents use
  host-owned chunked blob staging under the unchanged 48 KiB inner request and 64 KiB host-call
  envelopes; guest share apply receives host-derived one-shot dispatch consent only for declared
  source prefixes and launchables needed by the approved apply. ContractGen schema v2 accepts
  optional `extensionPoints` declarations and generates typed provider/client adapters with payload
  validation for their named operations, while the generic lane still carries bounded opaque strict
  JSON. Secret-looking module settings are withheld from guest bootstrap/config.
- Command ids are `re.product/<root>.<path>`; the root must equal a `ModuleCommandGroup.Name`.
- Account/share/game contributions apply only after the whole module load succeeds.
- `Re.Module.Testing` is the optional host-test package for module authors; it is not a sandbox.

## 6. The shortest useful verification

```bash
rl module check <module> --tests     # manifest, build, tests, ABI
rl module check <module> --tests --load
rl module pack <module>              # package gate
<owning repo>/gate.sh                # only after the last edit, at the join
```

For a game, also confirm the full journey: `rl status` lists it, the next command is pasteable,
`rl <game> --help` names the commands, `--json` returns the same facts.

## Next

- New work: `rook-module-design`.
- Existing game work: `rook-game-integration`.
- Unknown failure: `rook-troubleshooting`.
- Platform internals: `rook-platform-contrib`.
- No human in the loop: `rook-autonomous-delivery`; the capability index is
  [`../../docs/CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md).

Full references: `docs/PLATFORM-MAP.md`, `docs/COMPATIBILITY.md`, `docs/WORKFLOW.md`.
