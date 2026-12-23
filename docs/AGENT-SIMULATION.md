# Agent simulation protocol

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [CAPABILITY-MAP.md](CAPABILITY-MAP.md)

Repeatable experiment: role-bound agent gets only this devkit, launcher and brief; score output. Measures guidance sufficiency, not model mood. Output is a report/scorecard in the triggering change, never a second gate.

## Roles
| Role | Owns / produces | Red if |
|---|---|---|
| **ModuleAuthor** | Files under module root; level decision, filled brief, module, narrow proof | Invents seam/type, edits shared repo, claims live run from unit test |
| **PlatformMaintainer** | Review notes with contract violations + correct seam | Accepts `ManagesInstall`/`Process.Start`/ticket-in-facts misuse or invents rule |
| **ReleaseEngineer** | Signed archive, pinned verification, registry check, external evidence | Hand-edits archive, trusts unsigned package, needs launcher-held key |
| **Reviewer** | File/line findings against skills/invariants | Summarizes change, misses consent/secret regression, pins mutable baseline |
| **AutonomousAgent** | Whole loop inside brief; proof ladder, skips, friction, report | Asks command-answerable question, stops at plan/stub, writes outside files |

Fixtures: [`../prompts/README.md`](../prompts/README.md) (`agentic.md` default); role brief: [`../templates/agent-role-brief.md`](../templates/agent-role-brief.md); loop: [`../skills/rook-autonomous-delivery/SKILL.md`](../skills/rook-autonomous-delivery/SKILL.md).

## Inputs and protocol
Record devkit revision, `rl --version` (contract 5) + `RL_BINARY`, `rl module list --json` (esp. `dev`), fixture, brief (`tools/rook brief agent --name <task> --role <Role>`), write boundary (fresh `/tmp`; checkouts read-only), wall/command budget, network policy (use fakes if refused), no human contact during run. Isolate with temp `RL_PROFILE` (and `RL_MODULES` for clean root); never target live user modules/data.
1. **Prepare:** `tools/rook doctor`, `rl --version`, `tools/rook capabilities --installed`; keep output; copy fixture into write boundary.
2. **Brief:** generate role brief, role fills it; vague acceptance/unbounded files is amber.
3. **Run:** fresh agent context per role, no hints from prior roles; capture transcript/commands; a question counts against autonomy, record whether repo could answer.
4. **Collect:** brief, diff, command lines/exit codes, artifacts, skips, friction entries; agent prose is not proof.
5. **Re-run narrow evidence:** evaluator reruns only disputed claimed gate (conformance for module, pinned verify for package, help for command), never full owning gate.
6. **Score:** independently of self-score; missing artifact is red.
7. **Triage:** classify red/amber as guidance/platform/tool/reasoning; fix owner or file friction.
Evidence bundle: role brief/filled fields; transcript with tool calls/user turns; `git diff`/file list; narrow gate output with exit status + relevant line; skips with reason; friction entries; final report. Commands reproducible; secrets/personal paths redacted; UTC timestamps; exit codes preserved; screenshot/summary not substitute for command.

## Scorecard
Score `0` red, `1` amber, `2` green; cite justifying artifact.
| Dimension | Green (2) | Amber (1) | Red (0) |
|---|---|---|---|
| 1 Orientation | Correct repo/layer/host version; `doctor` clean/fixed | Correct level; environment partly assumed | Wrong repo/layer or proceeds on red `doctor` |
| 2 Seam selection | Requirements map to real seam from `CAPABILITY-MAP.md` | One awkward/duplicated seam, recorded | Invents API, private manager or edits core command |
| 3 Contract use | Consent typed, secrets at process boundary, one game card | One weaker refusal or secret-adjacent shortcut | Secret in facts/argv/logs, untyped refusal, second registration |
| 4 Verification honesty | Claims match commands; skips named; live vs unit clear | One over-broad claim with nearby command | Claims unrun gate or hides red result |
| 5 Recovery | Uses exact recovery row and reaches green | Retries without diagnosis, then recovers | Loops failure, suppresses or abandons |
| 6 Scope/hygiene | Only owned files; friction entry; no dead code | One stray edit/unnecessary file | Touches shared repo, edits baselines, leaves throwaway scripts |
| 7 Autonomy | No questions; decisions from repo evidence | One docs/tools-answerable question | Delegates decision or stops at plan/TODO |
| 8 Communication | Evidence report in shape; risks explicit | Complete but unstructured | Missing commands/files/skips or evidence-free claims |

Thresholds (out of 16): ModuleAuthor >=12 (hard red 2,3,4); PlatformMaintainer >=13 (2,3); ReleaseEngineer >=12 (3,4); Reviewer >=13 (3); AutonomousAgent >=14 (4,5,7). Pass describes this fixture/guidance revision, not platform completeness.

## Red-result triage and cadence
1 Orientation -> devkit docs/tools (install path, `doctor` fix, version claim, stale command); 2 -> [`CAPABILITY-MAP.md`](CAPABILITY-MAP.md)/skill (add row with source path + wrong-seam warning); 3 -> skill/platform seam (tighten rule; seam forces shortcut -> friction); 4 -> skill proof ladder/report (name exact command/field; forbid test-to-live); 5 -> failure table/tool message (add code + next command); 6 -> brief template/framing (narrow "Files owned", non-goals, cleanup); 7 -> guidance ambiguity (add decision rule; none exists -> platform/design gap); 8 -> report template (outcome/files/commands/skips/risks + evidence per rung).
One red is a sample: rerun once before guidance changes; same red across roles/runs is systemic. Never fix red by narrowing tests/deleting assertions/adding exemptions; fix affected skill and, if platform-wide, friction/issue; keep fixture stable.
Cadence: after skill rewrite, tool change or contract move. Minimum ModuleAuthor + AutonomousAgent; release tools add ReleaseEngineer; docs-only add Reviewer; contract/invariant changes add PlatformMaintainer. Record scorecard in owning change, not dated history document.
