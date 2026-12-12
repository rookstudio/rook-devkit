# Pack exception: {{NAME}}

Use this only when a game fits a recipe family on paper but needs a compiled module. The exception
is reviewed with the module; a compiled module without one is a blocker for a pack-eligible game.

- Game / Steam app:
- Candidate pack id and family:
- Why the pack cannot express the requirement (name the primitive or behavior):
- Why extending `Re.Module.Recipes` for the whole family is not the right fix:
- What the compiled module owns (commands, typed payloads, content, accounts, launch):
- What the module explicitly does **not** own (install, process, content if delegated):
- Card ownership: the pack is removed / excluded / never generated for this id:
- Data migration for users who already installed the pack:
- Tests that prove the compiled module behaves as claimed:

## Decision

- [ ] Approved by the repository owner for a compiled corner
- [ ] Pack removed or excluded from the catalog for this id
- [ ] No duplicate `eco:<id>` contribution
