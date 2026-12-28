---
name: rook-platform-contrib
description: Change Rook itself: host, kernel, contracts, SDK, platform modules, CLI, workspace conductor or contract locks. Use when the behavior must exist for every game/module, when a public contract moves, or when a cross-repository change needs sequencing.
---

# Contributing to the Rook platform

For changes inside `rook`, `rook-core`, platform modules and workspace conductor. Game-specific changes belong in `rook-games`; providers in `rook-modules`. Read `rook/AGENTS.md`, `rook/CONTRIBUTING.md`, `rook/docs/app-invariants.md`, `rook/workspace/README.md` before editing; this skill is the operational route through them.

## 1. Where the change belongs

| Change | Repository / project |
|---|---|
| Module entry, command/kernel/game contract, vocabulary | `rook-core/src/*` |
| Contract package facade, conformance, command ergonomics | `rook/src/Re.Module.Contracts` |
| Full game SDK bundle / compatibility shim | `rook/src/Re.Module.Sdk` |
| Host plugin broker, policy, command registry | `rook/src/Re.Host` |
| Journal, realms, capabilities, store, process supervision | `rook/src/Re.Kernel` |
| Reconciliation, launch workflow, operations, diagnostics | `rook/src/Re.Application` |
| Product contracts, presentation, library authority | `rook/src/Re.Product` |
| XDG paths, SQLite state, secret service, process sessions | `rook/src/Re.Platform.Local` |
| CLI surface, manual, completion, terminal layouts | `rook/src/Re.Cli` |
| Composition root, bundled modules, daemon wiring | `rook/src/Re.Cli.App` |
| Loader, manifest, trust, registry client, `rl module` | `rook/src/Re.Modules` |
| Test host | `rook/src/Re.Module.Testing` |
| Game-free platform modules | `rook/modules/` |
| Cross-repo train, locks, friction, rulesets | `rook/workspace/` |

Direction: `rook-core` never references `rook`; `rook` references core contracts; SDK never references app; no game name in shared code.

## 2. Invariants to preserve
1. No outside effect except through a kernel-issued handle. 2. No effect before read/write set declared and checked. 3. Nothing outside written before intent journalled. 4. Unclosed operation found at startup with exactly one typed outcome. 5. A right is revocable, attenuable, derived from neither name/signature/history. 6. Plugin's only enforced channel to a person is prompt contract. 7. Operation addressable, outlives process, observable from any surface. 8. Surface changes world only through propose/approve; 8b. plugin-facing code references no surface assembly (known Minecraft exception). 9. Any refusal machine-attributable to package/version/contribution. 10. Kernel stores/interprets no domain word.
Structural rules: game-free base, declarations not UI branches, durable effects, product store `user_version = 1` (no migration ladder), no secret in plan.

Sandbox grants and placement: `sandbox.grants.json` is a signed capability declaration for guest execution, not a module-selected mode; v1 schema `protocol/module-grants.schema.json`, `rl module grants <dir>`. Nouns only: `state`, `cache`, `roots`, `origins`, `credentials`, `launchables`, `endpoints`, `exports`; no wildcards; credential origins must be declared in same file. `usage: "http"` requires `header` + secret-looking host `setting` declared in manifest `settings` (optional printable-ASCII `prefix`); host resolves `RL_*`/`RELIB_*`, injects per request/redirect hop only for granted origins, refuses guest same-name header, never exposes secret; missing required/invalid/overlap fails closed. `usage: "launch"`/`"tool"` bind secret-looking setting + distinct bounded `placeholder`; launch injects `LaunchSecretMaterial` via approved workflows (merged with account material), tool substitutes/censors at `process-session.start`; `launchable.process-start` injects none. Host placement `modules.placement` (`RL_MODULE_PLACEMENT`) applies one ladder (`official-guest` default, `official-in-process`, `in-process`, `force-guest`); guest seams/unsupported families/migration/trust rules are canonical in [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md). Declarations never grant authority; never claim they are enforced authority or a placement selector.

