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
| An account provider, store provider, library provider, family data pack | `rook-modules` | `modules/`, `src/`, `registries/` |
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
8. **Placement follows admission.** Signatures and manifests are admission control. Bundled release
   members and approved official add-ons run as trusted in-process code. Registry packages carrying
   `sandbox.grants.json` run in the Linux x86-64 guest runtime when available; unqualified
   platforms refuse guest placement (`sandbox.unavailable`) instead of loading them in-process. Do
   not describe an in-process module as sandboxed or claim guest isolation on an unqualified
   platform.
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
  package format 2, `minHostApi` 5 and `sandbox.grants.json`.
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
