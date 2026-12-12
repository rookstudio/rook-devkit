---
name: rook-content-mods
description: Implement Rook content, mod loaders, packs, saves, backups, diagnostics, captures and update policies. Use when a game has mods, user content, save files, a loader, screenshots, logs, client updates or family data packs.
---

# Content, mods, saves and diagnostics

Rook already owns content profiles and plans, consented apply, deployment journal and crash
recovery, save snapshots, backups, diagnostics shaping, capture scanning and update policy. A game
supplies the game-specific facts and the mutation, then delegates.

Read `rook-module-design` first. This skill assumes the game status object exists.

If the game is a closed Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore family, stop:
the answer is a recipe data pack, not a code-owned content stack. This skill is for a compiled game
whose loader/content behavior the family cannot express.

Before writing a content model, check the shared types. "IContentGame over Thunderstore plus
File.Copy" is not the intended path:

| Need | Shared seam |
|---|---|
| Plan/apply, ownership, staging, rollback, crash recovery | `IContentDeployment`, `ContentDeploymentEngine` |
| Archive/FOMOD mapping and apply | `ContentArchiveInstaller`, `ContentFomodPlanner` |
| Thunderstore catalog and package resolution | `IThunderstoreClient`, `ThunderstoreResolver` |
| Steam discovery and handoff launch | `SteamEnvironment`, `SteamClient.LaunchAsync` |
| BepInEx/MelonLoader family behavior | the `recipes` pack runtime, not a copy |

## 1. Choose the content model

| Reality | Implement | Do not |
|---|---|---|
| Game has a mod/pack set Rook can list and apply | `IContentGame` + `IContentApply`, optionally `IContentEdit` | A second mod manager with its own database |
| Game has an enabled set/load order but no downloads | `IContentGame` + `IContentEdit` (+ `IContentApply` if a full desired state is applied) | Fake package search |
| Store owns the binary, game owns mod updates | `IContentUpdate` only | Claiming `ManagesInstall` |
| Server owns content; user cannot change it | nothing | `IContentGame` over server state |
| Game has no user content | nothing | Empty implementations to "satisfy" a surface |

The platform discovers capabilities by type from the single `IGameStatus` object. There is no
second registration.

## 2. Content identity and targets

- `ContentProfile.InstanceId` is a `GameTarget.Id`.
- A game with one install and no instance model uses `ContentInstanceIds.Single` (`"install"`) and
  publishes one `Global` target with that id.
- A game with instances/profiles uses the same ids as `GameStatus.Targets`; `--instance` never asks
  the platform to guess.
- `Targets` is the canonical list. Do not return a content profile for an id the card does not
  publish.
- `GameTargetCapabilities.Content` marks a target the content commands may address;
  `GameTargetCapabilities.Backup` + `CheckpointSets` makes a destructive apply checkpointed.

## 3. List, search, plan

```csharp
public Task<IReadOnlyList<ContentProfile>> ListProfilesAsync(CancellationToken ct);
public Task<IReadOnlyList<ContentPackage>> SearchAsync(ContentQuery query, CancellationToken ct);
public Task<ContentResolution> ResolveAsync(ContentPlanRequest request, CancellationToken ct);
```

- `ListProfilesAsync` reads installed state; no network, no writes. It returns entries the game
  actually materializes, plus policy, sources, conflicts and warnings.
- `SearchAsync` reads a catalog. Cache locally when the source is expensive; a search failure is a
  warning, not a crash. Do not download a package during search.
- `ResolveAsync` is a **preview**. It returns the exact closure the apply path would write:
  versions, dependencies, conflicts, bytes, source prefixes. It must be deterministic for the same
  request and installed state.
- `ContentEntry.Order` is the zero-based active sequence. `ContentProfile.Conflicts` and `.Warnings`
  describe the installed set, not a preview.
- `ContentPolicy` defaults: install `latest-compatible`, pack `exact`, resolve dependencies, check
  updates. Change only what the game can enforce.

## 4. Apply

```csharp
public Task<ContentApplyResult> ApplyAsync(ContentApplyRequest request,
    IProgress<ContentApplyProgress>? progress, CancellationToken ct = default);
```

Hard rules:

1. Refuse before any effect when `request.Confirmed` is false
   (`ContentErrorCodes.ConsentRequired`) or when the request needs a download and
   `AllowDownload` is false (`ContentErrorCodes.DownloadNotAllowed`).
2. Apply the same closure the plan resolved. If the plan is stale, refuse or re-plan explicitly;
   never silently install a different set.
3. Reuse the game's governed mutation path (kernel plan, deployment engine, archive installer).
   Do not grow a second installer.
4. Report progress with `ContentApplyStages`: `resolve`, `download`, `write`, `verify`, `complete`.
   A game may add a token, but a surface must not parse game prose.
5. Return the exact applied closure in `ContentApplyResult`, including failures/warnings and
   `NextCommand` when a continuation exists. `ToCommandLine()` renders it; `Next` stays for older
   consumers.
6. A failed apply leaves a recoverable state. Restore the checkpoint the platform took, or refuse
   before the first destructive write.

Platform surface: `rl content list|search|plan|show|install|enable|disable|order|sort|update`.
A game-specific command may remain as a thin advanced surface over the same service.

## 5. Edit and order

`IContentEdit` mutates what the game already lists:

- `Edits` is a `ContentEditView` of what the game really performs. The platform stamps it into every
  profile as `edit`; a surface renders only those affordances.
- `SetEnabledAsync`, `ReorderAsync`, `SortAsync` return the profile after the write.
- An unsupported method throws `ContentCapabilityException(ContentErrorCodes.EditUnsupported, ...)`;
  it must not silently no-op.