An invariant is never deleted to make a suite green. A deliberate gap goes in `rook/docs/known-gaps.md` in the same commit.

## 3. Change recipes
**A. Host capability without contract move:** implement in owning assembly; expose through existing contract/service or new additive interface; seed in `Re.Cli.App` and `ModuleTestHost`; add tests incl. module-facing path; update `docs/module-sdk.md` if observable; no approval baseline change unless public surface changed.
**B. Move module contract (entry surface increments `ModuleContract.Version`; every module rebuilds):** additive first if possible; update baseline `UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests`; record decision `scripts/contracts.sh update <package> --reason "..."`; add/update ADR; unset update vars; `./gate.sh`; `workspace/verify.sh` (contract diff accompanies baseline in same PR); migrate first-party consumers; remove old surface later. Never hand-edit `contracts.lock.json` or `ApprovedApi/*.txt`; after freeze public change needs ADR, version bump, `ROOK_CONTRACT_CHANGE=1` when updating lock.
**C. Loader/manifest schema change:** cut to new exact schema version, keep schema 1-4 refusal explicit, no legacy loading; test every rejection (escape, mismatch, duplicate, cycle, unknown field, signature version, revocation); update `docs/module-sdk.md`, devkit manifest reference, scaffold; keep placement/guest guidance aligned; refused module degrades only itself.
**D. Add platform module:** package + manifest, not core edit; `kind: "extension"` unless game; `distribution: "bundled"` for base, `"registry"` optional; add to solution, gate publish selection, fail-closed tests; prove removal leaves platform usable.
**E. Persistence/product store:** `user_version = 1`, no migration ladder; schema 0/newer refused without modifying file; new component is versioned host component, not new table without store-owner approval; backup copied once per UTC day (newest 7), not a migration.

## 4. Cross-repo sequencing
Add new surface alongside old; merge upstream; migrate/merge consumers; remove old later when unreferenced. `workspace/build-consumers.sh --changed <repo>` builds transitive consumers. Managed repo uses `ref: main` (40-hex pins rejected). Nightly train catches races; red train blocks release.

## 5. Verification
```bash
rook/workspace/verify.sh
rook/workspace/verify.sh --repo rook --allow-dirty   # local state while siblings dirty
cd rook && ./gate.sh
cd rook-core && ./gate.sh
rook/workspace/train.sh        # full train nightly/release
```
Never run full `dotnet build`/`test` in parallel in one tree; do not run gate mid-edit; green build is not production readiness; report exact command, scope, skips.

## 6. Friction register and review
Workaround, pressure-grown contract or escaped bug gets an entry under `rook/workspace/friction/ledger/`: read user module `ROOK-FRICTION.md` first, preserve observed command; fields symptom, cause, resolution, guard (test/check/gate/contract), status (`fixed`/`open`/`accepted`), severity. `friction.py check` runs in `verify.sh` and workspace job; do not edit `INDEX.md` (regenerate with `friction.py render`).
Commits: `<type>(<scope>): <short imperative description>` (`feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`), one logical change per commit, no "wip"/"fix test"/"oops"; main is `main`, feature branch short kebab-case. Review must answer: which invariant/contract touched and proof; affected consumers built; refusal machine-attributable; documented where module author looks; exact owning gate run after last edit.

## 8. Definition of done
- [ ] Owning repo/layer correct; no game name in shared code.
- [ ] Invariants preserved; new gap recorded.
- [ ] Public surface changes move baseline + lock + ADR together.
- [ ] Tests cover behavior and refusal/recovery paths.
- [ ] Consumers build; workspace verify green.
- [ ] Owning gate passes once after last edit; docs/devkit references updated same change.

## References
`rook/docs/app-invariants.md`, `rook/docs/known-gaps.md`, `rook/workspace/README.md`, `rook/workspace/friction/README.md`, `rook/docs/module-sdk.md`, [`references/contract-change.md`](references/contract-change.md).
