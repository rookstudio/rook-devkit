# Module review checklist

Use before merging or publishing. Answer with a path, a test or a command.

## Contract and identity

- [ ] Module id equals the manifest, directory and command root.
- [ ] One `IGameStatus` for `kind: "game"`; `contributes.games` matches `AddGame` exactly.
- [ ] `Configure` is idempotent and writes nothing to disk.
- [ ] No duplicate command/plugin/provider/share/game id.
- [ ] No game name in `rook/`, `rook-core/` or `Re.Module.Sdk`.

## Reuse

- [ ] Every install, launch, account, content, save, backup, diagnostics, command and UI behavior
      uses the platform/shared seam unless the brief records why not.
- [ ] A missing or awkward seam has a `ROOK-FRICTION.md` entry with the generalized fix.
- [ ] No per-game copy of a platform downloader, store, account vault or renderer.

## Status and surface

- [ ] `InspectAsync` is local, read-only and cheap; no network, writes or process start.
- [ ] Steps are ordered and each undone step names one pasteable command.
- [ ] `NextCommand` is typed; `Next` remains prose.
- [ ] `Capabilities` match reality.
- [ ] `InstallState`/`InstallEvidence` use real local evidence.
- [ ] `Facts` are stable machine keys, not sentences.
- [ ] Targets ids are reused by content/saves/share/launch.
- [ ] Commands declare summary, examples, payload type and correct execution kind.
- [ ] `--json` carries the same facts; the fetch view is presentation only.

## Effects and safety

- [ ] Install uses a kernel plan or a named store handoff; no private downloader.
- [ ] Launch uses an approved `LaunchDescription`; `StartAsync` starts it verbatim.
- [ ] `PlayDescriptor` is set; no module playtime counter.
- [ ] Content/apply refuses before effect without `Confirmed`/`AllowDownload`.
- [ ] Saves/backup declare roots; platform owns snapshot/archive.
- [ ] Diagnostics/captures bound reads and redact credentials.
- [ ] Every network prefix is declared.
- [ ] Secrets never appear in facts, argv, environment literals, logs, JSON or journal.
- [ ] Account use goes through the capability broker, not a provider reference.
- [ ] A failed mutation leaves a recoverable state and names the recovery.

## Tests

- [ ] Conformance passes with the right `ModuleKind`.
- [ ] Host journey covers load, commands, status, one run and one refusal.
- [ ] Acceptance covers the claimed journey with a temp root and fakes.
- [ ] Crash/recovery is covered for module-owned effects.
- [ ] Package verifies under the claimed trust mode.
- [ ] Gate ran once, after the last edit; command and result recorded.

## Documentation

- [ ] README names commands, consent, data layout, limits and verification.
- [ ] The compatibility line (host contract/package) is stated.
- [ ] Third-party notices exist when bundled assets require them.
- [ ] No claim about a live store/client run that was not performed.
