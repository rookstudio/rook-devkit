# Pack exception: {{NAME}}

Use only when a game fits a recipe family on paper but needs a compiled module. Reviewed with the module; a compiled module without this is a blocker for a pack-eligible game.
- Game / Steam app: · Candidate pack id and family:
- Why the pack cannot express the requirement (name primitive/behavior):
- Why extending `Re.Module.Recipes` for the whole family is not the right fix:
- What the compiled module owns (commands, typed payloads, content, accounts, launch):
- What the module explicitly does **not** own (install, process, content if delegated):
- Card ownership: pack removed / excluded / never generated for this id:
- Data migration for users with the existing pack:
- Tests proving compiled behavior:

## Decision
- [ ] Approved by repository owner for a compiled corner
- [ ] Pack removed or excluded from catalog for this id
- [ ] No duplicate `eco:<id>` contribution
