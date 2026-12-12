# Saves and backups

Two different promises. Do not merge them.

| Capability | Promise | Owner |
|---|---|---|
| `ISaveGame` | A named set of user save roots can be snapshotted and restored | Game declares roots; platform captures, stores, retains and confines |
| `IBackupGame` | The whole game/instance can be archived and restored, including reproducible remote content | Game classifies items; platform archives, verifies and restores |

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
{
    IReadOnlyList<SaveExclusion> Excluded { get; init; }
    IReadOnlyDictionary<string,string> Facts { get; init; }
}
```

Rules:

- `Path` is absolute. A relative path, a path outside the instance, or a root that does not exist is
  a refusal (`save.invalid-set`) or an empty set with a warning; never a guessed path.
- `InstanceId` is a `GameTarget.Id`.
- Retention is per set; the platform keeps the newest N and a safety snapshot before restore.
- `SaveSnapshot` is a platform component (`platform/save-snapshot`, version 1). A game must not
  register or write it.
- Restore is confined to the declared roots; an entry that escapes is `save.target-outside`.
- A restore takes an automatic safety snapshot first. `--yes` is required.
- `IContentReferences.ListAsync` returns blob tokens still named by durable snapshots. A content
  collector must union this with instance reachability before deleting; otherwise a restore point's
  bytes look unreachable.

## `IBackupGame`

```csharp
public interface IBackupGame
{
    string GameId { get; }
    Task<IReadOnlyList<BackupSet>> DescribeBackupAsync(CancellationToken ct = default);
    Task<BackupRestoreResult> RestoreAsync(BackupRestoreContext context,
        CancellationToken ct = default);
}

public enum BackupContentClass { Metadata, LocalContent, RemoteContent, Excluded }

public sealed record BackupRemoteArtifact(string Locator, string Sha256);
public sealed record BackupItem(string SourcePath, BackupContentClass Class,
    string? Reason = null, BackupRemoteArtifact? Remote = null);
public sealed record BackupSet(string Id, string DisplayName, string Root,
    IReadOnlyList<BackupItem> Items)
{
    string? RestoreHint { get; init; }
    IReadOnlyList<string> Warnings { get; init; }
}
```

Rules:

- `Root` is absolute; every `SourcePath` is inside it. The platform owns archive paths and the
  manifest; the game never chooses an archive path.
- `Metadata` and `LocalContent` are copied into the archive. `RemoteContent` records a locator and a
  SHA-256; `Excluded` records the reason and is never copied.
- After the platform restores bundled files, it calls `RestoreAsync` with the current item paths.
  The game re-fetches only remote items, verifies each digest, and repairs game metadata whose
  archived bytes differ. A non-empty `Failures` list is a failed restore.
- A module without `IBackupGame` produces an incomplete archive with a named omission. An external
  store card implements `IExternalStoreGame` so its omission is expected, not a failure of the
  launcher's own archive.
- Do not copy a 30 GiB asset pack into the launcher archive; mark it `RemoteContent`.
- Do not archive a credential, token, session file or machine-specific secret. Classify and exclude
  it with a reason.

## Status facts

Expose enough for a surface to explain the state without reading internals:

- saves: set id, display name, root count, retention, last snapshot time;
- backup: set id, item counts by class, approximate bytes, remote item count;
- loader/content: loader version and archive digest.

Facts are machine keys; do not put a human sentence in a fact.

## Error codes

| Code | Meaning |
|---|---|
| `save.no-set` | no save set for the game/instance |
| `save.no-snapshot` | requested snapshot does not exist |
| `save.incomplete` | snapshot lacks a declared root/blob |
| `save.confirmation` | restore/delete without `--yes` |
| `save.target-outside` | entry escapes a declared root |
| `save.invalid-set` | malformed set (relative root, duplicate id, no roots) |

Backup failures are returned as warnings/failures in `BackupRestoreResult`; an archive that fails
verification is refused before extraction.

## Tests

1. `ListAsync` returns absolute roots and the expected ids for each target.
2. A missing root is an empty set/warning, not an exception that kills status.
3. Create a snapshot, mutate the files, restore; assert exact bytes and the safety snapshot.
4. Restore an entry with `../../` in the relative path; assert `save.target-outside`.
5. Backup with one remote artifact and one excluded path; assert the manifest classes and that
   restore re-fetches only the remote item.
6. Restore with a remote digest mismatch; assert a non-empty failure list and no silent success.
7. Delete unreachable content while a snapshot references a blob; assert the blob survives.
