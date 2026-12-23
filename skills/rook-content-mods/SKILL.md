---
name: rook-content-mods
description: Implement Rook content, mod loaders, packs, saves, backups, diagnostics, captures and update policies. Use when a game has mods, user content, save files, a loader, screenshots, logs, client updates or family data packs.
---

# Content, mods, saves and diagnostics

Rook owns content profiles/plans, consented apply, deployment journal/recovery, save snapshots, backups, diagnostics shaping, capture scanning and update policy. The game supplies game-specific facts and mutation, then delegates. Read `rook-module-design` first; this assumes the game status object exists. For closed Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore families, stop: answer is a recipe data pack, not a code-owned content stack.

Check shared types before writing a content model (`IContentGame` over Thunderstore plus `File.Copy` is not the path): deployment plan/apply/ownership/staging/rollback/recovery -> `IContentDeployment`, `ContentDeploymentEngine`; archive/FOMOD mapping/apply -> `ContentArchiveInstaller`, `ContentFomodPlanner`; Thunderstore catalog/resolution -> `IThunderstoreClient`, `ThunderstoreResolver`; Steam discovery/handoff -> `SteamEnvironment`, `SteamClient.LaunchAsync`; BepInEx/MelonLoader family behavior -> recipes pack runtime, not a copy.

## 1. Choose content model

| Reality | Implement | Do not |
|---|---|---|
| Mod/pack set Rook can list/apply | `IContentGame` + `IContentApply`, optionally `IContentEdit` | Second mod manager with own database |
| Enabled set/load order, no downloads | `IContentGame` + `IContentEdit` (+ `IContentApply` for full desired state) | Fake package search |
| Store owns binary, game owns mod updates | `IContentUpdate` only | Claim `ManagesInstall` |
| Server owns content, user cannot change | nothing | `IContentGame` over server state |
| No user content | nothing | Empty implementations |

Capabilities are discovered by type from the single `IGameStatus` object; no second registration.

## 2. Identity and targets
- `ContentProfile.InstanceId` is a `GameTarget.Id`; one install/no instance model uses `ContentInstanceIds.Single` (`"install"`) and one `Global` target with that id.
- Instances/profiles use ids equal to `GameStatus.Targets`; `--instance` never guesses. `Targets` is canonical; never return a content profile for an unpublished id.
- `GameTargetCapabilities.Content` marks addressable targets; `Backup` + `CheckpointSets` make destructive apply checkpointed.

## 3. List, search, plan
- `ListProfilesAsync`: reads installed state, no network/writes; returns entries game materializes plus policy, sources, conflicts, warnings.
- `SearchAsync`: reads catalog; cache locally when expensive; search failure is warning, not crash; never download during search.
- `ResolveAsync`: **preview** returning exact closure apply would write (versions, dependencies, conflicts, bytes, source prefixes); deterministic for same request/state.
- `ContentEntry.Order` is zero-based active sequence; `ContentProfile.Conflicts`/`.Warnings` describe installed set, not preview. `ContentPolicy` defaults: install `latest-compatible`, pack `exact`, resolve deps, check updates; change only what game enforces.

## 4. Apply
`ApplyAsync(ContentApplyRequest request, IProgress<ContentApplyProgress>? progress, CancellationToken ct)`:
1. Refuse before any effect when `request.Confirmed` false (`ContentErrorCodes.ConsentRequired`) or download needed and `AllowDownload` false (`ContentErrorCodes.DownloadNotAllowed`).
2. Apply same closure plan resolved; if stale, refuse or re-plan explicitly; never silently install different set.
3. Reuse governed mutation path (kernel plan, deployment engine, archive installer); no second installer.
4. Progress stages `ContentApplyStages`: `resolve`, `download`, `write`, `verify`, `complete` (game may add token; surface must not parse prose).
5. Return exact applied closure in `ContentApplyResult` including failures/warnings and `NextCommand` when continuation exists (`ToCommandLine()` renders; `Next` stays for old consumers).
6. Failed apply leaves recoverable state: restore platform checkpoint or refuse before first destructive write.

Platform surface: `rl content list|search|plan|show|install|enable|disable|order|sort|update`. Game-specific command may remain a thin advanced surface over same service.

## 5. Edit and order
- `IContentEdit.Edits` is `ContentEditView` of what game performs; platform stamps into every profile as `edit`; surface renders only those affordances.
- `SetEnabledAsync`, `ReorderAsync`, `SortAsync` return profile after write; unsupported method throws `ContentCapabilityException(ContentErrorCodes.EditUnsupported, ...)`, never no-op.
- Request without `Confirmed` is `ConsentRequired`; sorting uses game's own algorithm (loadAfter/loadBefore, pinned order), no generic platform sorter.

