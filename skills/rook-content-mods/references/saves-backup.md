# Saves and backups

Two promises; do not merge them.

| Capability | Promise | Owner |
|---|---|---|
| `ISaveGame` | Named set of user save roots can be snapshotted/restored | Game declares roots; platform captures/stores/retains/confines |
| `IBackupGame` | Whole game/instance can be archived/restored including reproducible remote content | Game classifies items; platform archives/verifies/restores |

## `ISaveGame`
```csharp
public interface ISaveGame
{
    string GameId { get; }
    Task<IReadOnlyList<SaveSet>> ListAsync(CancellationToken ct = default);
    Task<SaveSet?> GetAsync(string instanceId, CancellationToken ct = default);
}
public sealed record SaveRoot(string Id, string Path, string? DisplayName = null);
public sealed record SaveExclusion(string RootId, string RelativePath, string Reason);
public sealed record SaveSet(string GameId, string InstanceId, string DisplayName,
    string? GameVersion, IReadOnlyList<SaveRoot> Roots, int Retention = 10)
{ IReadOnlyList<SaveExclusion> Excluded { get; init; } IReadOnlyDictionary<string,string> Facts { get; init; } }
```
- `Path` absolute; relative/outside-instance/missing root is refusal (`save.invalid-set`) or empty set with warning, never guessed path. `InstanceId` is a `GameTarget.Id`.
- Retention per set; platform keeps newest N and safety snapshot before restore.
- `SaveSnapshot` is platform component (`platform/save-snapshot`, version 1); game must not register/write it. Restore confined to declared roots; escape is `save.target-outside`; restore takes automatic safety snapshot first and requires `--yes`.
- `IContentReferences.ListAsync` returns blob tokens named by durable snapshots; content collector unions with instance reachability before deletion.

## `IBackupGame`
```csharp
public interface IBackupGame
{
    string GameId { get; }
    Task<IReadOnlyList<BackupSet>> DescribeBackupAsync(CancellationToken ct = default);
    Task<BackupRestoreResult> RestoreAsync(BackupRestoreContext context, CancellationToken ct = default);
}
public enum BackupContentClass { Metadata, LocalContent, RemoteContent, Excluded }
public sealed record BackupRemoteArtifact(string Locator, string Sha256);
public sealed record BackupItem(string SourcePath, BackupContentClass Class,
    string? Reason = null, BackupRemoteArtifact? Remote = null);
public sealed record BackupSet(string Id, string DisplayName, string Root,
    IReadOnlyList<BackupItem> Items)
{ string? RestoreHint { get; init; } IReadOnlyList<string> Warnings { get; init; } }
```
- `Root` absolute; every `SourcePath` inside it; platform owns archive paths/manifest; game never chooses archive path.
- `Metadata`/`LocalContent` copied; `RemoteContent` records locator + SHA-256; `Excluded` records reason and never copied.
- After platform restores bundled files, `RestoreAsync` gets current item paths; game re-fetches only remote items, verifies each digest, repairs game metadata whose archived bytes differ; non-empty failures = failed restore.
- Module without `IBackupGame` produces incomplete archive with named omission; external store card implements `IExternalStoreGame` so omission is expected, not launcher archive failure.
- Do not copy 30 GiB asset pack into archive; mark `RemoteContent`. Never archive credential/token/session/machine secret; exclude with reason.

## Status facts
Expose saves (set id, display name, root count, retention, last snapshot time), backup (set id, item counts by class, approximate bytes, remote count), loader/content (loader version, archive digest). Facts are machine keys, not sentences.

## Error codes
`save.no-set` no set; `save.no-snapshot` missing snapshot; `save.incomplete` missing root/blob; `save.confirmation` restore/delete without `--yes`; `save.target-outside` entry escapes root; `save.invalid-set` malformed set. Backup failures return warnings/failures in `BackupRestoreResult`; archive failing verification refused before extraction.

## Tests
1. `ListAsync` returns absolute roots/expected ids per target. 2. Missing root is empty set/warning, not exception killing status. 3. Snapshot, mutate, restore: exact bytes + safety snapshot. 4. `../../` restore entry gives `save.target-outside`. 5. Backup with remote artifact + excluded path: manifest classes and restore re-fetches only remote. 6. Remote digest mismatch gives non-empty failures, no silent success. 7. Delete unreachable content while snapshot references blob: blob survives.
