Status: current · Owner: rook-devkit · Read next: [Desktop reuse](https://github.com/rookstudio/rook-devkit/blob/main/skills/rook-module-design/references/desktop-reuse.md)

# Module review checklist

Use before merging/publishing. Answer with a path, test or command.

## Contract and identity
- [ ] Module id equals manifest, directory, command root; one `IGameStatus` for `kind: "game"`; `contributes.games` matches `AddGame` exactly.
- [ ] `Configure` is idempotent and writes nothing to disk; no duplicate command/plugin/provider/share/game id.
- [ ] No game name in `rook/`, `rook-core/` or `Re.Module.Sdk`.

## Reuse
- [ ] Install, launch, account, content, save, backup, diagnostics, command and UI behavior use platform/shared seams unless brief records why not.
- [ ] Missing/awkward seam has `ROOK-FRICTION.md` entry with generalized fix; no per-game copy of platform downloader/store/account vault/renderer.

## Desktop and UI
- [ ] Presentation is data first: `ModuleSurface` (`SurfaceSection`/`SurfaceItem`/`SurfaceMount`/`SurfaceForm`/`SurfaceExchangeRequest`) and `GameWorkspaceLayout`/`GameBranding`/`GameCapabilities`/`GameTargetRules` supply terms, policies and capabilities; the host never branches on a game or module id.
- [ ] Native view only for specialized interaction: references `Rook.Desktop.Sdk` + `Respect.Avalonia.UI` (never `Rook.Desktop.App`), uses scoped `DesktopSurfaceContext` actions, `IDesktopNavigationStatus` (`Badge`, `IsBusy`) instead of shifting bars or adding placements, and keeps unsupported snapshots on the data fallback.
- [ ] Controls and states: shared `Respect.Avalonia.UI` controls/tokens (`PageHeader`, `PageToolbar`, `PageTab` vs segmented `Border.segments`/`Button.segment` scope, `DetailCard`, `ActionRow`, `Glyph`/`GlyphKind`, `SelectionMarker`, `RespectMotion`), `GameArtwork`/`GameWordmark`, `DesktopMenu` for menus vs host dialogs for consent/review, search/dropdowns/focus/controller; checked accent, light/dark, reduced motion and narrow/wide on the affected screen in the running launcher.
- [ ] Flow reuse: ordinary launch stays one-click with plan-bound consent (extra effects, diagnostics or overrides use host consent); target add is the in-page `IDesktopTargetCatalog` flow with Back beside page tools and no flat duplicate; content manager reuses shared selection, dependencies and installed state by provider project id; operations use the host board and typed commands carrying `GameId`/`TargetId`; no custom dock, progress, dialog or consent infrastructure.
- [ ] Shared extraction waits for two real consumers, can be named without game/provider id, and removes duplicates; existing controls were checked first; [desktop rules](../skills/rook-module-design/references/desktop-reuse.md) and the canonical [Desktop UX checklist](https://github.com/rookstudio/rook/blob/main/docs/desktop-modules-roadmap.md#desktop-ux-checklist) are answered with evidence.

## Status and surface
- [ ] `InspectAsync` is local, read-only, cheap (no network/writes/process); steps ordered, each undone step names one pasteable command.
- [ ] `NextCommand` typed (`Next` prose); `Capabilities` match reality; `InstallState`/`InstallEvidence` use local evidence; `Facts` are stable machine keys, not sentences.
- [ ] Target ids reused by content/saves/share/launch; commands declare summary, examples, payload type, correct execution kind; `--json` carries same facts; fetch view presentation-only.

## Effects and safety
- [ ] Install uses kernel plan or named store handoff; launch uses approved `LaunchDescription` and `StartAsync` starts it verbatim; `PlayDescriptor` set, no module playtime counter.
- [ ] Content/apply refuses before effect without `Confirmed`/`AllowDownload`; saves/backup declare roots, platform owns snapshot/archive; diagnostics/captures bound reads and redact credentials; every network prefix declared.
- [ ] Secrets never in facts, argv, env literals, logs, JSON or journal; account use goes through capability broker, not provider reference; failed mutation leaves recoverable state and names recovery.
- [ ] Third-party packages without `sandbox.grants.json` work in-process with full API; packages with grants declare least privilege for guest execution (not placement selector/authority); official and third-party follow same host placement ladder (`official-guest` default, `official-in-process`, `in-process`, `force-guest`). Per-module unsandboxed grant is dangerous opt-in (full launcher-user rights, exact identity, reviewed plan hash + confirmation, no fallback/revocation bypass). Account providers/store integrations/daemon handlers are in-process only; guest-compatible modules prove guest acceptance.
- [ ] Privileged effects stay host-owned in both placements; official status adds no second model or bypass.
- [ ] Guest code uses generic seams (`IExternalHandoff` declared launchables + dispatch consent; `ISelectedFileAccess` exact paths, CLI resolves relative params against host cwd, daemon-originated relative uncovered; `IAccountLaunchWorkflow` manifest capability + distinct placeholders + only `Secret: false` visible facts; host-resolved credential grants `http`/`launch`/`tool`; launch `Arguments`; supported contributions). Unsupported families (`accountProvider`/`storeIntegration`/`daemonHandler`) not claimed guest-working; `launchExtension` guest-supported.
- [ ] Guest modules never expect secret-looking settings in bootstrap/config and never supply a header conflicting with host HTTP binding; missing required HTTP credentials/unmapped account material fail closed.
- [ ] Contract extension points use bounded-JSON lane with fresh worker provider dispatch and forwarded consent; legacy CLR generic points not claimed guest-compatible; ContractGen v2 adapters match declared operations/payload validation.

## Tests and docs
- [ ] Conformance passes with right `ModuleKind`; host journey covers load, commands, status, one run, one refusal; acceptance covers claimed journey with temp root/fakes.
- [ ] Guest-runtime registration/acceptance passes with same code; grants-bearing official games cover both placements in CI; crash/recovery covered; package verifies under claimed trust mode; gate ran once after last edit (command/result recorded).
- [ ] README names commands, consent, data layout, limits, verification, compatibility line (host contract/package, placement/trust boundary), third-party notices when needed; no live store/client claim not performed; placement matches host policy and claims no guest capability for unmigrated official games or guest isolation on a runtime-less platform.
