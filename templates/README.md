# Templates

Fill-in artifacts that force design decisions before code.

| Template | Use |
|---|---|
| `game-brief.md` | A compiled game: archetype, targets, effects, secrets, capabilities, refusals, tests |
| `module-brief.md` | An extension module: level, seams, contributions, effects, tests |
| `pack-exception.md` | A compiled module for a game the recipe family can otherwise serve |
| `review-checklist.md` | Pre-merge/platform review |
| `support-triage.md` | One issue report with evidence and classification |

`tools/rook brief <game|module|review|support>` writes a filled copy. `new-game` writes
`GAME-BRIEF.md` inside the scaffold automatically.

A brief is not documentation delivered to users. It is the design record; the module's README and
the platform docs remain the user-facing surface.
