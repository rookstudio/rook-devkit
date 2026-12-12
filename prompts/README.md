# Persona prompts

Use these to test the devkit, not to build a real feature. Each prompt is self-contained; replace
the paths and the fictional game. The output is a report, not a merged change.

Run at least the passerby and the traditional developer after a skill rewrite. The agentic persona
tests depth; the maintainer tests contract judgment.

| Prompt | Tests |
|---|---|
| `passerby.md` | Can a newcomer get a module running from README + one skill? |
| `agentic.md` | Can a capable agent design and scaffold a non-trivial game without inventing seams? |
| `traditional.md` | Are the docs precise, buildable and free of stale claims? |
| `maintainer.md` | Would a platform maintainer accept the resulting design? |

Record the run in `docs/SIMULATION-REPORT.md` with the date, model/harness and the exact blockers.
