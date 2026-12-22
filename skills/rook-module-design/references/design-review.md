# Module design review

Use this before implementation and again before packaging. Answer every question with a path, an
interface name or a command. "It will work" is not an answer.

## Level

- [ ] Why is this not a recipe data pack? Name the behavior the closed family cannot express, or
      confirm the game is not a Steam + BepInEx/Thunderstore family.
- [ ] Why is this not a platform change? Name the game-specific fact that keeps it in the module.
- [ ] Which repository owns it, and which directory?
- [ ] Does any game name leak into `rook/`, `rook-core/` or `Re.Module.Sdk`?

## Identity

- [ ] Module id, group, assembly, entry and catalog id are fixed and consistent.
- [ ] Exactly one `AddGame` for `kind: "game"`; `contributes.games` matches it exactly.
- [ ] No other module already owns the command root, game id or subject kind.
- [ ] `after` lists only hard dependencies; offline-capable account use is `afterOptional`.

## Behavior

- [ ] `InspectAsync` reads local state only and survives a missing install/corrupt state.
- [ ] Every undone step has one pasteable command.
- [ ] `Targets` ids are the same ids used by content, saves, share and launch.
- [ ] `Capabilities` match reality: no fake instances, no fake account support, no fake install
      ownership.
- [ ] Install is a plan through the kernel, or a named store handoff. No private downloader.
- [ ] Launch is an approved `LaunchDescription`; `StartAsync` does not re-plan.
- [ ] Content is `IContentGame` + `IContentApply` (plus edit/update when real), not a second mod
      manager.
- [ ] Saves/backup declare roots; the platform owns snapshots and archives.
- [ ] Diagnostics read bounded files and redact credentials; captures read metadata only.
- [ ] Sharing uses `IShareGame`; netplay uses `INetplayGame`; servers use `IServerBrowser`.
- [ ] Long work is a daemon operation with progress and a terminal outcome.

## Safety

- [ ] Every network prefix is declared before consent.
- [ ] Every write/delete/process effect has a consent flag and a typed refusal.
- [ ] Secrets use `SecretRef`/session material; none appear in facts, argv, env literals, logs,
      JSON or the journal.
- [ ] Account selection uses the capability broker; the game never reads provider-specific tokens.
- [ ] Offline identity is `IOfflineIdentities` (or a documented module-owned profile), never a UUID
      derived from a display name.
- [ ] A failed apply leaves a recoverable state, and the design says who recovers it.
- [ ] `sandbox.grants.json` is a signed least-privilege capability declaration for guest execution;
      placement remains host policy, not a module choice.
- [ ] Privileged effects stay host-owned in both placements; official status adds no second API
      surface or official-only bypass.

## Surface

- [ ] Commands use `re.product/<root>.*`, have summaries/examples and a payload type.
- [ ] `--json` returns the same facts as text; the typed payload is stable.
- [ ] The fetch page uses shared `FetchIcon` values and `FetchArt`; no custom renderer.
- [ ] Consent flags carry `ParamEffect`; `Requires` is used where a modifier needs its `--yes`.
- [ ] Refusals carry a code, a message and a `Next` command.

## Proof

- [ ] Conformance test with the right `ModuleKind`.
- [ ] `ModuleTestHost` load, command listing, game status and one command run.
- [ ] Acceptance journey for install/launch/content/save as applicable.
- [ ] Guest-runtime registration and acceptance with the same code; grants-bearing official games
      cover both guest and in-process placements in CI.
- [ ] Consent refusal test before any effect.
- [ ] Recovery/crash test for every module-owned effect.
- [ ] Package verification under the claimed trust mode.
- [ ] Definition of done: a newcomer can go from `rl status` to a launched game without reading
      the source.