## 6. Content updates
- `IContentUpdate` moves content, never install; platform admits it on `ManagesInstall` or `HasMods`.
- `CheckAsync` read-only comparison against game source, no durable write; `ApplyAsync` reuses governed mutation. Failed check/apply is launch warning, not blocker (mandatory install policy is `IGameUpdate`).
- Report `Available = false` and explicit refresh command when source publishes no installed-vs-latest pair; never invent update.
- Modes: `manual`, `on-launch`, `always`, `high-priority`; local `HH:mm-HH:mm` window may wrap midnight; global concurrency cap bounds run. Daemon evaluates `always`/`high-priority` one minute after startup and every six hours; `on-launch` is launch path; `rl content update run` evaluates due policy immediately. External stores never expose this capability.

## 7. Loaders and archives
Order of preference: (1) **recipe family pack** for closed Steam+BepInEx/Thunderstore or recursive MelonLoader families in `rook-modules/modules/Re.Module.Recipes/packs/` (generated or curated, no code); (2) **shared installer primitives** in `Re.GameKit` (content installer, archive/FOMOD planner, deployment engine, ownership journal); (3) **game-owned installer** only for protocol shared model cannot express; module owns recovery, plan still declares effects for kernel.
- Never hand-edit generated packs; curated pack is reviewed override; generator is only writer of generated supply. Pack cannot add argv/env/paths/hosts/install rules.
- For loader archive: pin archive SHA-256 and every package digest; declare allowed paths/top-level files; refuse escaping archive; use `PinnedArchiveHarness` in tests; use deployment engine for atomic apply/ownership/resume/rollback; cross-volume move is not atomic (engine journals commit point); failed replacement must not delete last good destination.
- Full installer/FOMOD/deployment/family schema: `references/loaders-and-packs.md`.

## 8. Saves
`ISaveGame`: `ListAsync`, `GetAsync(instanceId)`; declare absolute roots with stable ids/display names and exclusions with reasons. Platform owns capture, content-addressed `SaveSnapshot`, confirmation, automatic safety snapshot, retention (default 10), restore confinement. Never store snapshot manifest component in a game (`platform/save-snapshot` registered once); restore never writes outside roots; no user saves -> do not implement.

## 9. Backups
`IBackupGame` classifies local/reproducible/remote/excluded: `BackupSet(Root, Id, Items)`; `BackupItem` class `Metadata`, `LocalContent`, `RemoteContent` (locator + SHA-256) or `Excluded` (reason). Platform owns archive paths/traversal/digest/`backup-manifest.json`. After restoring bundled files, `RestoreAsync` re-fetches only remote items, verifies manifest SHA-256, repairs metadata whose archived bytes differ; non-empty failures = failed restore. Recipe records remote artifacts (`--mode files` copies remote bytes). No `IBackupGame` -> incomplete archive with named omission; external store card implements `IExternalStoreGame` so omission is expected. Content collectors must union `IContentReferences` (blob tokens named by durable save snapshots) with instance reachability before deleting. Never archive credentials/tokens/session/machine secrets; exclude with reason.

## 10. Diagnostics and captures
`IDiagnostics`: `ListSourcesAsync(instanceId)` returns absolute log/crash/config/system sources with stable ids/kinds (`session-log`, `game-log`, `crash-report`, `system`, `config`); `DiagnoseAsync` returns stable `DiagnosticFinding`s (code, severity, evidence, optional `Next`), bounded reads, redact credentials, never write/launch/network. `rl diagnose --game <id> --instance <id> --strict` exits non-zero on error finding.
`ICaptureSource.ListRootsAsync` returns absolute roots, instance, suffixes, media kind (`image`/`video`); platform scans declared suffixes only, skips reparse points, bounds files/rows, reads metadata only. `rl captures list|open|share`; `open --path` works headless; `share --to` never overwrites.

## 11. Verification
- Content: list/plan/apply round trip with fake catalog; consent refusal before write; progress stages; stale plan; conflict; failed apply restore.
- Loader: pinned digest; path escape; collision; resume; crash between intent/commit; failed replacement keeps last good bytes.
- Saves: declared roots only; restore confinement; retention; missing root. Backup: classification, remote locator digest, restore failure list, content references. Diagnostics: bounded tail/redaction/no network/write. Captures: suffix filter, symlink skip, limit.
- Use `ModuleTestHost` for module path and real temp dirs for acceptance; never assert on live catalog in gate.

## References

- [`references/content-apply.md`](references/content-apply.md)
- [`references/loaders-and-packs.md`](references/loaders-and-packs.md)
- [`references/saves-backup.md`](references/saves-backup.md)
