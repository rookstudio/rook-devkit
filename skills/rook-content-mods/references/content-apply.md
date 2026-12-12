# Content apply contract

Source: `rook/src/Re.Module.Contracts/Product/ContentContracts.cs`,
`ContentInstallerContracts.cs`, `ContentUpdateContracts.cs`.

## Records

```csharp
ContentProfile(string GameId, string InstanceId, string DisplayName, string? GameVersion,
    IReadOnlyList<ContentEntry> Entries, ContentPolicy Policy)
{
    IReadOnlyList<ContentSource> Sources;
    IReadOnlyList<ContentConflict> Conflicts;
    IReadOnlyList<string> Warnings;
    ContentEditView Edit;
    bool HasPack;
}

ContentEntry(string Id, string Name, string Kind, string? Version = null,
    string? Source = null, bool Enabled = true, bool Pinned = false)
{
    IReadOnlyList<string> Dependencies;
    IReadOnlyDictionary<string,string> Facts;
    int? Order;                     // init-only, zero-based active sequence
}

ContentPolicy(string Install = "latest-compatible", string Pack = "exact",
    bool ResolveDependencies = true, bool CheckUpdates = true);

ContentSource(string Kind, string Prefix, string Purpose);

ContentQuery(string? InstanceId = null, string Query = "", string? Kind = null, int Limit = 50)
{
    string? Source;
    int Page;
    string? GameVersion;
    string? Loader;
}

ContentPackage(string Id, string Name, string Kind, string? Version = null,
    string? Source = null, string? Summary = null)
{
    IReadOnlyList<ContentPackageDependency> Dependencies;
    IReadOnlyDictionary<string,string> Facts;
}

ContentSelection(string PackageId, string? Version = null, bool Enabled = true);

ContentPlanRequest(string InstanceId, IReadOnlyList<ContentSelection> Selections,
    string Policy = ContentVersionPolicies.LatestCompatible);

ContentResolution(bool CanApply, IReadOnlyList<ContentPackage> Packages, string? Next = null)
{
    IReadOnlyList<ContentConflict> Conflicts;
    IReadOnlyList<string> Warnings;
}

ContentApplyRequest(string InstanceId, IReadOnlyList<ContentSelection> Selections,
    string Policy = ContentVersionPolicies.LatestCompatible,
    bool AllowDownload = false, bool Confirmed = false);

ContentApplyResult(bool Applied, IReadOnlyList<ContentPackage> Packages,
    IReadOnlyList<string> Warnings, string? Next = null)
{
    LauncherNextCommand? NextCommand;
}
```
Constants:

```csharp
ContentInstanceIds.Single = "install";
ContentKinds.Mod, Modpack, ResourcePack, ShaderPack, DataPack, World, ...   // inspect the source for the exact set
ContentVersionPolicies.Exact, Latest, LatestCompatible
ContentApplyStages.Resolve, Download, Write, Verify, Complete
ContentErrorCodes.ConsentRequired, DownloadNotAllowed, NoApply, NoEdit, EditUnsupported,
    NoGame, NoInstance, Ambiguous, InvalidPackage, Unresolvable
```

## Consent

```csharp
if (!request.Confirmed)
    throw new ContentCapabilityException(ContentErrorCodes.ConsentRequired,
        "Installing content requires confirmation.");
if (needsDownload && !request.AllowDownload)
    throw new ContentCapabilityException(ContentErrorCodes.DownloadNotAllowed,
        "This selection downloads packages; rerun with --allow-download.");
// only now touch the filesystem or network
```

The platform refuses `rl content install` without `--yes`; `--allow-download` is the network grant.
A game must not rely on the platform alone: the interface is callable from a game-specific command
and from a test.

## Plan/apply parity

The plan is a promise. Keep a preview token or a deterministic hash of the selection + installed
state. On apply:

- if the installed state changed since the preview, re-resolve and return the new plan, or refuse
  with a `Next` that re-plans;
- apply exactly the versions the plan named;
- return `Applied` with the same package ids/versions;
- if a step fails after writes began, restore the pre-apply state or return the exact recovery
  command; do not claim success.

A common concrete implementation is the game's own deployment service:
`plan = deployment.Plan(request)`, `apply = deployment.Apply(plan, progress, ct)`, then map the
result into `ContentApplyResult`. Do not duplicate deployment.

## Edit view

```csharp
new ContentEditView(Enabled: true, Order: false, Sort: true)
```

The platform copies this view into every `ContentProfile.Edit`. A surface renders only the actions
the game supports. An unsupported method throws:

```csharp
throw new ContentCapabilityException(ContentErrorCodes.EditUnsupported,
    "This game does not support reordering.");
```

`ContentEntry.Order` is zero-based in the active sequence. Reordering returns the full profile after
the write. A conflict is listed in `ContentProfile.Conflicts`; a game may keep a conflict but must
show it, not hide it.

## Updates

```csharp
ContentUpdateCheck(string GameId, string? InstanceId,
    string? CurrentVersion, string? AvailableVersion, bool Available,
    string Summary, IReadOnlyList<string> Changes);

ContentUpdateApplyRequest(string GameId, string? InstanceId = null, bool Confirmed = false);

ContentUpdateResult(string GameId, string? InstanceId, bool Updated,
    string? FromVersion, string? ToVersion, int Applied, string Summary,
    IReadOnlyList<string> Changes);
```

- `CheckAsync` is read-only and compares against the game's own source. It must not write a cache
  into product state; a cache on disk is allowed only if it does not change the answer for the same
  source revision.
- `ApplyAsync` uses the same governed mutation as `IContentApply`; do not build a second installer.
- `ContentUpdateGate` returns `Attempted`, `Updated`, `Warning`, `From/ToVersion`. A failure is a
  launch warning, never a launch block. The launch path calls it once.
- `ContentUpdatePolicySettings` is a generic key/value seam for the durable policy. The platform
  stores `updates.policies`; a game does not own its own policy store.

## Errors

| Code | When |
|---|---|
| `content.no-game` | unknown game id |
| `content.no-instance` | target not published |
| `content.ambiguous` | more than one profile matches |
| `content.invalid-package` | malformed selection/package |
| `content.unresolvable` | dependency or version cannot be satisfied |
| `content.consent-required` | `Confirmed` false |
| `content.download-not-allowed` | download without `AllowDownload` |
| `content.no-apply` | game does not implement `IContentApply` |
| `content.no-edit` | game does not implement `IContentEdit` |
| `content.edit-unsupported` | method not declared in `Edits` |

## Tests

1. List a profile with two entries, one disabled; assert order and edit view.
2. Plan a selection; assert exact packages and `CanApply`.
3. Apply without `Confirmed`; assert the typed refusal and that no file changed.
4. Apply without `AllowDownload` for a remote package; same.
5. Apply with both; assert bytes, progress stages in order and `Applied` closure.
6. Change the installed state between plan and apply; assert a refusal or a fresh plan, never a
   silent different set.
7. Fail the write halfway; assert the checkpoint/pre-apply state is restored or the recovery
   command is returned.
8. Toggle/reorder/sort; assert the returned profile and that an unsupported action throws.
9. Update check with no source; assert `Available = false` and the refresh command, not a fake
   update.
