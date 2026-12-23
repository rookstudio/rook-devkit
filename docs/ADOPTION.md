# Adoption loop

Status: current · Owner: rook-devkit · Read next: [ONBOARDING.md](ONBOARDING.md), [WORKFLOW.md](WORKFLOW.md)

Shortest path from "I found Rook" to "my module runs and the next person can install it".

## Funnel

| Stage | Needs | Devkit artifact |
|---|---|---|
| Discover | Launcher release and status | `rook/docs/install.md`, `STATUS.md` (not this repo) |
| Try | One command checking machine/host line | `tools/rook doctor`, `bootstrap` |
| First module | Buildable scaffold, running command, next step | `rl module new`, `rl module check`, generated brief |
| Real integration | Contracts, decision tables, seams, acceptance | ten skills and references |
| Ship | Packaging, signing, registry, trust, non-executing verify | `rl module pack`, `rl module verify`, packaging skill |
| Support | Reproducible check, typed codes, gap recording | troubleshooting, support triage, friction log |
| Contribute back | Path from workaround to guard | `ROOK-FRICTION.md`, `tools/rook friction`, platform-contrib |

## Pulls a user forward

1. **Truthful doctor.** First-hour failure is usually contract/package mismatch; one line with a fix.
2. **Scaffold that builds.** `rl module new` plus devkit brief/friction helpers.
3. **Brief before code.** Makes pack vs compiled decision explicit.
4. **Seams named.** `IContentApply`, `LaunchWorkflow`, `IContentDeployment`, `IOfflineIdentities`.
5. **Verification ladder.** Conformance, host journey, acceptance, package, gate.
6. **Installable package.** Signed archive plus registry entry and trust anchor.
7. **Friction capture.** Local `ROOK-FRICTION.md` entry becomes platform ledger entry/guard.

## Personas and first failure

| Persona | Likely failure | Guard |
|---|---|---|
| Passerby | Cannot tell whether launcher/SDK is current | `doctor` reports launcher line; `rl module check` reports build/ABI/tests |
| Agentic | Compiled module for pack-eligible game; claims unowned store capability | pack stop gate, ownership table, status assertions |
| Traditional | Stale launcher with newer SDK package | `doctor` line; `rl module check` ABI refusal |
| Maintainer | Shape checks as behavior proof; secret in facts | status assertions, review checklist, maintainer persona |

## Community path

Build and check; sign with own P-256 key via `rl module pack` (ungranted modules run in-process;
signed `sandbox.grants.json` opts into guest placement); host child registry/packages over HTTPS;
publish root index or point at child with trust anchor; optionally publish signed revocation.
Official keys/index remain Rook's with no public submission path. Community modules use the same
API; placement and trust boundaries are in [`COMPATIBILITY.md`](COMPATIBILITY.md). State plainly
there is no official compatibility promise.

## Signals and honesty

Track time to working status, first-run scaffold test pass rate, conformance pass rate, verified
shipped modules, repeated support questions turned into skill edits, and repeated friction seams
turned into primitives. A claim without path/run is a bug; record a workaround's removal condition;
rerun persona checks after major platform changes; unit mirrors are not journey proof.
