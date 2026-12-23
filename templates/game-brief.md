# Game brief: {{NAME}}

Fill before implementation. A row with no answer is a design gap.
- Module id: `{{ID}}` · Ecosystem id: `{{ECOSYSTEM_ID}}` · Mode at scaffold: `{{MODE}}` (host contract `{{HOST_CONTRACT}}`) · Date: `{{DATE}}`

## 0. Run without installing
`tools/rook dev . -- --json commands` and `tools/rook dev . -- --json {{GROUP}} --help`. `tools/rook dev` packs exact archive, stages it in isolated module root beside bundled modules and runs nested `rl`; never touches installed modules. `tools/rook audit .` is the hard source/package/registry gate before a publish claim.

## 1. Level, archetype and reuse
- [ ] Compiled module because: ... · Archetype: launcher-managed / store-owned / store-owned no Rook files / store-less native / server-driven / external launcher
- [ ] Store/app id; install owner (Rook/Steam/GOG/external/discovery); process owner (Rook/store/external); reference shipped game: `rook-games/games/<id>/`

| Behavior | Existing seam (contract/module) | Reuse or why not |
|---|---|---|
| Install/update · Launch/process · Accounts/identity · Content/mods | | |
| Saves/backup · Status/commands/UI · Diagnostics/captures/servers | | |

- [ ] No private installer/launcher/account store/content DB/downloader/renderer; missing/awkward seams recorded in `ROOK-FRICTION.md` with generalized fix; per-game workaround not described as platform capability.

## 2. Identity, surface and targets
- Module class: `{{ENTRY}}` · Command root: ... · Commands (id -> route -> payload): `re.product/{{ID}}.status` -> `rl {{ID}} status` -> ...
- Material facts: `source`, `kind`, `loader`, `branch`, `playtimeSeconds`, ...; account/profile identity shown on card: ...
- Targets: id | Kind (Instance/Profile/Global) | Isolation | Capabilities | Rules | Checkpoint sets. One install/no profiles -> one `Global` target + `ContentInstanceIds.Single`. Which operations mutate a target, and who checkpoints them?

## 3. Install, launch and capabilities
- Install plan: steps, roots, effects, network prefixes, reversals. Launch description: executable, arguments, working area, areas, secrets, environment, ownership, play tracking, hooks; detach allowed? post-exit hooks? Store handoff (if any): exact command, `ExternalHandoff`, no synthetic exit.
- Mark capabilities game can prove: `IContentGame`+`IContentApply`; `IContentEdit`; `IContentUpdate`; `IGameUpdate`; `IGameVerify`/`IGameVersions`; `ISaveGame`; `IBackupGame`; `IDiagnostics`; `ICaptureSource`; `IShareGame`; `INetplayGame`; `IServerBrowser`; `IAccountProvider`/account consumer; daemon operation kinds. For each checked item name implementation type + refusal codes.

## 4. Consent, refusals and sandbox
| Operation | Consent flags | Refusal codes | Next command |
|---|---|---|---|
| install | `--allow-network --allow-write` | | |
| launch | `--allow-launch` | | |
| content apply | `--yes --allow-download` | | |
| delete/restore | `--yes` | | |

- `sandbox.grants.json` nouns/limits: ... (optional signed capability declaration for guest execution, not mode/authority; packages without it run in-process with full API by default).
- Host placement policy (`modules.placement`/`RL_MODULE_PLACEMENT`) is not a module choice. Grant/placement ladder is host policy (`official-guest` default, `official-in-process`, `in-process`, `force-guest`); guest seams, supported/unsupported contributions, unsandboxed rules, persistent setup roots: see devkit `docs/COMPATIBILITY.md`. Guest seams used: ...; explicit settings/persistent roots: ...; accepted gaps: ...

## 5. Secrets, tests and done
- Token/session source; resolution point (launch secret/temp file/account lease); removal/redaction.
- [ ] Conformance (`ModuleKind.Game`); host journey (`ModuleTestHost`: load, commands, status, one run, one refusal)
- [ ] Acceptance: install/launch/content/save as applicable; guest-runtime registration/acceptance with same code (both placements in CI for grants-bearing official games)
- [ ] Crash/recovery; package verification under trust mode (permissive/pinned)
- [ ] `rl status` lists game with pasteable next command; `rl {{ID}} --help` lists commands; `--json` returns same facts
- [ ] Package carries signed `sandbox.grants.json` and passes guest acceptance where applicable; removing module leaves platform usable
- [ ] Owning gate ran after last edit (command/result recorded)
