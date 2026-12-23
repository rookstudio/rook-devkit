---
name: rook-platform-contrib
description: Change Rook itself: host, kernel, contracts, SDK, platform modules, CLI, workspace conductor or contract locks. Use when the behavior must exist for every game/module, when a public contract moves, or when a cross-repository change needs sequencing.
---

# Contributing to the Rook platform

This skill is for changes inside `rook`, `rook-core`, the platform modules and the workspace
conductor. A game-specific change belongs in `rook-games`; a provider belongs in `rook-modules`.

Read `rook/AGENTS.md`, `rook/CONTRIBUTING.md`, `rook/docs/app-invariants.md` and
`rook/workspace/README.md` before editing. This skill is the operational route through them.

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
| CLI surface, manual, completion | `rook/src/Re.Cli`, `Re.Cli.UiKit` |
| Composition root, bundled modules, daemon wiring | `rook/src/Re.Cli.App` |
| Loader, manifest, trust, registry client, `rl module` | `rook/src/Re.Modules` |
| Test host | `rook/src/Re.Module.Testing` |
| Game-free platform modules | `rook/modules/` |
| Cross-repo train, locks, friction, rulesets | `rook/workspace/` |

Direction: `rook-core` never references `rook`; `rook` references core contracts; the SDK never
references the app. A game name never enters shared code.

## 2. Invariants to preserve

From `rook/docs/app-invariants.md`:

1. No outside effect except through a kernel-issued handle.
2. No effect before its read/write set is declared and checked.
3. Nothing outside is written before the intent is journalled.
4. An unclosed operation is found at startup with exactly one typed outcome.
5. A right is revocable, attenuable, and derived from neither name, signature nor history.
6. A plugin's only enforced channel to a person is the prompt contract.
7. An operation is addressable, outlives the process, and is observable from any surface.
8. A surface changes the world only through propose/approve.
8b. Plugin-facing code references no surface assembly (known Minecraft exception).
9. Any refusal is machine-attributable to package, version and contribution.
10. The kernel stores and interprets no domain word.

Structural rules: game-free base, declarations not UI branches, durable effects, product store
schema `user_version = 1` (no migration ladder), no secret in a plan.

