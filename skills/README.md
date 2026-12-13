# Rook skills

Agent skills for Rook development. Each directory is a skill with a `SKILL.md` and optional
`references/` files. The format is shared by Claude Code, omp and other harnesses: YAML frontmatter
with `name` and `description`, then Markdown.

## Loading order

1. `rook-orientation` - always first. It sets the mode, repository and rules.
2. `rook-module-design` - choose the level and seams before code.
3. One implementation skill:
   - `rook-game-integration` for a compiled game;
   - `rook-content-mods` for loaders/mods/saves/backup/diagnostics;
   - `rook-accounts-identity` for login/session work;
   - `rook-platform-contrib` for a platform change.
4. `rook-testing-verification` before claiming it works.
5. `rook-packaging-registry` before shipping.
6. `rook-troubleshooting` when something fails.
7. `rook-autonomous-delivery` when no human will answer design questions and the task must finish
   end to end; use it after orientation instead of stopping between the steps above.

Do not load all skills at once. Each `SKILL.md` names the next skill at the bottom.

## Skill list

| Name | Scope |
|---|---|
| `rook-orientation` | Platform map, launcher setup, reuse and friction rules, routing |
| `rook-module-design` | Level decision, contribution seams, design review |
| `rook-game-integration` | Manifest, `IGameStatus`, targets, commands, plan/launch, tests, package |
| `rook-content-mods` | Content list/plan/apply/edit/update, loaders, family packs, saves, backup, diagnostics, captures |
| `rook-accounts-identity` | Providers, offline identities, broker, session materials, selection |
| `rook-testing-verification` | Conformance, `ModuleTestHost`, acceptance, gates, failure triage |
| `rook-packaging-registry` | Manifest, signing, provenance, archives, child registry, root index, trust |
| `rook-platform-contrib` | Host/kernel/contracts/SDK changes, canon, locks, workspace train |
| `rook-troubleshooting` | Load, command, status, install, launch, content, account and gate failures |
| `rook-autonomous-delivery` | Deterministic end-to-end loop: orient, seam, scaffold, implement, prove, report, stop |

## Installing

```bash
tools/rook install-skills --harness claude --scope user
tools/rook install-skills --harness omp --scope user
tools/rook install-skills --dir /path/to/skills
```

For a harness that reads repository instructions rather than skills:

```bash
tools/rook install-skills --harness codex --scope project --project-dir ~/src/Acme
```

This installs the skills under `.rook-devkit/skills` and writes a marked block in `AGENTS.md`.

## Authoring rules

- The directory name equals the frontmatter `name`.
- The description names the task and the trigger; it is the first text an agent sees.
- `SKILL.md` is operational. Tables longer than a screen move to `references/`.
- Every factual claim has a source path or an observed command.
- Link the next skill instead of repeating it.
- English only.

Run `tests/check.sh` after any edit.
