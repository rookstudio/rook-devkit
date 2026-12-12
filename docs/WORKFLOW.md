# The Rook development workflow

A complete loop from "I have an idea" to "a signed module a user can install" and back to support.
Each phase names its skill, its output and the evidence that ends it. Skipping a phase is allowed
only when the task genuinely does not reach it.

## Phase 0 - Orient

**Input:** a request, a bug report or an idea.
**Skill:** `rook-orientation`.
**Do:**

```bash
./tools/rook doctor
./tools/rook version
```

On Windows PowerShell run `.\tools\rook.ps1 doctor` and `.\tools\rook.ps1 version`. The devkit
requires Git for Windows and uses the same Bash implementation; do not translate commands
into a second toolchain.

Read the repository map (`docs/PLATFORM-MAP.md`) and decide which repository owns the behavior.

**Output:** one sentence naming the owning repository and the layer (game, module, host, kernel,
contract, docs).
**Exit evidence:** `doctor` names the source checkout and built launcher; a local legacy `rl` is treated as withdrawn, not as a target.

## Phase 1 - Decide the integration level

**Skill:** `rook-module-design`.
**Questions:**

1. Is this a typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore game? If yes, the
   answer is a **recipe data pack** in `rook-modules`, not a compiled module. Generated packs are
   never hand-edited; curated exceptions go in `rook-modules/modules/Re.Module.Recipes/catalog/overrides.json`.
2. Does the game need a launcher-managed install, a native process, a custom protocol, a store
   handoff with Rook-owned integration files, or a loader family the pack runtime cannot express?
   If yes, it is a **compiled game** in `rook-games/games/<id>`.
3. Is it an account provider, a store provider, a library provider or another shared capability?
   It is an **extension module** in `rook-modules`.
4. Is it a theme or locale? It is an **asset package** (`kind: "assets"`), not a module.
5. Does the behavior belong to every game? If yes, it is a **platform change** in `rook` or
   `rook-core`, not a module.

**Output:** a filled `templates/module-brief.md` or `templates/game-brief.md`.
**Exit evidence:** the brief names the archetype, the reused seams, the contribution list, the
target model, the effects, the secrets, the refusal codes and the tests. An unresolved item is a
reason to stop, not a note to fix later. A missing shared seam gets a `ROOK-FRICTION.md` entry.

## Phase 2 - Design the seam

**Skill:** the chosen integration skill (`rook-game-integration` or `rook-module-design`).
**Do:**

- Choose the archetype from `skills/rook-game-integration/references/archetypes.md`.
- Pick capabilities from the matrix. Implement only what the game can prove; do not fake an empty
  capability.
- Map every effect to a seam: kernel plan, launch workflow, content apply, save snapshot, backup,
  daemon operation.
- Map every secret to `LaunchDescription.Secrets` or the account session lease. Never to arguments,
  environment literals, facts or JSON.
- Name the refusal codes and their `Next` command.
- Name the tests that prove consent refusal, recovery and the happy path.

**Output:** a module design with file layout, ids, contribution list and test plan.
**Exit evidence:** a reviewer can answer "what happens on cancel, crash and missing consent" from
the design alone.

## Phase 3 - Scaffold

**Skill:** `rook-game-integration`.
**Do:**

```bash
./tools/rook new-game Acme.Game --source /path/to/rookstudio/ws/rook --output ~/src
```

There is no release scaffold. The tool runs `rl module new` with a local contracts project; the
generator emits schema 3 with `contributes.games`, a unique command root and an inferred host test.
The devkit adds the `Re.Module.Sdk` reference, a display name, `GAME-BRIEF.md` and
`ROOK-FRICTION.md`.

**Output:** a buildable project, a conformance test, a host test and a manifest.
**Exit evidence:** `dotnet test` of the generated test project passes; `tools/rook verify` accepts
the source tree and says `trust-only passed` for the package. Add `--load` when you want the
production loader to prove entry and registration without installing.

## Phase 4 - Implement the module

**Skills:** `rook-game-integration`, then `rook-content-mods` and `rook-accounts-identity` for
their seams.
**Order:**

1. Identity and manifest: module id, group, assembly, entry, catalog id, ordering.
2. `ILauncherModule.Register`: resolve only the services you use; add plugins, game, probes,
   daemon handlers, account/share/netplay/browser contributions.
