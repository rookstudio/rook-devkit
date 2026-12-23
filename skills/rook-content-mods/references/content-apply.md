# Content apply contract

Source: `rook/src/Re.Module.Contracts/Product/ContentContracts.cs`, `ContentInstallerContracts.cs`, `ContentUpdateContracts.cs`.

## Records
- `ContentProfile(GameId, InstanceId, DisplayName, GameVersion?, Entries, Policy)` with `Sources`, `Conflicts`, `Warnings`, `Edit`, `HasPack`.
- `ContentEntry(Id, Name, Kind, Version?, Source?, Enabled = true, Pinned = false)` with `Dependencies`, `Facts`, init-only zero-based `Order?`.
- `ContentPolicy(Install = "latest-compatible", Pack = "exact", ResolveDependencies = true, CheckUpdates = true)`; `ContentSource(Kind, Prefix, Purpose)`.
- `ContentQuery(InstanceId?, Query = "", Kind?, Limit = 50)` with `Source`, `Page`, `GameVersion`, `Loader`; `ContentPackage(Id, Name, Kind, Version?, Source?, Summary?)` with deps/facts; `ContentSelection(PackageId, Version?, Enabled = true)`.
- `ContentPlanRequest(InstanceId, Selections, Policy = ContentVersionPolicies.LatestCompatible)`; `ContentResolution(CanApply, Packages, Next?)` with `Conflicts`, `Warnings`.
- `ContentApplyRequest(InstanceId, Selections, Policy, AllowDownload = false, Confirmed = false)`; `ContentApplyResult(Applied, Packages, Warnings, Next?)` with `NextCommand`.
- Constants: `ContentInstanceIds.Single = "install"`; `ContentKinds` (Mod, Modpack, ResourcePack, ShaderPack, DataPack, World, ...); `ContentVersionPolicies.Exact|Latest|LatestCompatible`; `ContentApplyStages.Resolve|Download|Write|Verify|Complete`; `ContentErrorCodes.ConsentRequired|DownloadNotAllowed|NoApply|NoEdit|EditUnsupported|NoGame|NoInstance|Ambiguous|InvalidPackage|Unresolvable`.

## Consent
```csharp
if (!request.Confirmed)
    throw new ContentCapabilityException(ContentErrorCodes.ConsentRequired,
        "Installing content requires confirmation.");
if (needsDownload && !request.AllowDownload)
    throw new ContentCapabilityException(ContentErrorCodes.DownloadNotAllowed,
        "This selection downloads packages; rerun with --allow-download.");
// only now touch filesystem or network
```
Platform refuses `rl content install` without `--yes`; `--allow-download` is network grant. Game must not rely on platform alone: interface is callable from game command and test.

## Plan/apply parity
Plan is a promise: keep preview token or deterministic hash of selection + installed state. On apply: if installed state changed since preview, re-resolve and return new plan or refuse with `Next` to re-plan; apply exactly planned versions; return `Applied` with same package ids/versions; if a step fails after writes begin, restore pre-apply state or return exact recovery command; never claim success. Common implementation delegates to game deployment service (`deployment.Plan(request)`, `deployment.Apply(plan, progress, ct)`, map result); never duplicate deployment.

## Edit view
`new ContentEditView(Enabled: true, Order: false, Sort: true)`; platform copies into every `ContentProfile.Edit`; surface renders only supported actions. Unsupported throws `ContentCapabilityException(ContentErrorCodes.EditUnsupported, "...")`. `ContentEntry.Order` zero-based active sequence; reorder returns full profile after write. Conflict listed in `ContentProfile.Conflicts`; game may keep but must show it.

## Updates
`ContentUpdateCheck(GameId, InstanceId?, CurrentVersion?, AvailableVersion?, Available, Summary, Changes)`; `ContentUpdateApplyRequest(GameId, InstanceId?, Confirmed = false)`; `ContentUpdateResult(GameId, InstanceId?, Updated, FromVersion?, ToVersion?, Applied, Summary, Changes)`.
- `CheckAsync` read-only against game source; disk cache allowed only if same source revision gives same answer.
- `ApplyAsync` uses governed mutation as `IContentApply`; no second installer.
- `ContentUpdateGate` returns `Attempted`, `Updated`, `Warning`, `From/ToVersion`; failure is launch warning, never block; launch path calls once.
- `ContentUpdatePolicySettings` is generic key/value seam for durable policy (`updates.policies` stored by platform; game does not own policy store).

## Errors
`content.no-game` unknown game; `content.no-instance` target not published; `content.ambiguous` multiple profiles; `content.invalid-package` malformed selection; `content.unresolvable` dependency/version; `content.consent-required` `Confirmed` false; `content.download-not-allowed` missing `AllowDownload`; `content.no-apply` no `IContentApply`; `content.no-edit` no `IContentEdit`; `content.edit-unsupported` action not in `Edits`.

## Tests
1. List profile with two entries (one disabled); assert order/edit view.
2. Plan selection; assert exact packages and `CanApply`.
3. Apply without `Confirmed`; assert typed refusal and no file changed.
4. Apply without `AllowDownload` for remote package; same.
5. Apply with both; assert bytes, progress stages in order, `Applied` closure.
6. Change installed state between plan and apply; assert refusal or fresh plan, never silent different set.
7. Fail write halfway; assert checkpoint/pre-apply state restored or recovery command returned.
8. Toggle/reorder/sort; assert returned profile; unsupported action throws.
9. Update check with no source; assert `Available = false` and refresh command, no fake update.
