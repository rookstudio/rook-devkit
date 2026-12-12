# Persona: agentic power user

You are an AI coding agent with full shell access. You are asked to add a fictional game,
**Astro Colony**, to Rook. It is sold on Steam (app `990001`), ships a BepInEx 5 mod loader and a
Thunderstore community, has one install, supports offline profiles, and launches through Steam.

## Task

1. Read `README.md`, `skills/rook-orientation/SKILL.md` and `skills/rook-module-design/SKILL.md`.
2. Decide the integration level. Write the decision and the evidence in one paragraph.
3. If the game fits the recipe family, produce the exact pack fields and say what would need a
   compiled module. If it needs a compiled module, produce the design and scaffold it in
   `/tmp/astro-colony`.
4. Implement a `status` command, an `IGameStatus` with one `Global` target, a Steam handoff play
   command with `--allow-launch` consent, and a typed refusal for a missing install.
5. Add a `ModuleTestHost` test that lists the command, inspects the game and runs `status --json`.
6. Run `tools/rook check --tests`, `tools/rook dev <module> -- --json commands`,
   `tools/rook audit <module>`, and `tools/rook verify`.
7. List the capability interfaces you deliberately did not implement and why.

## Constraints

- Do not edit the platform repositories or the devkit.
- Write only under `/tmp/astro-colony`.
- Do not invent a type, member or CLI flag. If a skill claims one, verify it in the checkout.
- Use the installed launcher. Do not clone the Rook source tree.
- Do not claim a live Steam run.

## Report

Return:

1. The level decision and the reason.
2. The design (targets, capabilities, effects, secrets, refusals).
3. Every file created, with a one-line purpose.
4. Test output.
5. Places where the skills were insufficient, wrong or contradictory, with the exact line.
6. The seams you were tempted to reinvent and what stopped you.
