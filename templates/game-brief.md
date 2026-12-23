# Game brief: {{NAME}}

Fill this before writing implementation code. A row that cannot be answered is a design gap.

- Module id: `{{ID}}`
- Ecosystem id: `{{ECOSYSTEM_ID}}`
- Mode at scaffold time: `{{MODE}}` (host contract `{{HOST_CONTRACT}}`)
- Date: `{{DATE}}`

## 0. Run without installing

```bash
tools/rook dev . -- --json commands
tools/rook dev . -- --json {{GROUP}} --help
```

`tools/rook dev` packs the exact archive, stages it in an isolated module root beside the
launcher's bundled modules, and runs a nested `rl`. It never touches the user's installed modules.
`tools/rook audit .` is the hard source/package/registry gate before a publish claim.

## 1. Level and archetype

- [ ] This is a compiled module because: ...
- [ ] Archetype: launcher-managed instances / store-owned / store-less native / server-driven / external launcher
- [ ] Store and app id: ...
- [ ] Install owner: Rook / Steam / GOG / external launcher / discovery only
- [ ] Process owner: Rook / store / external launcher
- [ ] Reference shipped game to copy: `rook-games/games/<id>/`

## Reuse audit

Fill before implementation. A local copy of a platform mechanism needs a written reason and a
friction entry.

| Behavior | Existing seam (contract/module) | Reuse or why not |
|---|---|---|
| Install/update | | |
| Launch/process | | |
| Accounts/identity | | |
| Content/mods | | |
| Saves/backup | | |
| Status/commands/UI | | |
| Diagnostics/captures/servers | | |

- [ ] No private installer, launcher, account store, content database, downloader or renderer.
- [ ] Missing/awkward seams recorded in `ROOK-FRICTION.md` with the generalized fix.
- [ ] A per-game workaround is not described as a platform capability.

## 2. Identity and surface

- Module class: `{{ENTRY}}`
- Command group root: `...`
- Commands (id -> route -> payload):
  - `re.product/{{ID}}.status` -> `rl {{ID}} status` -> `...`
  - ...
- Material facts (machine keys): `source`, `kind`, `loader`, `branch`, `playtimeSeconds`, ...
- Account/profile identity shown on the card: ...

## 3. Targets

| Target id | Kind (Instance/Profile/Global) | Isolation | Capabilities | Rules | Checkpoint sets |
|---|---|---|---|---|---|
| | | | | | |

- Does the game have one install and no profiles? If yes, use one `Global` target and
  `ContentInstanceIds.Single`.
- Which operations mutate a target? Who checkpoints them?

## 4. Install and launch

- Install plan: steps, roots, effects, network prefixes, reversals.
- Launch description: executable, arguments, working area, areas, secrets, environment,
  ownership, play tracking, hooks.
- Store handoff (if any): exact command, `ExternalHandoff`, no synthetic exit.
- Detach: allowed? post-exit hooks?

## 5. Capabilities

Mark only what the game can prove:

- [ ] `IContentGame` + `IContentApply` (mods/packs)
- [ ] `IContentEdit` (enable/order/sort)
- [ ] `IContentUpdate` (content updates)
- [ ] `IGameUpdate` (client install update)
- [ ] `IGameVerify` / `IGameVersions`
- [ ] `ISaveGame`
- [ ] `IBackupGame`
- [ ] `IDiagnostics`
- [ ] `ICaptureSource`
- [ ] `IShareGame`
- [ ] `INetplayGame`
- [ ] `IServerBrowser`
- [ ] `IAccountProvider` / account consumer
- [ ] daemon operation kinds: ...

For each checked item, name the implementation type and the refusal codes.

## 6. Consent and refusals

| Operation | Consent flags | Refusal codes | Next command |
|---|---|---|---|
| install | `--allow-network --allow-write` | | |
| launch | `--allow-launch` | | |
| content apply | `--yes --allow-download` | | |
| delete/restore | `--yes` | | |

Sandbox grants and placement:

- `sandbox.grants.json` nouns/limits: ... (optional; signed capability declaration for guest
  execution, not a module-selected mode or authority grant; packages without it run in-process with
  the full API by default)
- Host placement policy (`modules.placement` / `RL_MODULE_PLACEMENT`) is not a module choice:
  official and third-party modules follow the same grant/no-grant ladder — `official-guest`
  (default: granted modules -> guest when available; ungranted and guest-unavailable -> in-process),
  `official-in-process`, `in-process` (compatibility escape hatch disabling the guest sandbox for
  every admitted module) or `force-guest` (signed grants and guest runtime required, no in-process
  fallback). Signed grants opt a package into guest acceptance; an explicit per-module unsandboxed
  grant (backend/CLI/API/desktop UI) overrides guest placement for a granted package outside
  `in-process`/`force-guest` (full launcher-user rights; exact identity binding; reviewed plan hash
  + confirmation; no automatic fallback; ignored by `force-guest`). New/migrated official games ship
  signed grants and pass guest acceptance; CI covers both placements.
- Guest seams used: launch `Arguments` / `IExternalHandoff` declared launchables / `ISelectedFileAccess`
  stage+export (output `ParamEffect.Write`/`Delete`; CLI resolves relative selected-file parameters
  against host cwd while daemon-originated relative invocations remain uncovered) / `IImportStaging` /
  `IAccountLaunchWorkflow` (manifest-declared capability, distinct placeholders, only explicitly
  non-secret visible facts) / `usage: "http"` credential grants (`header` + secret-looking declared
  `setting`, optional `prefix`; host-injected per origin/redirect hop; never guest-visible) /
  `usage: "launch"`/`"tool"` credential grants (secret-looking declared host `setting` + distinct
  bounded `placeholder`; launch injected through approved launch workflows, tool substituted and
  censored at `process-session.start`; never guest-visible) /
  supported contributions (share, server-browser+join, netplay, attachments, vocabulary, fixed
  exports) / contract extension points (bounded strict JSON; legacy CLR extension points are
  in-process only; ContractGen schema v2 accepts optional `extensionPoints` declarations and
  generates typed provider/client adapters with payload validation for their named operations).
- Persistent setup roots / explicit settings (for example `RL_RIMWORLD_DIR`, `RL_RIMWORLD_CONFIG`,
  `RL_TERRARIA_DATA`, `RELIB_STEAM_ROOT`): ...
- Known gaps accepted (unsupported families; any remaining limitations): ...

## 7. Secrets

- Token/session source: ...
- Where it is resolved (launch secret / temp file / account lease): ...
- How it is removed/redacted: ...

## 8. Tests

- [ ] Conformance (`ModuleKind.Game`)
- [ ] Host journey (`ModuleTestHost`): load, commands, status, one run, one refusal
- [ ] Acceptance: install / launch / content / save (as applicable)
- [ ] Guest-runtime registration and acceptance with the same code (both guest and in-process
      placements in CI for grants-bearing official games)
- [ ] Crash/recovery: ...
- [ ] Package verification under trust mode: permissive / pinned

## 9. Definition of done

- [ ] `rl status` lists the game and the next command is pasteable.
- [ ] `rl {{ID}} --help` lists the commands; `--json` returns the same facts.
- [ ] The package carries signed `sandbox.grants.json` and passes guest acceptance; removing the
      module leaves the platform usable.
- [ ] The owning gate ran after the last edit (command/result recorded).
