# Module design review

Use before implementation and before packaging. Answer every question with a path, interface name or command; "it will work" is not an answer.

## Level
- [ ] Why not a recipe data pack? Name the behavior the closed family cannot express, or confirm it is not a Steam + BepInEx/Thunderstore family.
- [ ] Why not a platform change? Name the game-specific fact that keeps it in the module.
- [ ] Which repository owns it and which directory? Does any game name leak into `rook/`, `rook-core/` or `Re.Module.Sdk`?

## Identity
- [ ] Module id, group, assembly, entry and catalog id are fixed and consistent.
- [ ] Exactly one `AddGame` for `kind: "game"`; `contributes.games` matches it exactly.
- [ ] No other module owns the command root, game id or subject kind.
- [ ] `after` lists only hard dependencies; offline-capable account use is `afterOptional`.

## Behavior
- [ ] `InspectAsync` reads local state only and survives missing install/corrupt state.
- [ ] Every undone step has one pasteable command; `Targets` ids match content/saves/share/launch ids.
- [ ] `Capabilities` match reality: no fake instances, account support or install ownership.
- [ ] Install is a kernel plan or named store handoff; no private downloader.
- [ ] Launch uses an approved `LaunchDescription`; `StartAsync` does not re-plan.
- [ ] Content is `IContentGame` + `IContentApply` (+ edit/update when real), not a second mod manager.
- [ ] Saves/backup declare roots; platform owns snapshots/archives.
- [ ] Diagnostics read bounded files and redact credentials; captures read metadata only.
- [ ] Sharing uses `IShareGame`; netplay `INetplayGame`; servers `IServerBrowser`.
- [ ] Long work is a daemon operation with progress and terminal outcome.

## Safety
- [ ] Every network prefix declared before consent; every write/delete/process effect has a consent flag and typed refusal.
- [ ] Secrets use `SecretRef`/session material; none in facts, argv, env literals, logs, JSON or journal.
- [ ] Account selection uses the capability broker; game never reads provider-specific tokens.
- [ ] Offline identity uses `IOfflineIdentities` (or documented module profile), never UUID from display name.
- [ ] Failed apply leaves recoverable state and names the owner.
- [ ] `sandbox.grants.json` is a signed least-privilege capability declaration; placement stays host policy, not a module choice.
- [ ] Privileged effects stay host-owned in both placements; official status adds no second API or bypass.

## Surface
- [ ] Commands use `re.product/<root>.*`, have summaries/examples and a payload type.
- [ ] `--json` returns the same facts as text; typed payload stable.
- [ ] Fetch page uses shared `FetchIcon` values and `FetchArt`; no custom renderer.
- [ ] Consent flags carry `ParamEffect`; `Requires` used where a modifier needs `--yes`.
- [ ] Refusals carry code, message and `Next` command.

## Desktop
- [ ] Typed data surface (`ModuleSurface`, `SurfaceForm`, `SurfaceExchangeRequest`, `GameTab`/`GameMenu`) and `GameWorkspaceLayout`/`GameBranding`/`GameCapabilities`/`GameTargetRules` cover the screen before a native view; terms, policies and capabilities are data, never host branches on game/module id.
- [ ] Optional native view references `Rook.Desktop.Sdk` + `Respect.Avalonia.UI` only (no `Rook.Desktop.App`), uses scoped `DesktopSurfaceContext` actions, `IDesktopNavigationStatus` for sidebar badge/activity, shared controls/tokens, `PageTab` vs segmented scope, `DesktopMenu` vs host dialogs; checked light/dark, accent, reduced motion, narrow/wide and controller.
- [ ] Ordinary launch stays one-click with plan-bound consent; target add uses the in-page `IDesktopTargetCatalog` flow with Back aligned to page tools and no flat duplicate; the content manager reuses shared selection/dependencies/installed state by provider project id; operations use the host board and typed commands with game/target ids, with no custom dock or progress UI.
- [ ] Shared extraction waits for two real consumers, can be named without a game/provider, and removes duplicates; answers the canonical checklist and [`desktop-reuse.md`](desktop-reuse.md) with evidence.

## Proof
- [ ] Conformance test with the right `ModuleKind`.
- [ ] `ModuleTestHost` load, command listing, game status and one command run.
- [ ] Acceptance journey for install/launch/content/save as applicable.
- [ ] Guest-runtime registration/acceptance with same code; grants-bearing official games cover both placements in CI.
- [ ] Consent refusal test before any effect; recovery/crash test for module-owned effects.
- [ ] Package verification under claimed trust mode.
- [ ] Definition of done: newcomer can go from `rl status` to launched game without reading source.
