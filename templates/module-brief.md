# Module brief: {{NAME}}

For an extension module (shared account/store/library provider or shared capability), not a compiled game. A game uses `templates/game-brief.md`.
- Module id: `{{ID}}` · Date: `{{DATE}}`

## 1. Level
This is an extension because: ... · Why not a platform change: ... · Which existing module/consumer needs it: ...

## 2. Identity and surface
Kind `extension`; command group root (if any); commands and payloads; contributions (providers/share games/doctor probes/daemon kinds/registries); settings allowlist; ordering (`after`/`afterOptional`).

## 3. Seams
| Requirement | Existing seam | Why not a new one |
|---|---|---|
| | | |

What the module owns; what the platform owns; what is explicitly out of scope.

## 4. Effects and secrets
Network prefixes; filesystem roots; process starts; secret source/resolution. Sandbox grants (nouns): state/cache/roots/origins/credentials/launchables/endpoints/exports (`sandbox.grants.json`; optional signed capability declaration for guest execution, not mode/authority; without it module runs in-process with full API; nouns only, no wildcards, credential origins declared; host consent/admission/placement decide use). Placement is host policy `modules.placement`/`RL_MODULE_PLACEMENT`; grant ladder, guest seams, supported/unsupported contributions and unsandboxed rules: see devkit `docs/COMPATIBILITY.md`. Guest seams needed: ...; unsupported families/gaps accepted: ...; recovery owner for each effect: ...

## 5. Refusals
| Operation | Consent | Code | Next |
|---|---|---|---|
| | | | |

## 6. Tests
- [ ] Conformance (`ModuleKind.Extension`)
- [ ] Host journey: load, commands, one successful run, one refusal
- [ ] Provider/adapter acceptance with fakes
- [ ] Package verification under trust mode

## 7. Definition of done
- [ ] `tools/rook check . --tests --load` passes.
- [ ] `tools/rook dev . -- --json commands` loads module in isolated root.
- [ ] `tools/rook audit .` reports zero hard failures.
- [ ] Removing module removes its commands/capability and leaves platform usable; no game name in shared code.
- [ ] Owning gate ran after last edit (command/result recorded).
