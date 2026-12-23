# Templates

Fill-in artifacts that force design decisions before code.

| Template | Use |
|---|---|
| `game-brief.md` | Compiled game: archetype, targets, effects, secrets, capabilities, refusals, tests |
| `module-brief.md` | Extension module: level, seams, contributions, effects, tests |
| `pack-exception.md` | Compiled module for a game the recipe family can otherwise serve |
| `review-checklist.md` | Pre-merge/platform review |
| `support-triage.md` | One issue report with evidence and classification |
| `agent-role-brief.md` | Role, goal, owned files, acceptance, evidence, non-goals, stop conditions |

`tools/rook brief <game|module|review|support|agent>` writes a filled copy. `new-game` writes `GAME-BRIEF.md` automatically. `brief agent --role <Role>` selects the role-bound autonomous-delivery brief. Briefs are design records, not user documentation.
