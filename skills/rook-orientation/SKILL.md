---
name: rook-orientation
description: Start here for any Rook task. Identifies the owning repository, detects source vs release host lines, states the platform's hard rules, and routes to the right development skill.
---

# Rook orientation

Rook is a local-first, modular gaming platform. The launcher (`rl`) is a host; games, account
providers and other capabilities arrive as startup modules. The base artifact is deliberately
game-free. This skill is the map and the router. Load one implementation skill after it, not all
of them.

## 1. Establish the environment before reading code

```bash
command -v rl && rl --version
# rl 1.0.0 (module contract 2; contracts 2.0.0)      <- release line
# rl 0.1.0-pre (module contract 3; contracts 3.0.0)  <- current source line

./tools/rook doctor
```

Two host lines exist. They are not interchangeable:

| Mode | Host | SDK | Use |
|---|---|---|---|
| Source | `0.1.0-pre`, contract 3 | `0.1.0-pre`, project references or `rook/artifacts/sdk-feed` | Work on `main`, first-party modules, current contracts |
| Release | `1.0.0`, contract 2 (observed) | the published line that host speaks | A module for users of that release |

A module built for contract 2 is refused by a contract-3 host before its type is constructed
(`MODULE_ABI_MISMATCH`). There is no negotiation. Read `docs/COMPATIBILITY.md` before choosing.

If you work in a source checkout and the user module root contains a different contract line, run
commands with a clean root:

```bash
mkdir -p /tmp/rook-empty-modules
RL_MODULES=/tmp/rook-empty-modules <rook>/artifacts/rl-publish/rl status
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

If the task is a typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore game, stop:
the answer is a recipe data pack, not a compiled module. Read `rook-module-design` section 1.

## 4. Golden rules

1. **Declarations, not branches.** A module declares command groups, commands, payload types,
   game status and capabilities. The CLI and GUI are generated. A new game never edits
   `Re.Cli.App` or adds a core command.
2. **One game card.** A `kind: "game"` module contributes exactly one `IGameStatus` via
   `builder.AddGame(...)`. Every optional capability (content, saves, backup, diagnostics,
   captures, updates, share, netplay, targets) is implemented on that same object. There is no
   second registration.
3. **Inspect is local and read-only.** `IGameStatus.InspectAsync` reads durable local state. No
   network, no writes, no process start. It is called for `rl status`, `rl overview` and the GUI.
4. **Consent is typed.** Network needs `--allow-sources`/`--allow-network`, process start needs
   `--allow-launch`, destruction needs `--yes`, downloads need `--allow-download`. Declare flags
   with `ParamEffect` for the surface; the handler must still refuse without them.
5. **Effects have an owner.** Use the kernel plan/workflow for install and launch when the game is
   launcher-managed. Store-owned handoffs say so. A module that writes or starts a process itself
   owns its recovery and must not pretend the kernel covered it.
6. **Secrets stay at the process boundary.** Account tokens and credentials go through the scoped
   vault, `AccountSessionLease` or `LaunchDescription.Secrets`. Never in argv, environment
   literals, facts, JSON, logs or the journal.
7. **Trusted code, not sandbox.** Signatures and manifests are admission control. Modules run
   in-process with the user's privileges. Do not describe a module as sandboxed.
8. **The gate is the authority.** A green build is not a green platform claim. Run the narrow
   tests first, then the owning repository gate once, after the last edit.
9. **English only.** Docs, comments, test names and commit messages.

## 5. Current contract facts

- `ModuleContract.Version` is `3`.
- `Re.Module.Contracts` / `Re.Module.Sdk`: package `0.1.0-pre`, assembly `3.0.0.0`.
- Manifest schema 3 is current on the source line; schema 1/2 still load there. The `1.0.0`
  release line accepts schema 1 only. Unknown fields are rejected.
- On contract 3, a game manifest declares `kind: "game"` and schema 3 `contributes.games`; the
  loader compares declared ids with `AddGame` exactly. The `1.0.0` line has no catalog field.
- Manifest schema 3 is current; schema 1/2 still load. Unknown fields are rejected.
- A game manifest declares `kind: "game"` and schema 3 `contributes.games`; the loader compares
  declared ids with `AddGame` exactly.
- Command ids are `re.product/<root>.<path>`; the root must equal a `ModuleCommandGroup.Name`.
- Account/share/game contributions apply only after the whole module load succeeds.
- `Re.Module.Testing` is project-reference only; it is not a NuGet package and not a sandbox.

## 6. The shortest useful verification

```bash
dotnet test <module tests>           # conformance + host journey
./tools/rook verify <module> --tests # manifest + project shape + tests
<owning repo>/gate.sh                # only after the last edit, at the join
```

For a game, also confirm the full journey: `rl status` lists it, the next command is pasteable,
`rl <game> --help` names the commands, `--json` returns the same facts.

## Next

- New work: `rook-module-design`.
- Existing game work: `rook-game-integration`.
- Unknown failure: `rook-troubleshooting`.
- Platform internals: `rook-platform-contrib`.

Full references: `docs/PLATFORM-MAP.md`, `docs/COMPATIBILITY.md`, `docs/WORKFLOW.md`.
