# Loaders, archives and family packs

## Decision

1. Typical Steam + BepInEx 5/6 or recursive MelonLoader + Thunderstore? Use a **family data pack**.
2. A different loader but a standard archive/file model? Use the **shared installer/deployment
   primitives** in `Re.GameKit`.
3. A custom protocol, binary patch or in-process loader? The **game-owned installer**, with its
   own recovery, still using the kernel for effects when possible.

## Shared installer

`IContentInstaller` (`rook/src/Re.Module.Contracts/Product/ContentInstallerContracts.cs`):

```csharp
Task<ContentArchiveInstallPlan> PlanAsync(string instanceId, string archivePath,
    IReadOnlyList<ContentArchiveMapping> mappings, ContentInstallChoices choices,
    CancellationToken ct = default);

Task<ContentArchiveInstallResult> ApplyAsync(ContentArchiveInstallRequest request,
    IProgress<ContentApplyProgress>? progress = null, CancellationToken ct = default);
```

- `ContentArchiveMapping(ArchivePrefix, TargetPrefix, RootId, ChoiceKey, ChoiceValue)` maps archive
  paths into a declared root. A mapping that escapes the root is refused.
- `ContentInstallChoices` is the FOMOD/choice answer set; `ContentInstallErrorCodes.ChoiceRequired`
  when a required choice is missing.
- FOMOD file-dependency planning accepts an optional read-only `IInstalledFileInventory`: explicit
  `Missing`/`Inactive`/`Active` observations resolve a dependency, while an absent inventory or
  `Unknown` observation warns and leaves it unresolved rather than guessing.
- `ContentArchiveInstallRequest` carries `Confirmed` and `ExpectedPlanHash`. An apply whose plan
  hash no longer matches refuses; do not silently re-plan.
- Error codes: `unsupported-format`, `path-escape`, `duplicate-target`, `file-vs-folder`,
  `choice-required`, `empty`, `consent-required`, `plan-mismatch`, `source-missing`.

`PinnedArchive` / `PinnedArchiveHarness` (`Re.Module.Testing`):

```csharp
var archive = new PinnedArchive("fixtures/mod.zip", "<64-hex>");
var plan = await PinnedArchiveHarness.PlanAsync(installer, archive, "main", mappings, choices);
var fomod = await PinnedArchiveHarness.PlanFomodAsync(archive, gameVersion: "1.20", choices);
```

A missing archive, a digest mismatch or an apply naming another archive is a typed
`PinnedArchiveException` before the module sees bytes.

## Deployment engine

`Re.GameKit` owns the shared deployment path used by game modules:

- plan/apply with a journal and a commit point;
- file ownership and an ownership manifest;
- resume after interruption;
- backup of the last good destination before replacement;
- atomic move where the volume allows, explicit failure where it does not;
- mode preservation and path confinement.

Rules a game must not break:

- Do not write outside the declared target root.
- Do not delete the last good destination before the replacement is committed.
- Do not assume a cross-volume move is atomic.
- Do not keep a second ownership ledger; the deployment journal is the record.
- A failed replacement restores or preserves the previous bytes.

## Loader families

`rook-modules/modules/Re.Module.Recipes/LoaderFamilies.cs` closes the supported families:

| Family | Loader | Profile | Roots |
|---|---|---|---|
| `bepinex-thunderstore/v1` | `bepinex5.loader` | `bepinex.content-profile` | `BepInEx`, `doorstop_libs` |
| `bepinex-thunderstore/v1` | `bepinex6.loader` | `bepinex.content-profile` | `BepInEx`, `doorstop_libs`, `dotnet` |
| `melonloader-thunderstore/v1` | `melonloader.loader` | `melonloader.content-profile` (recursive) | `MelonLoader` |

A pack selects primitives:

```json
{
  "schema": 1,
  "kind": "game-pack",
  "family": "bepinex-thunderstore/v1",
  "id": "repo",
  "version": "1.0.0",
  "displayName": "R.E.P.O.",
  "upstream": { "source": "thunderstore-ecosystem", "revision": "2026-12-05", "label": "repo" },
  "requires": { "minRuntime": 1, "primitives": ["steam.discover", "bepinex5.loader", "thunderstore.source", "bepinex.content-profile"] },
  "game": {
    "stores": [{ "kind": "steam", "appId": 3241660 }],
    "processNames": ["REPO"],
    "executables": ["REPO.exe"],
    "userDataFolder": "",
    "storageKey": "repo"
  },
  "source": { "kind": "thunderstore", "community": "repo" },
  "loader": {
    "primitive": "bepinex5.loader",
    "package": { "owner": "BepInEx", "name": "BepInExPack", "version": "5.4.2305", "sha256": "<64-hex>" },
    "topLevelFiles": ["doorstop_config.ini", "winhttp.dll", ".doorstop_version"],
    "allowedPaths": ["BepInEx/config/BepInEx.cfg"]
  },
  "profile": { "primitive": "bepinex.content-profile" },
  "storage": { "primitive": "unity.local-low", "company": "semiwork", "product": "Repo" },
  "launch": { "default": "steam-handoff", "modes": ["steam-handoff"] },
  "share": null,
  "netplay": null,
  "provenance": "official-signed",
  "art": { "kind": "png32/v1", "width": 32, "height": 32, "sha256": "<64-hex>", "data": "<base64>" }
}
```

Validation refuses unknown fields, unknown family/primitive, bad id/version, missing sections,
loader/profile mismatch, executables inside loader top-level files, and unknown art. `share` and
`netplay` are null for packs today; do not invent them.

A pack's `storageKey` must equal its `id`. External packs need host admission; a trusted external
pack replaces an embedded one only with a strictly greater semver and a compatible storage key.

## Where packs live

- Generated supply: `rook-modules/modules/Re.Module.Recipes/packs/<id>.json` (never hand-edit).
- Curated: `rook-modules/modules/Re.Module.Recipes/catalog/overrides.json` plus a reviewed pack.
- Refresh: `rook-modules/scripts/ecosystem-refresh.sh`; the generator is
  `tools/Re.Tool.EcosystemSync`.
- Validate: `python3 scripts/build-pack-index.py --check`, `rl recipe packs validate`,
  `./gate.sh`.
- Sign: the `recipes` module's signature version 6 manifest signature covers the pack index and every pack file.
  A separately shipped feed uses `publish-pack-feed.py` and `rl feed install`.
- Effects: enabled only when the embedded digest index matches every pack and the module is signed
  (`RL_RECIPE_EFFECTS=0` is the read-only opt-out). A pack whose `eco:<id>` collides with a compiled
  module is refused.

## A game-owned loader checklist

- [ ] One installer class, one plan type, one apply path.
- [ ] Every downloaded archive/package has a pinned SHA-256.
- [ ] Archive traversal reduces to paths inside the declared root; refuse escape and absolute paths.
- [ ] Top-level files and allowed paths are explicit; no glob that matches the executable.
- [ ] Apply is journalled and crash-atomic at the commit point.
- [ ] A failed replacement keeps the last good bytes.
- [ ] Remove/uninstall uses the ownership ledger and refuses a foreign file.
- [ ] The loader's own version and archive digest are in status facts.
- [ ] Tests use `PinnedArchiveHarness` and a temp root, never the real game install.
