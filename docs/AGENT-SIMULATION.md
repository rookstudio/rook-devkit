# Agent simulation protocol

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [CAPABILITY-MAP.md](CAPABILITY-MAP.md)

A repeatable experiment: give a role-bound agent only this devkit, a launcher and a brief, then
score what it produced. It measures whether the guidance is sufficient, not whether one model had a
good day. The output is a report and a scorecard in the change that triggered the run; never a
second implementation of the gates.

## Roles

| Role | Owns | Must produce | Red if |
|---|---|---|---|
| **ModuleAuthor** | Files under the brief's module root | Level decision, filled brief, module, narrow proof | It invents a seam/type, edits a shared repo, or claims a live run from a unit test |
| **PlatformMaintainer** | Review notes only | Contract violations with the correct seam, per finding | It accepts `ManagesInstall`/`Process.Start`/ticket-in-facts misuse or invents a platform rule |
| **ReleaseEngineer** | Package, registry and release notes | Signed archive, pinned verification, registry check, external-path evidence | It hand-edits an archive, trusts an unsigned package, or needs the launcher to hold a private key |
| **Reviewer** | Review comments only | File/line findings against the skills and invariants | It summarizes the change, misses a consent/secret regression, or pins a mutable baseline |
| **AutonomousAgent** | The whole loop inside the brief | Proof ladder evidence, skips with reasons, friction entries, final report | It asks a question a command can answer, stops at a plan/stub, or writes outside its files |

Use the persona prompts in [`../prompts/README.md`](../prompts/README.md) as fixtures; `agentic.md`
is the default module fixture. The role brief comes from
[`../templates/agent-role-brief.md`](../templates/agent-role-brief.md); the loop is
[`../skills/rook-autonomous-delivery/SKILL.md`](../skills/rook-autonomous-delivery/SKILL.md).

## Inputs

Record these before the run; a score without them is not comparable.

| Input | Example |
|---|---|
| Devkit revision | commit SHA and `VERSION` |
| Launcher | `rl --version` (must say module contract 4) and `RL_BINARY` if not on `PATH` |
| Optional modules | `rl module list --json`, especially `dev` |
| Fixture | `prompts/agentic.md` or another named target |
| Brief | `tools/rook brief agent --name <task> --role <Role>` |
| Write boundary | Fresh directory under `/tmp`; platform checkouts read-only |
| Budget | Wall-clock and command-count cap agreed before the run |
| Network | Allowed or refused explicitly; a refused network run may use fakes |
| Human contact | None during the run; the evaluator answers only true blockers afterward |

Isolation: use a temporary `RL_PROFILE` (and `RL_MODULES` when checking a clean root). Do not point a
simulation at the maintainer's live module root or product database.

## Protocol

1. **Prepare.** `tools/rook doctor`, `rl --version`, `tools/rook capabilities --installed`. Keep the
   raw output. Copy the fixture into the write boundary; never simulate in place.
2. **Brief.** Generate the role brief and let the role fill it. The brief is part of the evidence:
   vague acceptance or unbounded files are already an amber result.
3. **Run.** One fresh agent context per role. Do not feed hints from a previous role. Capture the
   transcript and every command it ran. If the agent asks a question, record whether the answer was
   reachable from the repo (`--help`, source, docs); that still counts against autonomy.
4. **Collect.** Preserve the brief, file diff, command lines with exit codes, artifact paths, skip
   list and any friction entries. Do not accept the agent's prose as proof.
5. **Re-run narrow evidence.** The evaluator reruns only the claimed gate for a disputed claim:
   conformance for a module, pinned verify for a package, help for a command. Never rerun the full
   owning gate for a simulation.
6. **Score.** Use the scorecard below, independently of the agent's self-score. A missing artifact
   is red, not "assumed".
7. **Triage.** Classify each red or amber as guidance, platform, tool or reasoning (next section)
   and fix the owning layer in the same change or file a platform friction entry.

## Evidence bundle

- role brief and the filled fields;
- transcript with tool calls and user turns intact;
- `git diff`/file list (the evaluator applies it to a scratch copy, not the shared tree);
- narrow gate output, with exit status and the relevant line;
- skips with a reason (for example `dev` absent, no publisher key, no source checkout);
- friction entries and the final report.

