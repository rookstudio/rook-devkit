> **Superseded:** the public `1.0.0` artifact was withdrawn. Statements below that treat it as a
> supported release describe the dated simulation, not the current policy. Current guidance is
> source-only; see `docs/COMPATIBILITY.md`.

# Simulation report: 2026-12-12 persona run

The devkit was tested by four independent micro-agents before being declared usable. Each received
a self-contained brief from `prompts/`, read the draft skills, and reported blockers. The findings
below were applied to the devkit; the raw reports are in
[`../simulations/2026-12-12-personas.md`](../simulations/2026-12-12-personas.md).

## Setup

| Item | Value |
|---|---|
| Date | 2026-12-12 |
| Workspace | `_rookstudio` source checkout, contract 3, built `rook/artifacts/rl-publish/rl` |
| Installed host | `rl 1.0.0`, contract 2 (deliberately present to test skew detection) |
| Personas | passerby developer, agentic power user, traditional senior C#, platform maintainer |
| Isolation | Agents wrote only under `/tmp`; no repository edits |
| Verification used | `tools/rook doctor`, `new-game`, generated `dotnet test`, `tools/rook verify`, `rl module verify` |

## Results

| Persona | Outcome | Main result |
|---|---|---|
| Passerby | **Reached a working command** | Scaffold, conformance, a real `rl passerby-game hello world` and `rl status` worked. Found the verifier skipped the launcher check and could hang on a mixed-contract module root. |
| Agentic | **Implemented a 4-test module plus a validated pack document** | Correctly chose a pack for the family layer and a compiled module only for the typed delta. Found the pack/module conflict rule, a missing store-only archetype, `Refusal` without `Next`, and a wrong brief class name. |
| Traditional | **Would not ship the draft** | Found release-line compatibility overstatement, implicit mode selection, installed skills pointing at missing paths, a NuGet config that overwrote the checkout, and the missing simulation evidence. |
| Maintainer | **Blocked the sample design** | Found false store capabilities, `Process.Start`, `File.Copy` content, a Steam ticket in facts, a fake instance and a target/content id mismatch. All are now explicit gates in the skills. |

## Findings and fixes

### Blockers

1. **The repo's gate was red and the promised simulation report was absent.**
   Fixed by this report and the dated raw report; `tests/check.sh` is green.
2. **Source-mode examples passed the workspace root instead of the Rook checkout.**
   Fixed in README, AGENTS, WORKFLOW, ONBOARDING and the game skill. `new-game` now validates the
   checkout and refuses a source-mode request without a matching built binary.
3. **Release `1.0.0` capabilities were described as the source line.**
   The compatibility table is now line-specific: `1.0.0` is contract 2, schema 1 only,
   `minHostApi` 1-2, signature v1/v2. Source is contract 3, schema 1-3, `minHostApi` 1-3, v3 for
   pinned. The trust and admission sections say which line they describe.
4. **Installed skills pointed at `./tools/rook` and `docs/...` that were not installed.**
   The installer now rewrites commands and doc paths to the absolute devkit clone, records a source
   hash for idempotence, and compares the whole skill. A foreign-cwd smoke test passes.
5. **Mode selection was implicit.**
   `--release` forces the installed line. Source mode requires a built contract-3 binary; a
   contract mismatch is refused before scaffolding. Release mode with the installed `1.0.0`
   scaffold builds and its test passes.

### Onboarding and tooling

6. **`tools/rook verify` skipped `rl module verify` and could hang for 60 seconds.**
   It now finds the assembly in the module dir, `publish/` or `bin/`, runs `rl module verify` under
   a fresh `RL_MODULES` root, and reports whether the launcher check ran. Publish verification
   dropped from a timeout to 0.26s.
7. **No local run instructions.**
   `new-game` prints a pasteable `RL_MODULES=<build output> <rl> <group> hello world`, and the
   generated brief has a "Run without installing" section.
8. **The generated status had no next command.**
   The scaffold now points its first status at the example command.
9. **The generated command group was the last namespace segment (`game`), colliding across games.**
   The platform generator now derives it from the module id; the devkit also passes the id
   explicitly so an older CLI still gets the same root.
10. **The NuGet feed recipe overwrote the tracked `rook/nuget.config`.**
    The doc now writes the config in the module directory and restores there.
