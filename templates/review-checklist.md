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
- [ ] Third-party packages without `sandbox.grants.json` work in-process with the full
      `IModuleConfiguration` API; packages that ship grants declare least privilege for guest
      execution, not a placement selector or authority grant. Official and third-party modules
      follow the same host placement ladder (`official-guest` default, `official-in-process`,
      `in-process` disabling the guest sandbox for every admitted module, `force-guest` strict).
      An explicit per-module unsandboxed grant (backend/CLI/API/desktop UI) overrides guest
      placement for a granted package outside `in-process`/`force-guest`, with full launcher-user
      rights, exact identity binding, reviewed plan hash + confirmation, no fallback and no
      revocation bypass. Account providers, store integrations and daemon handlers are in-process
      only; guest-compatible modules prove guest acceptance.
- [ ] Privileged effects stay host-owned in both placements; official status adds no second module
      model or official-only API bypass.
- [ ] Guest code uses the generic seams (`IExternalHandoff` with declared launchables + dispatch
      consent, `ISelectedFileAccess` with exact selected paths; CLI resolves relative selected-file
      parameters against host cwd while daemon-originated relative invocations remain uncovered,
      `IAccountLaunchWorkflow` with manifest-declared capability, distinct placeholders and only
      explicitly non-secret visible facts, host-resolved `credential` grants: `usage: "http"` with
      required `header` and secret-looking declared host `setting` + optional `prefix` (injected per
      origin/redirect hop, never guest-visible), and `usage: "launch"`/`"tool"` with secret-looking
      declared host `setting` + distinct bounded `placeholder` (injected/substituted and censored
      host-side; never guest-visible), launch `Arguments`, supported contributions); unsupported
      families (`accountProvider`/`storeIntegration`/`daemonHandler`) are not claimed as
      guest-working; `launchExtension` is guest-supported.
- [ ] Guest modules never expect secret-looking settings in their bootstrap/config and never
      supply a header conflicting with a host HTTP credential binding; missing required HTTP
      credentials or missing/unmapped account material fail closed.
- [ ] Contract extension points use the bounded-JSON lane with fresh worker provider dispatch and
      forwarded consent; legacy CLR generic extension points are not claimed guest-compatible;
      generated ContractGen v2 extension-point adapters match declared operations and payload
      validation where claimed.

## Tests

- [ ] Conformance passes with the right `ModuleKind`.
- [ ] Host journey covers load, commands, status, one run and one refusal.
- [ ] Acceptance covers the claimed journey with a temp root and fakes.
- [ ] Guest-runtime registration and acceptance pass with the same code; grants-bearing official
      games cover both guest and in-process placements in CI.
- [ ] Crash/recovery is covered for module-owned effects.
- [ ] Package verifies under the claimed trust mode.
- [ ] Gate ran once, after the last edit; command and result recorded.

## Documentation

- [ ] README names commands, consent, data layout, limits and verification.
- [ ] The compatibility line (host contract/package, placement/trust boundary) is stated.
- [ ] Placement matches host policy and the README does not claim guest capability for unmigrated
      official games or guest isolation on a platform without a guest runtime.
- [ ] Third-party notices exist when bundled assets require them.
- [ ] No claim about a live store/client run that was not performed.
