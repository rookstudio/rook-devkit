---
name: rook-autonomous-delivery
description: Deliver a Rook module end to end without a human. Use when the task must go from an idea to a proved package autonomously: orient, choose a seam from the capability map, scaffold, implement, run the proof ladder, report evidence and stop.
---

# Autonomous module delivery

Use after `rook-orientation` when no human will answer design questions. Deterministic loop: each phase has an entry check, action and exit artifact. Do not skip a phase; skip a *proof rung* only with a named reason.

## 0. Invariants
- Write a brief first: `./tools/rook brief agent --name <task> --role <Role> --output <file>`. Its "Files owned" list is the write boundary (`../../templates/agent-role-brief.md`).
- Never edit `rook/`, `rook-core/`, `rook-modules/`, `rook-games/` or `rook-registry/` unless the brief says *platform change*. Module owns game facts; Rook owns shared seams.
- Every claim needs command, exit status and narrow evidence. Never invent type/member/flag: confirm with `rl <cmd> --help`, `rl --json commands`, `./tools/rook capabilities`, or source path in [`CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md).
- Secrets never enter argv, env literals, facts, JSON, logs or journal; use `LaunchDescription.Secrets`, account lease or scoped vault.

## 1. Orient
Entry: task statement + writable workspace.
```bash
./tools/rook doctor
rl --version                       # must say module contract 5
./tools/rook capabilities          # roots/routes this host declares
./tools/rook capabilities --installed
```
Exit: one sentence naming owning repository, layer (game/extension/platform change) and command roots host has.
Recovery: `doctor` names fix -> apply and rerun, no second tool; no module-contract `rl` -> install launcher/build/pass `--rl <path>` (stop only if brief forbids install); `dev` missing -> install (`rl module registry install dev`) or continue without dev-only rungs and record skips (`capabilities`/`map` work without it); `capabilities` prints "no command catalog" -> read stderr, do not scrape `--help`.

## 2. Choose the seam
```bash
./tools/rook map                    # path + section headings
./tools/rook map content            # narrow by capability
```
Open matching section of [`CAPABILITY-MAP.md`](../../docs/CAPABILITY-MAP.md), then exact source file/symbol in sibling checkout. Record one row per requirement: Requirement | Existing seam | Proof command.
- A capability the game cannot prove is not implemented; declare false and return typed refusal.
- No seam? Append friction entry and build nothing private: `./tools/rook friction add "<title>" --area <area> --observed "<fact>" --seam "<generalized mechanism>"`.
- Archetype decision belongs to `rook-module-design`; read before treating recipe game as compiled module.
Exit: table with no empty "seam" cell. Stop if required seam lives outside owned files and brief did not authorize repo.

## 3. Scaffold
```bash
rl module new <Id> --output <dir> [--template extension]
./tools/rook new-module <Id> --output <dir> [--template extension]  # adds brief + friction log
rl module check <dir> --tests
```
Exit: generated project builds/tests pass before hand edit. Wrong template -> delete and recreate; never hand-rename game into extension.

## 4. Implement
Load implementation skill named by chosen row (`rook-game-integration`, `rook-content-mods`, `rook-accounts-identity`, `rook-packaging-registry`). Order: (1) manifest identity/kind/group/settings; (2) `ILauncherModule.Configure(IModuleConfiguration)`: only used services via `builder.Services`, one `AddGame` for game, contributions; (3) `IGameStatus.InspectAsync`: local, read-only, ordered steps, typed next command; (4) domain/ecosystem: plan, `LaunchDescription`, kernel start or store handoff; (5) product commands: `[Command]`, `ProductCommand`, typed result, consent effect; (6) optional capabilities: content, saves, backup, diagnostics, captures, update, verify, versions, share, netplay, servers — each refuses when absent; (7) doctor probes/daemon handlers for work outliving one command; (8) game modules use same API as official; third-party starts without `sandbox.grants.json` and runs in-process with full API. Add signed `sandbox.grants.json` only when you can prove guest-runtime registration/acceptance; host placement policy/guest seams: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md).

Exit: `rl module check <dir> --tests` passes with warnings as errors. Recovery: `MODULE_ABI_MISMATCH` -> rebuild against `Re.Module.Contracts` 5, never patch host; missing dependency -> install/fix ordering (`rl module show <id>`, `after`), cycle is diagnostic not retry; command absent -> fix group root/`[Command]` id, no core command; capability never active -> implement interface on game object, no second registration; secret visible -> replace with `SecretRef`, never log to debug.

## 5. Prove
Run narrow rung first; stop at first red and fix cause, do not stack reruns.

| Rung | Command | Pass means / failure |
|---|---|---|
| Conformance | `rl module check <dir> --tests` | manifest, build, tests, ABI; read first failing check |
| Load | `rl module check <dir> --tests --load` | structural entry metadata check succeeds; no assembly load/execution; metadata mismatch is real bug, fix manifest/entry |
| Host journey | `./tools/rook dev <dir> -- --json commands`, `... --json status`, `... --json <root> --help` | loads in isolated root, route answers, status card; if dev absent use `--load` and record skip |
| Guest acceptance | module guest-runtime registration/acceptance in CI Linux x86-64 | same code registers/runs in guest; host selects placement; fix incompatibility, never bypass policy |
| Package | `rl module pack <dir>` | archive/provenance/layout; fix manifest/packaging policy, no hand-edited archive |
| Compat | `./tools/rook compat <dir>` | compatible or warning with named fact; hard mismatch is host/manifest fix |
| Audit | `./tools/rook audit <dir>` | zero hard failures; read native failing check, no second policy |
| External | `RL_BINARY=<rl> RL_SDK_FEED=<feed> ./tests/external.sh` | `EXTERNAL GREEN`; see [`EXTERNAL.md`](../../docs/EXTERNAL.md) |
| Repository | owning gate | whole repository contract; once after last edit |

Signed paths:
```bash
rl module pack <dir> --key <publisher.pem>
rl module verify <archive> --trust-key <publisher-public.pem> --trust-mode pinned
./tools/rook registry verify <registry-dir> --trust-key <publisher-public.pem>
```
Iteration conveniences (need native `dev`): `./tools/rook watch <dir> --once --command check`, `./tools/rook bench <dir> --runs 3 --json`; wrappers over `rl dev watch|bench`, not gates.

## 6. Report evidence
Return in order: (1) **Outcome** — user-visible result one paragraph; (2) **Files** — every written path + purpose; (3) **Commands** — exact command, exit status, narrow observed line per rung; (4) **Skips** — each skipped rung and why; (5) **Risks** — unproven claims, absent optional modules, platform defects; (6) **Friction** — entries added with title/area. Never report live install/launch/network result from unit test; quote command and field, not unrelated logs.

## 7. Stop conditions
Stop and report when every required rung is green (success); next action writes outside "Files owned"; same failure code survives two materially different recovery attempts; secret/consent path cannot be proved without exposing value; requested behavior contradicts contract invariant (name it); brief's non-goals reached. Never stop at plan/stub/TODO/"follow-up"/question a repo command can answer. Skipped rung is a named gap, not a pass.

## Next
Proof depth/red conformance/host test: `rook-testing-verification`. Signing/registry/release: `rook-packaging-registry`. Unknown load/command/launch failure: `rook-troubleshooting`. Wrong archetype: `rook-module-design`. Protocol for scoring a role-bound run: [`../../docs/AGENT-SIMULATION.md`](../../docs/AGENT-SIMULATION.md).