3. `IGameStatus.InspectAsync`: local state, ordered steps, install evidence, capabilities, targets,
   selected identity/subject, typed next command.
4. Domain/ecosystem: subject kinds, storage boundary, plan, launch description and start. If the
   game has no domain project, keep it a façade rather than collapsing everything into the status
   object.
5. Product commands: `[Command]`, `ProductCommand`, typed results, fetch page, consent flags.
6. Capabilities: content, saves, backup, diagnostics, captures, updates, verify, versions, share,
   netplay, server browser. Each is optional; each must refuse correctly when unsupported.
7. Doctor probes and daemon operations for background or long-running work.

**Output:** the feature complete against the brief.
**Exit evidence:** the module builds with warnings as errors; conformance and the first host test
pass; every refusal path returns a typed code and a `Next` command.

## Phase 5 - Prove behavior

**Skill:** `rook-testing-verification`.
**Ladder:**

| Rung | Command | Proves |
|---|---|---|
| Conformance | `dotnet test` on the module test project | Shape: registration, ids, routes, presence |
| Host journey | `ModuleTestHost` tests | Real host/parser/dispatcher over an in-memory platform |
| Acceptance | module-owned tests with temp root, kernel workspace, fake HTTP/process | Install, launch, content, save, refusal and recovery behavior |
| Package | `tools/rook verify <dir> --tests --load` (source line), then `tools/rook package` | Manifest, references, entry/registration and package shape |
| Repository | owning repo gate (`rook/gate.sh`, `rook-games/gate.sh`, ...) | The whole repository's contract |

**Output:** tests and captured command output.
**Exit evidence:** every rung passes after the last edit. The report names the exact commands and
results. A skipped rung names why.

## Phase 6 - Package and publish

**Skill:** `rook-packaging-registry`.
**Do:**

1. Set the manifest version; it drives the assembly version and the archive name.
2. Publish `Release`, strip host-owned assemblies, add provenance, sign with your key (version 3
   for pinned trust), tar deterministically.
3. Put the archive in `registries/<publisher>/packages/`, write the module offer, build the child
   registry.
4. Host the child registry over HTTPS, or submit the source entry to the official staging tree if
   you are an official publisher.
5. A user installs with `rl module registry install <id> --registry <url>` under the matching trust
   anchors, or `rl module install <archive>` locally.

**Output:** a signed archive and a registry document.
**Exit evidence:** `rl module verify` passes under `RL_MODULE_TRUST_MODE=pinned` with your public
key; a clean `RL_MODULES` root installs and lists the module.

## Phase 7 - Support and feed the platform

**Skill:** `rook-troubleshooting`.
**Do:**

- Reproduce with `--json`, `rl doctor`, `rl module list --health` and the narrow test.
- Classify: module author error, platform defect, documentation gap or environment skew.
- If the platform made the correct path harder, add a friction entry to
  `rook/workspace/friction/ledger/` naming the symptom, cause, resolution and guard.
- If the devkit's guidance was wrong, fix the skill and run the persona simulation that covers it.

**Output:** a fixed module or a precise upstream report.
**Exit evidence:** the original failing command now succeeds, or the report names the platform
defect, the evidence and the workaround with a removal condition.

## Parallel work

The workspace is a multi-repository product, not a monorepo. Parallel agents get disjoint files;
one integration owner per repository reconciles the final tree. Never run `dotnet build` or
`dotnet test` in parallel in the same tree: shared `obj/`/`bin/` and MSBuild node reuse make every
result untrustworthy. Run the owning repository's gate once, at the join.

## The loop that attracts users

A new contributor should reach a running module without reading the platform source. The devkit is
designed for that path:

1. `doctor` turns environment confusion into one line with a fix.
2. The decision tree prevents the most expensive mistake: building a compiled module for a game
   that should be a data pack.
3. The scaffolder produces a buildable project instead of a template that fails restore.
4. The brief forces the design questions before code.
5. The skills name the exact seam for each requirement, so an agent does not invent one.
6. The verification ladder makes "it works" a command, not a claim.
7. The packaging path produces a signed artifact a real user can install.
8. The troubleshooting skill turns a failure into a fix or a recorded platform gap.

When a step in that loop is slow, the devkit is the place to fix the guidance; when the platform
itself is the cause, the friction register is the place to record it. The funnel, personas and
signals are in [`ADOPTION.md`](ADOPTION.md).
