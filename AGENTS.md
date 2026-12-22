# Rook Devkit - agent rulebook

This repository is an agent environment, not a launcher. It ships skills, tools and docs that
teach an agent to build against Rook's real contracts.

## For an agent working in this repository

1. Read the skill that matches your task before editing. `skills/rook-orientation/SKILL.md` is the
   router; `skills/rook-module-design/SKILL.md` decides the shape.
2. Every factual claim about Rook needs a source: a path in a sibling checkout, a command output or
   a test. Never invent a type, member, manifest field or CLI flag.
3. Keep `SKILL.md` operational and short. Put long API tables and workflows in `references/` and
   link them.
4. Repository content is English. No Cyrillic in tracked files, comments or commit messages.
5. After any edit run `./tests/check.sh`. A skill that links to a missing file or a tool with a
   shell syntax error is not done.
6. Update `docs/COMPATIBILITY.md` when a contract, package line or scaffold behavior changes.
7. Skills are procedures, not contracts: keep the steps and verification, link the canonical
   document instead of restating API tables. No release archaeology or duplicated status blocks.

## For an agent using this devkit to build a Rook module

- Start from `./tools/rook doctor`. It finds the launcher, the optional source checkout and the
  SDK line. Do not skip it: a contract mismatch is refused before load and looks like a mystery bug.
- Load `rook-orientation`, then `rook-module-design`, then the implementation skill. Do not load
  every skill at once; each one names the next.
- Fill `templates/module-brief.md` before writing code. If you cannot name the contribution, the
  target model, the effects, the secrets and the refusal codes, the design is not ready.
- Reuse the platform seams. Do not add a second installer, launcher, account store, playtime
  counter, content database or UI renderer.
- Verify in this order: `ModuleConformance`, `ModuleTestHost`, module-owned acceptance,
  guest-runtime acceptance for game modules, `rl module check --load`, then the owning repository
  gate. Report the exact command and result. Official and third-party game modules share this
  path; official status changes admission, trust and placement only.
- Never claim a live game, store or account path works because a unit test passed.

## Boundaries

- Do not edit `rook/`, `rook-core/`, `rook-games/`, `rook-modules/` or `rook-registry/` while
  working on the devkit unless the task explicitly says so. The devkit consumes their contracts.
- Do not copy platform source files into this repository. Reference them by path and version.
- Do not commit secrets, private keys or generated `bin/`/`obj/` output.
- A private signing key never enters the repository, a log, a task brief or a tool argument that is
  echoed. Pass it by environment variable or a file path outside the tree.

## Key commands

```bash
./tools/rook version
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
./tools/rook new-module Acme.Game --output /tmp/src
./tools/rook new-module Acme.Plugin --template extension --output /tmp/src
rl module check /tmp/src/Acme.Game --tests --load

# Optional native dev module: needed by tools/rook dev, audit and registry.
rl module registry install dev
# or: rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
#     rl module install /tmp/rook-dev/dev-*.tar.gz
./tools/rook audit /tmp/src/Acme.Game --no-tests

./tests/check.sh
```
