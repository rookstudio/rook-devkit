# Adoption loop

Status: current · Owner: rook-devkit · Read next: [ONBOARDING.md](ONBOARDING.md), [WORKFLOW.md](WORKFLOW.md)

The devkit is not a brochure. It is the shortest path from "I found Rook" to "my module runs, and
the next person can install it". This page describes the loop the repository is built around and
the signals that tell us where it breaks.

## The funnel

| Stage | Person | What they need | Devkit artifact |
|---|---|---|---|
| Discover | A user looking for a launcher | A current launcher release and status page | `rook/docs/install.md` and `STATUS.md`; not this repo |
| Try | A developer with an idea | One command that says whether the machine and host line are usable | `tools/rook doctor`, `bootstrap` |
| First module | A passerby | A buildable scaffold, a running command, a next step | `rl module new`, `rl module check`, generated brief |
| Real integration | An agentic developer | Contracts, decision tables, exact seams, acceptance tests | ten skills and references |
| Ship | A maintainer | Packaging, signing, registry, trust, a verify that does not execute | `rl module pack`, `rl module verify`, packaging skill |
| Support | Anyone | One reproducible check, typed codes, a place to record a platform gap | `troubleshooting`, support triage, friction log |
| Contribute back | A module author | A clear path from a workaround to a guard | `ROOK-FRICTION.md`, `tools/rook friction`, platform-contrib skill |

The loop is deliberately ordered by cost: the first command is seconds, the first module is
minutes, the first package is an hour, and a platform change is a deliberate decision.

## What pulls a user forward

1. **A doctor that tells the truth.** The most common first-hour failure is a contract or package
   mismatch, not a logic error. One line with a fix is worth more than a tutorial.
2. **A scaffold that actually builds.** The official generator has two known defects; the devkit
   fixes them instead of documenting a workaround the user must perform by hand.
3. **A brief before code.** The expensive mistake is building a compiled module for a game that
   should be a data pack. The brief makes that decision explicit.
4. **Seams named, not implied.** An agent that knows `IContentApply`, `LaunchWorkflow`,
   `IContentDeployment` and `IOfflineIdentities` does not invent a second one.
5. **A verification ladder.** Conformance, host journey, acceptance, package, gate. Each rung says
   what it proves and what it does not.
6. **A package a user can install.** A signed archive plus a registry entry, with the exact trust
   anchor. Not a zip with a README.
7. **A place to record friction.** A blocked path becomes a local `ROOK-FRICTION.md` entry with
   the generalized seam; a maintainer turns repeated entries into a platform ledger entry and a guard.

## Personas and their first failure

| Persona | Likely first failure | Guard |
|---|---|---|
| Passerby | Cannot tell whether the launcher or SDK is current | `doctor` reports the launcher line; `rl module check` reports build/ABI/test failures before packaging |
| Agentic | Builds a compiled module for a pack-eligible game; claims store capabilities it does not own | pack stop gate, ownership table, status-contract assertions |
| Traditional | Mixes a stale launcher with a newer SDK package | `doctor` reports the launcher line; `rl module check` refuses an ABI mismatch |
| Maintainer | Accepts shape checks as behavior proof; misses a secret in facts or a fake instance | status assertions, review checklist, maintainer persona |

## Community path

A community module can be built, signed, self-hosted and installed today:

1. Create and check with the current launcher.
2. Sign with the publisher's own P-256 key (signature version 6 canonical descriptor) through `rl module pack`. A new module starts in-process without grants; add a signed `sandbox.grants.json` capability declaration when you want guest placement.
3. Host a child registry and packages over HTTPS.
4. Publish a root index (or point users at the child) and tell users the trust anchor.
5. Optionally publish a signed revocation document.

The official index and registry keys remain Rook's; there is no public submission path yet. A
community module is not second-class technically: every game module — official and third-party —
uses the same authoring and `IModuleConfiguration` API, and ungranted third-party packages run
in-process by default with full API access. Official status changes admission, trust and placement
only, never the module API surface. Signed `sandbox.grants.json` opts a package into guest
placement and acceptance; `modules.placement=in-process` disables the guest sandbox for every
admitted module, and `force-guest` requires signed grants and the guest runtime with no in-process
fallback. An explicit per-module unsandboxed grant (CLI/API/backend/desktop UI) overrides guest
placement for a granted package outside `in-process`/`force-guest`. Guest placement is Linux
x86-64 only. It is still not an official compatibility promise; say that plainly and do not imply a
support level the project does not offer. Placement policy is in
[`COMPATIBILITY.md`](COMPATIBILITY.md).

## Signals to watch

These are the measurements that tell us the loop works. They are cheap to collect from issues and
simulation runs; they are not vanity metrics.

- Time from clone to a working `rl <game> status`.
- Fraction of `rl module new` scaffolds whose generated test passes on the first run.
- Fraction of agent-built modules that pass conformance without a manual registration fix.
- Fraction of modules that reach `rl module verify` under the claimed trust mode.
- Number of repeated support questions that become a devkit skill edit or a friction entry.
- Number of repeated `ROOK-FRICTION.md` seams that become a platform primitive.

## Keeping the loop honest

- A skill claim without a path or a run is a bug; delete it or verify it.
- A workaround without a removal condition becomes permanent; record it.
- A persona run that finds no blocker after a major platform change is suspicious; rerun it.
- A module that only passes because the test mirrors the implementation is not proof; test the
  user journey.
- Growth comes from a module a person can install and a failure they can diagnose, not from a
  larger feature list.
