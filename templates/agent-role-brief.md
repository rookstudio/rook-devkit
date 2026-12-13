# Agent role brief: {{NAME}}

- Role: {{ROLE}}
- Date: {{DATE}}
- Launcher / devkit revision: ...

## Goal

One paragraph naming the user-visible outcome. State what "done" looks like without naming an
implementation plan.

## Files owned

Only these paths may be written. Everything else is read-only evidence.

- `...`

## Acceptance

- [ ] The requested behavior is reachable through the installed launcher surface.
- [ ] The module/package gate passes after the last edit.
- [ ] Refusals name a typed code and a next command.
- [ ] No secret appears in argv, environment literals, facts, JSON or logs.
- [ ] The role's required gates are recorded with command and result.

## Evidence

| Gate | Exact command | Expected | Recorded |
|---|---|---|---|
| Orient | `./tools/rook doctor` | no red finding | |
| Surface | `./tools/rook capabilities` | chosen root is present | |
| Conformance | `rl module check <dir> --tests` | pass | |
| Host journey | `./tools/rook dev <dir> -- --json commands` | module loads | |
| Package | `rl module pack <dir>` | archive written | |
| Audit | `./tools/rook audit <dir>` | zero hard failures | |

## Non-goals

- No change outside the owned files.
- No new shared seam when an existing one fits.
- No live network/service claim without an observed run.
- ...

## Stop conditions

Stop and report, with evidence, when:

- every required gate is green (success);
- the next action requires a file outside "Files owned";
- the same failure code survives two different recovery attempts;
- a secret or consent path cannot be proved without exposing a value;
- the requested outcome conflicts with a contract invariant.

Do not stop at a plan, a stub, a TODO, or a question a repository command can answer.
