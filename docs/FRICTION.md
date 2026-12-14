# Platform friction

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [../templates/review-checklist.md](../templates/review-checklist.md)

Rook is developed from real module work. The friction log is the smallest loop that turns a
workaround into platform evidence without collecting telemetry.

## What it is

`ROOK-FRICTION.md` is a local, append-only Markdown file created in every scaffold. The devkit
never uploads it, has no background process and writes nothing outside the project. It is a normal
repository file: keep it private, commit it, or share it deliberately.

One entry answers:

- what you tried to build;
- which shared mechanism you expected;
- what actually happened;
- what you did instead;
- which generalized seam the platform should own;
- the command, path or error code that proves it.

The last field is the point. "A per-game workaround" is evidence that a platform seam is missing,
not a new module feature.

## Record automatically, share manually

An agent records an entry when a platform seam is missing, awkward or forces a duplicate. It does
not ask permission for the local append; it does not upload anything.

```bash
./tools/rook friction init
./tools/rook friction add "No shared launch probe for native games" \
  --area launch \
  --tried "Read the status and started the executable from the module" \
  --expected "A target-aware launch probe in GameKit" \
  --observed "No typed target was exposed, so the module guessed a path" \
  --workaround "Checked the executable path in the module" \
  --seam "IGameTargetLaunchProbe in GameKit, shared by every native target" \
  --evidence "rl launch --help; error game.no-target"
```

`tools/rook friction list` prints the file and entry count. `tools/rook friction share` only prints
review instructions; it does not post anything.

## Privacy

- No secrets: tokens, passwords, cookies, private keys and account data are refused. `HOME` is
  rewritten to `~` automatically.
- No telemetry: there is no network call, identifier or upload path in the friction command.
- Sharing is manual. Review the file, remove customer data and personal paths, then attach it to an
  issue. Do not paste a raw log into a public issue without reading it.
- A module's `ROOK-FRICTION.md` belongs to that project. It is not a platform data store.

The issue template
[`platform_friction.md`](../.github/ISSUE_TEMPLATE/platform_friction.md) is the supported sharing
path.

## Maintainer loop

1. Read the friction entry and reproduce the observed behavior.
2. Classify it: missing seam, bad API shape, documentation drift, error without a next action, or a
   module bug.
3. If it is platform work, add a `rook/workspace/friction/ledger/` entry with symptom, cause,
   resolution and the guard that prevents recurrence.
4. If it is a recurring pattern, generalize the mechanism once and update the skills; do not add a
   per-game bypass.
5. Close the loop with the author: name the seam, version or command that removes the workaround.

Repeated entries from different games are the strongest signal. A single workaround is a data
point; three independent copies of the same mechanism are a missing platform primitive.

## Format

The tool writes one section per entry:

```markdown
## 2026-12-12T16:19:36Z - No shared launch probe

- **Area:** launch
- **Tried:** ...
- **Expected:** ...
- **Observed:** ...
- **Workaround:** ...
- **Generalized seam:** ...
- **Evidence:** ...
- **Environment:** devkit 0.2.0; source contract 3
```

The file is append-only. Do not rewrite old entries to match a new API; add a new entry and link the
old one. That history is how the platform learns which seam was actually missing.