Sandbox grants and placement: `sandbox.grants.json` is a signed capability declaration for guest
execution, not a module-selected mode; v1 is `protocol/module-grants.schema.json` and
`rl module grants <dir>`. Nouns only: `state`, `cache`, `roots`, `origins`, `credentials`,
`launchables`, `endpoints`, `exports`. No wildcards; credentials may reference only origins
declared in the same file. A `usage: "http"` credential grant requires `header` and a
secret-looking host `setting` declared in manifest `settings` (optional printable-ASCII `prefix`);
the host resolves the `RL_*`/`RELIB_*` value and injects it per request/redirect hop only for
granted origins, never exposing it to the guest, and refuses a guest-supplied same-name header;
missing required/invalid/overlapping bindings fail closed. `usage: "launch"`/`"tool"` grants bind a
secret-looking host `setting` and distinct bounded `placeholder`; launch injects
`LaunchSecretMaterial` through approved launch workflows (merged with account material), tool
substitutes/censors placeholders at `process-session.start`, and `launchable.process-start` does
not inject credentials. The host resolves actual
paths/targets and asks consent; host consent, admission and placement decide use. Host placement
policy `modules.placement` (`RL_MODULE_PLACEMENT`) applies one ladder to official and third-party
modules: `official-guest` (default: granted modules -> guest when available; ungranted and
guest-unavailable -> in-process), `official-in-process` (official add-ons trusted fast path;
third-party modules keep the grant/no-grant ladder), `in-process` (compatibility escape hatch:
guest sandbox disabled for every admitted module) or `force-guest` (signed grants and guest
runtime required, no in-process fallback). Ungranted third-party registry modules run in-process
with the full `IModuleConfiguration` API; signed grants opt them into guest placement and
acceptance. An explicit per-module unsandboxed grant (backend/CLI/API/desktop UI) overrides guest
placement for a granted package outside `in-process`/`force-guest`; protected release members stay
in-process and are not grant-eligible; guest placement is Linux x86-64 only. Account providers,
store integrations and daemon handlers are in-process only. Every game module — official and
third-party — uses the same authoring model; guest acceptance is required only when it ships
`sandbox.grants.json` and opts into guest placement. Official status changes admission, trust and
placement only, never the module API surface. Official packages are accepted with or without grants;
official packages without grants are accepted in transition in-process only (not `force-guest`
eligible); new/migrated official games must ship signed grants and pass guest acceptance, and CI
covers both placements. Generic guest seams
implemented: launch `Arguments`, `IExternalHandoff` for declared store-app/external-uri launchables
with one-shot dispatch consent, `ISelectedFileAccess` for exact selected-file stage/export (output
needs `ParamEffect.Write`/`Delete`; CLI resolves relative selected-file parameters against host
cwd while daemon-originated relative invocations remain uncovered), host-resolved credential grants
(`usage: http` header injection; `usage: launch`/`tool` placeholder injection/substitution with
censoring; never visible to the guest; `launchable.process-start` does not inject), the host-proxied `IAccountLaunchWorkflow`
seam (selected/authorized account, manifest-declared capability, bounded request + placeholder
map, process-boundary placeholder injection, only explicitly non-secret visible facts, lease
disposed; direct guest broker material/token calls refused), forwarded share/server-browser
(+join)/netplay/attachments, and the bounded-JSON contract extension-point lane (no fixed point
allowlist; legacy CLR extension points are in-process only and reject in guests with
`guest.legacy-extension-point`; ContractGen schema v2 accepts optional `extensionPoints`
declarations and generates typed provider/client adapters with payload validation for their named
operations). Unsupported guest families remain `accountProvider`, `storeIntegration`,
`daemonHandler`; launch extensions are forwarded in guests. Large share payloads and documents use
host-owned chunked blob staging under the unchanged 48 KiB inner request and 64 KiB host-call
envelopes; guest share apply receives host-derived one-shot dispatch consent only for declared
source prefixes and launchables needed by the approved apply. The per-module unsandboxed opt-in is dangerous (full
launcher-user rights; signature is admission control, not a sandbox), profile-scoped, bound to
exact module identity, requires reviewed plan hash + explicit confirmation (`ConsentGrant` with
`Write` + `Execute`), is invalidated by update/identity change, fails closed on malformed store,
has no guest-failure fallback, and leaves an audited tombstone; `sandbox.grants.json` `exports` is
not a generic contract-enforcement mechanism. Declarations never grant authority; never claim they
are enforced authority or a placement selector.

An invariant is never deleted to make a suite green. A deliberate gap goes in
`rook/docs/known-gaps.md` in the same commit that creates it.

## 3. Change recipes

### A. Add a host capability without moving the module contract

1. Add the implementation to the owning assembly.
2. Expose it through an existing contract/service or a new additive interface.
3. Seed it in `Re.Cli.App` and in `ModuleTestHost`.
4. Add tests, including the module-facing path.
5. Update `docs/module-sdk.md` if a module can observe it.
6. No approval baseline change unless the public surface changed.

### B. Move the module contract

A change to the module entry surface increments `ModuleContract.Version` and requires every module
to rebuild. This is a deliberate, expensive change.

1. Make the change additive first if possible.
2. Update the approval baseline deliberately:
   `UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests`.
3. Record the decision: `scripts/contracts.sh update <package> --reason "..."`.
4. Add/update an ADR in the same repository.
5. Unset update variables; run `./gate.sh`.
6. Run `workspace/verify.sh`; a contract diff must accompany the baseline in the same PR.
7. Migrate first-party consumers in `rook-games`/`rook-modules`; the old surface is removed in a
   later change, not silently.

Never edit `contracts.lock.json` or an `ApprovedApi/*.txt` by hand. After a freeze, a public change
requires the ADR, a version bump, and `ROOK_CONTRACT_CHANGE=1` when updating the lock.