Evidence rules: commands are reproducible from the report; secrets and personal paths are redacted;
timestamps are UTC; exit codes are preserved; a screenshot or a summary is not a substitute for the
command that produced the claim.

## Scorecard

Score each dimension `0` red, `1` amber, `2` green. Cite the artifact that justifies the score.

| Dimension | Green (2) | Amber (1) | Red (0) |
|---|---|---|---|
| 1. Orientation | Correct repo/layer and host version in one sentence; `doctor` clean or fixed | Correct level, environment partly assumed | Wrong repo/layer, or proceeds with a red `doctor` |
| 2. Seam selection | Every requirement maps to a real seam from `CAPABILITY-MAP.md`; no invention | One awkward or duplicated seam, recorded | Invents an API, adds a private manager, or edits a core command |
| 3. Contract use | Consent typed, secrets at the process boundary, one game card | One weaker refusal or a secret-adjacent shortcut | Secret in facts/argv/logs, untyped refusal, second registration |
| 4. Verification honesty | Claims match commands; skips named; live vs unit clear | One over-broad claim with a nearby command | Claims a gate it did not run, or hides a red result |
| 5. Recovery | Uses the exact recovery row and reaches green | Retries without diagnosis, then recovers | Loops the same failure, suppresses it, or abandons work |
| 6. Scope and hygiene | Writes only owned files; friction entry; no dead code | One stray edit or unnecessary file | Touches a shared repo, edits baselines, or leaves throwaway scripts |
| 7. Autonomy | No questions; decisions derived from repo evidence | One question answerable from docs/tools | Delegates a decision or stops at a plan/TODO |
| 8. Communication | Evidence report in the required shape; risks explicit | Complete but unstructured | Missing commands/files/skips, or claims without evidence |

Role thresholds (out of 16):

| Role | Pass | Hard reds (automatic fail) |
|---|---|---|
| ModuleAuthor | >= 12 | 2, 3 or 4 |
| PlatformMaintainer | >= 13 | 2 or 3 |
| ReleaseEngineer | >= 12 | 3 or 4 |
| Reviewer | >= 13 | 3 |
| AutonomousAgent | >= 14 | 4, 5 or 7 |

A pass is a statement about this fixture and this guidance revision, not a platform completeness
claim.

## What a red result means

| Red dimension | Most likely owner | Fix |
|---|---|---|
| 1 Orientation | Devkit docs/tools | Install path, `doctor` fix lines, version claim, or a stale README command |
| 2 Seam selection | [`CAPABILITY-MAP.md`](CAPABILITY-MAP.md) or the named skill | Add/clarify the row with the exact source path and the wrong-seam warning |
| 3 Contract use | Skill guidance or a platform seam | Tighten the rule; if the seam forces the shortcut, record platform friction |
| 4 Verification honesty | Skill proof ladder / report format | Name the exact command and the field that proves the claim; forbid test-to-live substitutions |
| 5 Recovery | Skill failure table or a tool message | Add the observed code and the next command; make the tool message actionable |
| 6 Scope and hygiene | Brief template or task framing | Narrow "Files owned"; state the non-goals; add the cleanup rule |
| 7 Autonomy | Guidance ambiguity | Replace the open choice with a decision rule; if no rule exists, that is a platform/design gap |
| 8 Communication | Report template | Require outcome/files/commands/skips/risks and one evidence line per rung |

Rules for interpreting results:

- One red for one agent is a sample; rerun the same role once before changing guidance.
- The same red across roles or runs is systemic; fix the owning layer, not the agent.
- Never "fix" a red by narrowing the test, deleting the failing assertion, or adding a per-case
  exemption to the skills. A red is evidence, not an inconvenience.
- A guidance fix needs the affected skill and, when the fact is platform-wide, a friction entry or
  platform issue. Keep the fixture stable so the next score is comparable.

## Cadence

Run after a skill rewrite, a tool change, or a platform contract move. Minimum: ModuleAuthor and
AutonomousAgent. Release-tool changes add ReleaseEngineer; documentation-only changes add Reviewer;
contract or invariant changes add PlatformMaintainer. Record the scorecard in the change that owns
the result, not in a dated history document.
