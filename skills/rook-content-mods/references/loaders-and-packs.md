# Loaders, archives and family packs

## Decision
1. Typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore -> **family data pack**.
2. Different loader, standard archive/file model -> **shared installer/deployment primitives** in `Re.GameKit`.
3. Custom protocol, binary patch or in-process loader -> **game-owned installer** with its own recovery, still using kernel for effects when possible.

## Shared installer
`IContentInstaller` (`rook/src/Re.Module.Contracts/Product/ContentInstallerContracts.cs`): `PlanAsync(instanceId, archivePath, mappings, choices, ct)` and `ApplyAsync(ContentArchiveInstallRequest request, progress, ct)`.
- `ContentArchiveMapping(ArchivePrefix, TargetPrefix, RootId, ChoiceKey, ChoiceValue)` maps into declared root; escape refused. `ContentInstallChoices` answers FOMOD/choice; missing required -> `ContentInstallErrorCodes.ChoiceRequired`.
- FOMOD file-dependency planning accepts optional read-only `IInstalledFileInventory`; explicit `Missing`/`Inactive`/`Active` observations resolve, absent inventory/`Unknown` warns and leaves unresolved rather than guessing.
- `ContentArchiveInstallRequest` carries `Confirmed` and `ExpectedPlanHash`; mismatched hash refuses, never silently re-plans. Error codes: `unsupported-format`, `path-escape`, `duplicate-target`, `file-vs-folder`, `choice-required`, `empty`, `consent-required`, `plan-mismatch`, `source-missing`.
- `PinnedArchive`/`PinnedArchiveHarness` (`Re.Module.Testing`): `new PinnedArchive("fixtures/mod.zip", "<64-hex>")`; `PinnedArchiveHarness.PlanAsync(installer, archive, "main", mappings, choices)`, `PlanFomodAsync(archive, gameVersion: "1.20", choices)`. Missing archive, digest mismatch or wrong archive is typed `PinnedArchiveException` before module sees bytes.

## Deployment engine
`Re.GameKit` owns shared deployment: plan/apply with journal and commit point; file ownership/ownership manifest; resume after interruption; backup of last good destination before replacement; atomic move where volume allows, explicit failure otherwise; mode preservation and path confinement.
Rules: never write outside declared target root; never delete last good destination before replacement commits; never assume cross-volume move is atomic; no second ownership ledger (deployment journal is record); failed replacement restores/preserves previous bytes.

## Loader families
`rook-modules/libs/Re.GameFamilies.Loaders/LoaderFamilies.cs` closes supported families:

| Family | Loader | Profile | Roots |
|---|---|---|---|
| `bepinex-thunderstore/v1` | `bepinex5.loader` | `bepinex.content-profile` | `BepInEx`, `doorstop_libs` |
| `bepinex-thunderstore/v1` | `bepinex6.loader` | `bepinex.content-profile` | `BepInEx`, `doorstop_libs`, `dotnet` |
| `melonloader-thunderstore/v1` | `melonloader.loader` | `melonloader.content-profile` (recursive) | `MelonLoader` |

A pack selects primitives:
```json
{
  "schema": 1, "kind": "game-pack", "family": "bepinex-thunderstore/v1",
  "id": "repo", "version": "1.0.0", "displayName": "R.E.P.O.",
  "upstream": { "source": "thunderstore-ecosystem", "revision": "2026-12-05", "label": "repo" },
  "requires": { "minRuntime": 1, "primitives": ["steam.discover", "bepinex5.loader", "thunderstore.source", "bepinex.content-profile"] },
  "game": { "stores": [{ "kind": "steam", "appId": 3241660 }], "processNames": ["REPO"], "executables": ["REPO.exe"], "userDataFolder": "", "storageKey": "repo" },
  "source": { "kind": "thunderstore", "community": "repo" },
  "loader": { "primitive": "bepinex5.loader",
    "package": { "owner": "BepInEx", "name": "BepInExPack", "version": "5.4.2305", "sha256": "<64-hex>" },
    "topLevelFiles": ["doorstop_config.ini", "winhttp.dll", ".doorstop_version"],
    "allowedPaths": ["BepInEx/config/BepInEx.cfg"] },
  "profile": { "primitive": "bepinex.content-profile" },
  "storage": { "primitive": "unity.local-low", "company": "semiwork", "product": "Repo" },
  "launch": { "default": "steam-handoff", "modes": ["steam-handoff"] },
  "share": null, "netplay": null, "provenance": "official-signed",
  "art": { "kind": "png32/v1", "width": 32, "height": 32, "sha256": "<64-hex>", "data": "<base64>" }
}
```
Validation refuses unknown fields/family/primitive, bad id/version, missing sections, loader/profile mismatch, executables inside loader top-level files, unknown art; `share`/`netplay` are null for packs today (do not invent). `storageKey` must equal `id`; external packs need host admission; trusted external pack replaces embedded only with strictly greater semver and compatible storage key.

## Where packs live
- Generated supply: `rook-modules/modules/Re.Module.Recipes/packs/<id>.json` (never hand-edit); curated: `.../catalog/overrides.json` plus reviewed pack.
- Refresh: `rook-modules/scripts/ecosystem-refresh.sh`; generator `tools/Re.Tool.EcosystemSync`. Validate: `python3 scripts/build-pack-index.py --check`, `rl recipe packs validate`, `./gate.sh`.
- Signature v6 covers pack index and every pack file; separate feed uses `publish-pack-feed.py` and `rl feed install`. Effects enabled only when embedded digest index matches every pack and module is signed (`RL_RECIPE_EFFECTS=0` read-only opt-out). Collision with compiled module `eco:<id>` is refused.

## Game-owned loader checklist
- [ ] One installer class, plan type, apply path.
- [ ] Every downloaded archive/package has pinned SHA-256.
- [ ] Archive traversal reduced to paths inside declared root; refuse escape/absolute paths.
- [ ] Top-level files/allowed paths explicit; no glob matching executable.
- [ ] Apply journalled and crash-atomic at commit; failed replacement keeps last good bytes.
- [ ] Remove/uninstall uses ownership ledger and refuses foreign file.
- [ ] Loader version/archive digest in status facts.
- [ ] Tests use `PinnedArchiveHarness` and temp root, never real game install.