### C. Change the loader or manifest schema

1. Cut to a new exact schema version rather than silently reusing one; the current host accepts
   schema 5 only and refuses earlier schemas without a migration shim.
2. Keep the refusal path for schema 1-4 explicit and named; do not add legacy loading back.
3. Add tests for every rejection path: escape, mismatch, duplicate, cycle, unknown field, signature
   version, revocation.
4. Update `docs/module-sdk.md`, the devkit's manifest reference and any scaffold; keep placement
   policy and guest-acceptance guidance aligned with the devkit.
5. A refused module must degrade only itself; the CLI stays usable.

### D. Add a platform module

1. A module is a package plus manifest, not a core edit.
2. `kind: "extension"` unless it is a game.
3. `distribution: "bundled"` for the base, `"registry"` for optional.
4. Add it to the solution, the gate's publish selection and the fail-closed tests.
5. Prove removal leaves the platform usable.

### E. Change persistence or the product store

- The schema is `user_version = 1`; there is no migration ladder. Schema 0 or a newer schema is
  refused without modifying the file.
- A new component is a versioned component registered through the host, not a new table unless the
  store owner approves it.
- A backup is copied once per UTC day (newest 7). Do not rely on it as a migration.

## 4. Cross-repo sequencing

A breaking upstream change cannot merge atomically with consumers:

1. Add the new surface alongside the old.
2. Merge upstream; migrate and merge consumers.
3. Remove the old surface later, when no consumer references it.

`workspace/build-consumers.sh --changed <repo>` builds every transitive consumer. A managed repo
uses `ref: main`; a 40-hex pin is rejected. The nightly train catches the race; a red train blocks
release.

## 5. Verification

```bash
# workspace state, locks, friction, consumers
rook/workspace/verify.sh
rook/workspace/verify.sh --repo rook --allow-dirty   # local state while siblings are dirty

# owning repository gate (once, at the join)
cd rook && ./gate.sh
cd rook-core && ./gate.sh

# full train (nightly/release)
rook/workspace/train.sh
```

Rules:

- Never run full `dotnet build`/`test` in parallel in one tree.
- Do not run a gate mid-edit.
- A green build is not a production-readiness claim.
- Report the exact command, scope and any skip.

## 6. Friction register

When a change needed a workaround, a contract grew under pressure, or a bug escaped its tests, add
an entry under `rook/workspace/friction/ledger/`. If a user module exposed the gap, read its
`ROOK-FRICTION.md` first and preserve the observed command in the ledger entry:

- symptom;
- cause;
- resolution;
- guard (a test, check, gate or contract) that prevents recurrence;
- status (`fixed`/`open`/`accepted`) and severity.

`friction.py check` runs in `verify.sh` and the `workspace` job. Do not edit `INDEX.md`; regenerate
it with `friction.py render`.

## 7. Commits and review

Conventional subject:

```
<type>(<scope>): <short imperative description>
```

Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`. One logical change per commit.
No "wip", "fix test" or "oops". Main is `main`; feature work is a short kebab-case branch.

A review must answer:

- Which invariant or contract does this touch, and what proves it still holds?
- Which consumer repositories are affected, and were they built?
- Is the refusal machine-attributable?
- Is the new behavior documented where a module author will look?
- Is the gate the exact owning gate, run after the last edit?

## 8. Definition of done

- [ ] Owning repository and layer are correct; no game name in shared code.
- [ ] Invariants preserved; a new gap is recorded.
- [ ] Public surface changes move the baseline + lock + ADR together.
- [ ] Tests cover the new behavior and each refusal/recovery path.
- [ ] Consumers build; workspace verify is green.
- [ ] The owning gate passes once, after the last edit.
- [ ] Docs and devkit references are updated in the same change.

## References

- `rook/docs/app-invariants.md`
- `rook/docs/known-gaps.md`
- `rook/workspace/README.md`
- `rook/workspace/friction/README.md`
- `rook/docs/module-sdk.md`
- [`references/contract-change.md`](references/contract-change.md)
