# Platform friction

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [../templates/review-checklist.md](../templates/review-checklist.md)

`ROOK-FRICTION.md` is a local, append-only Markdown file created in every scaffold. The devkit
never uploads it, has no background process and writes nothing outside the project. Keep it private,
commit it, or share it deliberately.

An entry records: what you tried to build; the shared mechanism you expected; what happened; the
workaround; the generalized seam the platform should own; and the command, path or error that
proves it. A per-game workaround is evidence of a missing platform seam, not a new module feature.

## Record automatically, share manually

Record an entry when a seam is missing, awkward or forces a duplicate; no permission needed for the
local append, no upload.

```bash
./tools/rook friction init
./tools/rook friction add "No shared launch probe for native games" \
  --area launch \
  --tried "Read status and started the executable from the module" \
  --expected "A target-aware launch probe in GameKit" \
  --observed "No typed target was exposed, so the module guessed a path" \
  --workaround "Checked the executable path in the module" \
  --seam "IGameTargetLaunchProbe in GameKit, shared by every native target" \
  --evidence "rl launch --help; error game.no-target"
```

`tools/rook friction list` prints file and count; `share` only prints review instructions.

## Privacy

No secrets: tokens, passwords, cookies, private keys and account data are refused; `HOME` becomes
`~`. No telemetry/network/identifier/upload path. Sharing is manual: review the file, remove
customer data/personal paths, then attach to the
[`platform_friction.md`](../.github/ISSUE_TEMPLATE/platform_friction.md) template. A module's
`ROOK-FRICTION.md` belongs to that project, not a platform data store.

## Maintainer loop

1. Reproduce the observed behavior.
2. Classify: missing seam, bad API shape, docs drift, error without next action, or module bug.
3. For platform work, add a `rook/workspace/friction/ledger/` entry with symptom, cause, resolution
   and guard.
4. For recurring patterns, generalize once and update skills; no per-game bypass.
5. Close the loop with the author: name the seam, version or command that removes the workaround.

Three independent copies of a mechanism signal a missing primitive. Format: one append-only
section per entry with timestamp/title and `Area`, `Tried`, `Expected`, `Observed`, `Workaround`,
`Generalized seam`, `Evidence`, `Environment`. Do not rewrite old entries; add a new one and link.