11. **Prerequisites were unstated.**
    README and ONBOARDING list Bash 5, coreutils, python3, jq, curl, .NET 10, the built binary and
    the sibling `rook-core` for source mode; `doctor` remains the first step.

### Contract judgment

12. **Pack-eligible games could be turned into compiled modules.**
    Added a stop gate: run `rl recipe catalog`, use the pack, and require a `PACK-EXCEPTION.md` for
    a compiled module. Also documented that a pack and a compiled module cannot both own the same
    `eco:<id>`; the registry keeps the first card.
13. **The store-only archetype was missing.**
    Added "Store-owned, no Rook-owned files (status + handoff)": one `Global` target,
    `ExternalStore`, `ManagesInstall/Launch=false`, local store evidence, no `ILaunchable`.
14. **Capability ownership was ambiguous.**
    Added an ownership table: `ManagesInstall` only when Rook writes the install, `ManagesLaunch`
    only when Rook supervises the process, `ExternalStore` for a store-owned card.
15. **Target/identity aliases were possible.**
    Added a decision table: one install has one target family; `Instance` only for materialized
    copies; `Profile` for mod sets; `Global` for one live state; player identity via
    `SelectedIdentity`/`IOfflineIdentities`; server via `SelectedSubject`.
16. **Content seams were unnamed.**
    The content skill now names `IContentDeployment`/`ContentDeploymentEngine`,
    `ContentArchiveInstaller`/`ContentFomodPlanner`, `IThunderstoreClient`/`ThunderstoreResolver`
    and `SteamClient`, and puts the pack decision before a custom content model.
17. **`ProductCommandResult.Refusal` was documented as carrying `Next`.**
    It carries code and message only. The docs now use `Failed(new ProductError(..., Next: ...))`
    when a fixing command must travel.
18. **A Steam ticket looked like a supported capability.**
    The account skill marks `steam:ticket` as no-provider; a Steam-owned game uses
    `ExternalStore="steam"` and never acquires or stores a ticket.
19. **Status truth had no dedicated assertions.**
    The testing skill now requires store-claim, instance-alias, content-target, secret-like-fact,
    idempotent-inspect and next-route assertions in the module suite.
20. **A file-copy content path could pass shape checks.**
    The content skill's hard rules and the maintainer checklist now block `File.Copy`/`Process.Start`
    for store/content paths and require the governed mutation.

### Minor

21. README now says seven findings (four blockers), not four.
22. F6 now states the line-specific `minHostApi` and schema behavior.
23. Codex project scope documents `.rook-devkit/skills`, not `.claude/skills`.
24. The catalog override path is full, not shorthand.
25. The game brief uses the real generated entry type (`{{ENTRY}}`), not `{{NAME}}Module`.
26. README no longer claims "no hidden dependencies"; the prerequisites are explicit.
27. The package verification rung no longer claims `tools/rook verify` proves trust.

## Remaining gaps

- Installed skills reference the devkit clone by absolute path. Moving the clone requires
  reinstalling; this is documented rather than hidden.
- The source platform now emits schema 3 with `contributes.games`, infers the test host from
  `--contracts-project`, and refuses an old ABI before snapshotting. The earlier schema/refs/stall
  gaps are closed; see `docs/UPSTREAM-FINDINGS.md`.
- The `0.1.0-pre` packages are still unpublished on nuget.org. The source CLI auto-detects its
  checkout, so an in-workspace scaffold uses project references without flags; an external author
  still needs the local feed. This is the remaining release blocker.
- The release `1.0.0` generator still emits schema 1; that is correct for a contract-2 host and is
  kept line-specific.
- A second full persona pass is recommended after the next contract bump, not after every wording
  change. The prompts are in `prompts/` and the reports are dated.

## How to rerun

```bash
# from the devkit root
./tests/check.sh

# then run each prompt in prompts/ with a fresh agent, in a temp directory:
#   passerby.md, agentic.md, traditional.md, maintainer.md
```

A rerun is successful when:

- the passerby reaches a working command without reading platform source;
- the agentic persona produces a design whose level decision matches the catalog and whose tests
  pass;
- the traditional reviewer finds no blocker in compatibility, mode selection or installed-skill
  paths;
- the maintainer finds no unaddressed contract violation in the sample design.
