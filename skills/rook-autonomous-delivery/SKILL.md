---
name: rook-autonomous-delivery
description: Deliver a Rook module end to end without a human. Use when the task must go from an idea to a proved package autonomously: orient, choose a seam from the capability map, scaffold, implement, run the proof ladder, report evidence and stop.
---

# Autonomous module delivery

Use after `rook-orientation` when no human will answer design questions. The loop is deterministic:
each phase has an entry check, an action and an exit artifact. Do not skip a phase because the
change looks small; skip a *proof rung* only with a named reason.

## 0. Invariants

- Write a brief first with `./tools/rook brief agent --name <task> --role <Role> --output <file>`.
  Its "Files owned" list is the write boundary (`../../templates/agent-role-brief.md`).
- Never edit `rook/`, `rook-core/`, `rook-modules/`, `rook-games/` or `rook-registry/` unless the
  brief says *platform change*. A module owns game-specific facts; Rook owns the shared seams.
- Every claim needs a command, exit status and the narrow evidence. "It should work" is not a result.
- Never invent a type, member or flag. Confirm with `rl <cmd> --help`, `rl --json commands`,
  `./tools/rook capabilities`, or the source path in [`CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md).
- Secrets never enter argv, environment literals, facts, JSON, logs or the journal. Use
  `LaunchDescription.Secrets`, the account session lease or the scoped vault.

## 1. Orient

Entry: a task statement and a writable workspace.

```bash
./tools/rook doctor
rl --version                       # must say module contract 5
./tools/rook capabilities          # roots and routes this host declares
./tools/rook capabilities --installed
```

Exit: one sentence naming the owning repository, the layer (game, extension, platform change) and
the command roots the host actually has.

Recovery:

- `doctor` names a fix: apply that fix and rerun. Do not work around it with a second tool.
- No module-contract `rl`: install the launcher, build the checkout, or pass `--rl <path>`; stop only if
  the brief forbids installing.
- `dev` is missing: install it (`rl module registry install dev`) or continue without dev-only
  rungs and record each skip. `capabilities` and `map` work without it.
- `capabilities` prints "no command catalog": read its stderr; do not scrape `--help` as a fallback.

## 2. Choose the seam

```bash
./tools/rook map                    # path plus section headings
./tools/rook map content            # narrow by capability
```

Open the matching section of [`CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md), then the exact
source file/symbol in a sibling checkout. Record one row per requirement:

| Requirement | Existing seam | Proof command |
|---|---|---|
| | | |

Rules:

- A capability the game cannot prove is not implemented; declare it false and return a typed refusal.
- If no seam fits, append a friction entry and build nothing private:
  `./tools/rook friction add "<title>" --area <area> --observed "<fact>" --seam "<generalized mechanism>"`.
- The archetype decision belongs to `rook-module-design`; read it before treating a recipe game as
  a compiled module.

Exit: the table above, with no empty "seam" cell. Stop if a required seam lives outside the owned
files and the brief did not authorize that repository.

## 3. Scaffold

```bash
rl module new <Id> --output <dir> [--template extension]
# or the devkit wrapper, which also writes the brief and friction log:
./tools/rook new-module <Id> --output <dir> [--template extension]
rl module check <dir> --tests
```

Exit: the generated project builds and its tests pass before any hand edit. If the template is
wrong, delete the scaffold and recreate it; do not rename a game into an extension by hand.

## 4. Implement

Load the implementation skill named by the chosen row (`rook-game-integration`,
`rook-content-mods`, `rook-accounts-identity`, `rook-packaging-registry`). Keep the order:

1. Manifest identity, kind, group and declared settings.
2. `ILauncherModule.Configure(IModuleConfiguration)`: only used services through `builder.Services`,
   one `AddGame` for a game, contributions.
3. `IGameStatus.InspectAsync`: local, read-only, ordered steps and a typed next command.
4. Domain/ecosystem: plan, `LaunchDescription`, start through the kernel or store handoff.
5. Product commands: `[Command]`, `ProductCommand`, typed result, consent effect.
6. Optional capabilities: content, saves, backup, diagnostics, captures, update, verify, versions,
   share, netplay, servers. Each refuses correctly when absent.
7. Doctor probes and daemon handlers for work that must outlive one command.
8. For game modules: use the same authoring and `IModuleConfiguration` API as official modules.
   A new third-party module ships without `sandbox.grants.json` and runs in-process with the full
   API by default. Add signed `sandbox.grants.json` (a capability declaration for guest execution,
   not a module-selected mode or authority grant) only when you want guest placement and can prove
   guest-runtime registration and acceptance. Official grants-bearing games must cover both guest
   and in-process placements in CI. Placement is host policy `modules.placement`
   (`RL_MODULE_PLACEMENT`): `official-guest` default (granted -> guest when available; ungranted
   and guest-unavailable -> in-process), `official-in-process` (official add-ons trusted fast
   path), `in-process` (compatibility escape hatch disabling the guest sandbox for every admitted
   module) or `force-guest` (signed grants and guest runtime required, no in-process fallback).
   Account providers, store integrations and daemon handlers are in-process only. Use the generic
   guest seams (`IExternalHandoff`, `ISelectedFileAccess`, launch `Arguments`, supported
   contributions, contract extension points); legacy CLR extension points are in-process only
   (`guest.legacy-extension-point`).