- A request without `Confirmed` is `ContentErrorCodes.ConsentRequired`.
- Sorting is the game's own algorithm (loadAfter/loadBefore rules, pinned order). Do not reimplement
  a generic sorter in the platform.

## 6. Content updates

`IContentUpdate` moves content, never the install. The platform admits it on
`GameCapabilities.ManagesInstall` or `HasMods`.

- `CheckAsync` is a read-only comparison against the game's own source. No durable write.
- `ApplyAsync` reuses the governed mutation. A failed check or apply is a launch warning, not a
  blocker (unless the game's mandatory install policy applies, and that is `IGameUpdate`, not
  content).
- Report `Available = false` and the explicit refresh command when the source publishes no
  installed-vs-latest pair. Do not invent an update.
- Modes: `manual`, `on-launch`, `always`, `high-priority`; a local `HH:mm-HH:mm` window may wrap
  midnight; the global concurrency cap bounds one run.
- The daemon evaluates `always`/`high-priority` one minute after startup and every six hours;
  `on-launch` is the game's launch path; `rl content update run` evaluates due policy immediately.
- External stores never expose this capability; their updater remains authoritative.

## 7. Loaders and archives

Three options, in order of preference:

1. **Recipe family pack** - a closed Steam + BepInEx/Thunderstore or recursive MelonLoader game.
   Lives in `rook-modules/modules/Re.Module.Recipes/packs/`; generated or curated. No code.
2. **Shared installer primitives** - `Re.GameKit` content installer, archive/FOMOD planner,
   deployment engine, ownership journal. Use them for a game-specific loader that still fits the
   shared model.
3. **Game-owned installer** - only when the loader has a protocol the shared model cannot express.
   The module owns recovery; the plan still declares effects if it uses the kernel.

Never hand-edit a generated pack. A curated pack is a reviewed override; the generator is the only
writer of generated supply. A pack cannot add argv, env, paths, hosts or install rules.

For a loader archive:

- pin the archive SHA-256 and every downloaded package digest;
- declare allowed paths and top-level files; refuse an archive that escapes the target;
- use `PinnedArchiveHarness` in tests so a fixture mismatch fails before the module sees bytes;
- use the deployment engine for atomic apply, file ownership, resume and rollback;
- a cross-volume move is not atomic; the engine journals its commit point;
- a failed replacement must not delete the last good destination.

Read `references/loaders-and-packs.md` for the installer/FOMOD/deployment contracts and family
pack schema.

## 8. Saves

```csharp
public Task<IReadOnlyList<SaveSet>> ListAsync(CancellationToken ct);
public Task<SaveSet?> GetAsync(string instanceId, CancellationToken ct);
```

- Declare absolute roots with stable ids and display names; add exclusions with a reason.
- The platform owns capture, the content-addressed `SaveSnapshot`, confirmation, the automatic
  safety snapshot, retention (default 10) and restore confinement.
- Never store a snapshot manifest component in a game; `platform/save-snapshot` is registered once.
- Restore never writes outside the declared roots.
- A game with no user saves does not implement `ISaveGame`.

## 9. Backups

`IBackupGame` describes what is local, reproducible, remote or excluded:

- `BackupSet(Root, Id, Items)`; `BackupItem` classification `Metadata`, `LocalContent`,
  `RemoteContent` (with locator + SHA-256) or `Excluded` (with reason).
- The platform owns archive paths, traversal, digest verification and `backup-manifest.json`.
- After the platform restores bundled files, `RestoreAsync` re-fetches only remote items, verifies
  the manifest SHA-256 and repairs metadata whose archived bytes differ. A non-empty failure list is
  a failed restore.
- A recipe records remote artifacts; `--mode files` copies remote bytes.
- A game status without `IBackupGame` is an incomplete archive with a named omission. An external
  store card uses `IExternalStoreGame` so its omission does not mark the launcher's own archive
  incomplete.
- A game that collects unreachable content must union `IContentReferences` (blob tokens named by
  durable save snapshots) with its own reachability before deleting; otherwise it deletes a restore
  point's bytes.

## 10. Diagnostics and captures

`IDiagnostics`:

- `ListSourcesAsync(instanceId)` returns absolute log/crash/config/system sources with stable ids
  and kinds (`session-log`, `game-log`, `crash-report`, `system`, `config`).
- `DiagnoseAsync` returns stable `DiagnosticFinding`s with code, severity, evidence and optional
  `Next`. Bound every read, redact credentials, never write, launch or reach the network.
- `rl diagnose --game <id> --instance <id> --strict` exits non-zero on an error finding.

`ICaptureSource`:

- `ListRootsAsync` returns absolute roots, the instance each belongs to, suffixes and media kind
  (`image`/`video`). The platform scans only declared suffixes, skips reparse points, bounds files
  and rows, and reads metadata only.
- `rl captures list|open|share`; `open --path` works headless; `share --to` never overwrites.

## 11. Verification

- Content: list/plan/apply round trip with a fake catalog; consent refusal before any write;
  progress stages; stale plan; conflict; failed apply restore.
- Loader: pinned archive digest; path escape; collision; resume; crash between intent and commit;
  failed replacement keeps the last good bytes.
- Saves: declared roots only; restore confinement; retention; missing root.
- Backup: classification, remote locator digest, restore failure list, content references.
- Diagnostics: bounded tail, redaction, no network/write.
- Captures: suffix filter, symlink skip, limit.

Use `ModuleTestHost` for the module-level path and real temp directories for the acceptance path.
Never assert on a live catalog in the gate.

## References

- [`references/content-apply.md`](references/content-apply.md)
- [`references/loaders-and-packs.md`](references/loaders-and-packs.md)
- [`references/saves-backup.md`](references/saves-backup.md)
