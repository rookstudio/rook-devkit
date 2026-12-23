# Rook skills

Agent skills for Rook development: each directory has `SKILL.md` (YAML frontmatter `name` and
`description`, then Markdown) and optional `references/`. Format is shared by Claude Code, omp and
other harnesses.

## Loading order

1. `rook-orientation` always first: mode, repository, reuse/friction rules.
2. `rook-module-design` chooses level and seams before code.
3. One implementation skill: `rook-game-integration` (compiled game), `rook-content-mods`
   (loaders/mods/saves/backup/diagnostics), `rook-accounts-identity` (login/session),
   `rook-platform-contrib` (platform change).
4. `rook-testing-verification` before claiming it works.
5. `rook-packaging-registry` before shipping.
6. `rook-troubleshooting` when something fails.
7. `rook-autonomous-delivery` when no human answers design questions and the task must finish end
   to end; use after orientation instead of stopping between steps.

Load one skill at a time; each `SKILL.md` names the next.

## Skill list

| Name | Scope |
|---|---|
| `rook-orientation` | Platform map, launcher setup, reuse/friction rules, routing |
| `rook-module-design` | Level decision, contribution seams, design review |
| `rook-game-integration` | Manifest, `IGameStatus`, targets, commands, plan/launch, tests, package |
| `rook-content-mods` | Content list/plan/apply/edit/update, loaders, family packs, saves, backup, diagnostics, captures |
| `rook-accounts-identity` | Providers, offline identities, broker, session materials, selection |
| `rook-testing-verification` | Conformance, `ModuleTestHost`, acceptance, gates, failure triage |
| `rook-packaging-registry` | Manifest, signing, provenance, archives, child registry, index, trust |
| `rook-platform-contrib` | Host/kernel/contracts/SDK changes, canon, locks, workspace train |
| `rook-troubleshooting` | Load, command, status, install, launch, content, account and gate failures |
| `rook-autonomous-delivery` | Deterministic end-to-end: orient, seam, scaffold, implement, prove, report |

## Installing

```bash
tools/rook install-skills --harness claude --scope user
tools/rook install-skills --harness omp --scope user
tools/rook install-skills --dir /path/to/skills
tools/rook install-skills --harness codex --scope project --project-dir ~/src/Acme
```

Codex project installs skills under `.rook-devkit/skills` and writes a marked `AGENTS.md` block.

## Authoring rules

Directory name equals frontmatter `name`; description names task and trigger; `SKILL.md` is
operational and tables longer than a screen move to `references/`; every factual claim has a source
path or observed command; link the next skill instead of repeating; English only. Run
`tests/check.sh` after any edit.