Exit: `rl module check <dir> --tests` passes with warnings as errors. Recovery:

| Failure | Read | Action |
|---|---|---|
| `MODULE_ABI_MISMATCH` | `../../docs/COMPATIBILITY.md` | Rebuild against `Re.Module.Contracts` 5; never patch the host to accept it |
| Missing dependency | `rl module show <id>`, manifest `after` | Install the dependency or fix ordering; a cycle is a diagnostic, not a retry |
| Command absent | `rl commands`, `rl <root> --help` | Fix the group root / `[Command]` id; do not add a core command |
| Capability never active | `IGameStatus` implementation, `rl kinds` | Implement the interface on the game object; no second registration |
| Secret visible | the projection and `--json` output | Replace the value with `SecretRef`; never log it to debug |

## 5. Prove

Run the narrow rung first. Stop at the first red and fix its cause; do not stack reruns.

| Rung | Command | Pass means | On failure |
|---|---|---|---|
| Conformance | `rl module check <dir> --tests` | manifest, build, tests, ABI | read the first failing check, not the summary |
| Load | `rl module check <dir> --tests --load` | the structural entry metadata check succeeds; no assembly is loaded or module code executed | a metadata mismatch is a real bug; fix the manifest/entry, do not skip `--load` |
| Host journey | `./tools/rook dev <dir> -- --json commands` then `./tools/rook dev <dir> -- --json status` and `./tools/rook dev <dir> -- --json <root> --help` | the module loads in an isolated root, one route answers, status lists the card | if dev is absent, use `rl module check --load` and record the skip |
| Guest acceptance | module-owned guest-runtime registration/acceptance suite in CI on Linux x86-64 (both placements for grants-bearing official games) | same code registers and runs in the guest; host placement selects guest or in-process, never a module choice | fix guest incompatibility or platform controls; never bypass placement policy, and do not claim guest isolation on a platform without a guest runtime |
| Package | `rl module pack <dir>` | archive, provenance and layout written | fix the manifest/packaging policy; do not hand-edit the archive |
| Compat | `./tools/rook compat <dir>` | compatible or warning with a named fact | a hard incompatibility is a host/manifest fix |
| Audit | `./tools/rook audit <dir>` | zero hard failures | read the native check that failed; never add a second policy |
| External | `RL_BINARY=<rl> RL_SDK_FEED=<feed> ./tests/external.sh` | `EXTERNAL GREEN` | scope is package-only; see [`EXTERNAL.md`](../../docs/EXTERNAL.md) |
| Repository | the owning gate | the whole repository contract | run once, after the last edit |

Signed paths:

```bash
rl module pack <dir> --key <publisher.pem>
rl module verify <archive> --trust-key <publisher-public.pem> --trust-mode pinned
./tools/rook registry verify <registry-dir> --trust-key <publisher-public.pem>
```

Iteration tools (both need the native `dev` module):

```bash
./tools/rook watch <dir> --once --command check
./tools/rook bench <dir> --runs 3 --json
```

`watch` reruns the isolated launcher after source changes; `bench` repeats the run and reports
timings. They are conveniences over `rl dev watch|bench`, not gates.

## 6. Report evidence

Return, in this order:

1. **Outcome** - user-visible result in one paragraph.
2. **Files** - every written path with a one-line purpose.
3. **Commands** - exact command, exit status and the narrow observed line per proof rung.
4. **Skips** - each skipped rung and why (for example no source checkout, no publisher key).
5. **Risks** - unproven claims, optional modules absent, platform defects.
6. **Friction** - entries added, each with title and area.

Never report a live install, launch or network result from a unit test. Quote the command and the
field you read; do not paste unrelated logs.

## 7. Stop conditions

Stop and report when any of these is true:

- every rung required by the brief is green - success;
- the next action is a write outside "Files owned";
- the same failure code survives two materially different recovery attempts;
- a secret or consent path cannot be proved without exposing a value;
- the requested behavior contradicts a contract invariant (then name it);
- the brief's non-goals are reached.

Never stop at a plan, a stub, a TODO, a "follow-up", or a question a repository command can answer.
A skipped rung is not a pass; it is a named gap in the evidence.

## Next

- Proof depth or a red conformance/host test: `rook-testing-verification`.
- Signing, registry or release: `rook-packaging-registry`.
- Unknown load/command/launch failure: `rook-troubleshooting`.
- The archetype was wrong: `rook-module-design`.

Protocol for scoring a role-bound run: [`../../docs/AGENT-SIMULATION.md`](../../docs/AGENT-SIMULATION.md).
