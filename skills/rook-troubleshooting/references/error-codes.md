# Error code reference

Stable machine tokens; prefer code over prose. `Next` is the fixing action; a code without one is a platform/module gap.

## Loader, manifest and trust
- `MODULE_ABI_MISMATCH` / `module.abi-mismatch` — assembly references another `Re.Module.Contracts` major; rebuild against host contract, no negotiation.
- `Module '<id>' speaks contract N; this host speaks 5` — assembly stamp differs; rebuild. `manifest schema N` / `package format N` / `signature version N` — rebuild or re-pack/re-sign (`--v6`) with current launcher; schema 1-4, formats other than 2 and signature v1-5 refused.
- `unknown field` / `unknown kind|distribution|execution` — remove field/invalid token; use `game`/`extension`, `bundled`/`registry`, `in-process`.
- `missing dependency` — required `after`/`requires` id absent; install it or make edge optional. `dependency cycle` — break cycle. `duplicate module id` — remove one; first stays. `invalid capability` — lowercase `domain:name`, no duplicates.
- `signature/digest failure` — tampered/wrong files; re-sign after last change. `revoked` — signed revocation matches; do not bypass, publish new version.

## Sandbox and placement
- `sandbox.unavailable` — guest dispatch/placement on Linux requires guest controls; use qualified Linux x86-64 host; fails closed, no in-process fallback.
- `module.placement.force-guest-no-grants` / `module.placement.guest-unavailable` — strict `force-guest` refuses ungranted package or host without guest runtime; unsandboxed grants ignored; ship signed grants + guest acceptance or change `modules.placement` deliberately (`in-process` disables guest sandbox for every admitted module).
- `sandbox.grant-consent-required` / `sandbox.grant-denied` — grants-bearing guest lacks per-profile approval or approval declined; approve via consent path, do not bypass placement.
- placement refusal under `force-guest` — package lacks signed `sandbox.grants.json`; unsandboxed grants ignored, no in-process fallback; ship signed grants + guest acceptance or change host policy deliberately.
- third-party package placement — ungranted packages run in-process by default with full API; signed grants opt into guest placement; `in-process` disables guest for all admitted modules. `rl module unsandboxed plan|grant|revoke` overrides guest placement for a granted package outside `force-guest`.
- `module.unsandboxed.confirm-required` — grant/revoke lacked `--yes`/`--plan-hash`, or API `ConsentGrant` lacked `Write`+`Execute`/plan match; re-run `plan`, pass exact `--plan-hash` + `--yes` or matching `ConsentGrant`.
- `module.unsandboxed.stale` — plan hash no longer matches identity/policy/grant; re-run `rl module unsandboxed plan <id>` and re-confirm. `module.unsandboxed.force-guest` — `force-guest` ignores unsandboxed grants and fails closed; change host policy deliberately.
- `module.unsandboxed.store-invalid` / `package-invalid` / `refused` / `already-granted` / `no-grant` / `reload-failed` — malformed grant store (fails closed), invalid package/identity/role, ineligible/already granted, missing grant, or daemon reload failure (new grant rolls back; revocation durable); re-plan/fix condition, never hand-edit grant store.
- `guest.legacy-extension-point` — guest declared legacy CLR generic extension point; use `ExtensionPointContractDeclaration` + `ExtensionContractContribution` / `IExtensionContractRuntime`.
- Host share apply consent refusal — process effect outside declared source prefixes/launchables; guest apply derives one-shot consent from declared sources only, preview gets none.
- HTTP credential grant refused — `usage: http` missing/ambiguous/overlapping binding, undeclared/non-secret-looking `setting`, invalid `header`/`prefix`, unknown origin or guest-supplied conflicting header (`host.grant-denied`/`host.invalid-request`); fix grant/manifest setting + supply `RL_*`/`RELIB_*`; inject only for granted origins, never pass secret via guest code.
- `usage: launch`/`usage: tool` grant refused — declared secret-looking host setting missing/invalid, placeholder invalid/repeated, unknown origin or host injection unavailable; declare setting + distinct bounded placeholder, supply `RL_*`/`RELIB_*` (or optional), use `IAccountLaunchWorkflow` for account secrets; values stay host-side.
- Account launch denied/failed (`host.grant-denied`/`host.invalid-request`/`host.operation-failed`) — missing manifest `capabilities`, unselected/unauthorized account, unsupported provider capability, invalid/duplicate placeholder, missing/unmapped material or provider failure; declare capability, select/authorize account, map each secret to distinct placeholder, use `IAccountLaunchWorkflow`; direct guest broker calls refused.

`sandbox.grants.json` is a signed capability declaration for guest execution, not module-selected mode or authority; `modules.placement` (`RL_MODULE_PLACEMENT`) selects `official-guest` (default: granted -> guest when available; ungranted/guest-unavailable -> in-process), `official-in-process`, `in-process` (guest sandbox disabled for every admitted module) or `force-guest` (signed grants + guest runtime required, no fallback). Manifest `execution: in-process` is never a placement bypass. Ungranted third-party packages run in-process with full API; signed grants opt into guest placement. Unsandboxed grants are dangerous (full launcher-user rights; signature is admission control not sandbox), durable, profile-scoped, exact-identity bound, invalidated by update/identity change; backend/CLI/API/desktop UI. Supported guest contributions: game/status, doctor probes, content-sort, share, netplay, server-browser (including join), launch extensions, plugin attachments, vocabulary, fixed plugin exports; unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`.

## Conformance
`module.register-failed` `Configure` threw; `plugin.configure-failed` plugin `Configure` threw; `module.group-empty`; `module.group-duplicate`; `plugin.duplicate`; `game.duplicate`; `account-provider.duplicate`; `share-game.duplicate`; `daemon-kind.duplicate`; `account-provider.id-empty`; `share-game.id-empty`; `game.no-presence` game kind without `AddGame`; `command.attribute-missing`; `command.id-empty`; `command.id-duplicate`; `command.payload-type-invalid` (generic/abstract/interface/by-ref-like/void); `command.root-undeclared` route root not in declared group.

## Launch
`launch.consent`/missing `--allow-launch` consent gate held (preview only); `launch.detach-hooks` launch with post-exit hooks cannot detach; `launch.failed` process failed to start/exited non-zero; `launch.no-target`/ambiguous target subject not addressable or multiple; `launch.detach` session failure durable session not recorded. Declined launch exits 0 (requested preview state in place); failed apply/game process failure exits 1.

## Content
`content.no-game` unknown id; `content.no-instance` instance not published target; `content.ambiguous` multiple profiles; `content.invalid-package` malformed package/selection; `content.unresolvable` dep/version unsatisfied; `content.consent-required` `Confirmed` false; `content.download-not-allowed` download without `AllowDownload`; `content.no-apply` no `IContentApply`; `content.no-edit` no `IContentEdit`; `content.edit-unsupported` method not in edit view; `content.install.*` — unsupported-format, path-escape, duplicate-target, file-vs-folder, choice-required, empty, consent-required, plan-mismatch, source-missing.

## Content updates
`updates.unavailable` no source; `updates.ambiguous-game`; `updates.not-owned` store owns updates; `updates.no-instance`; `updates.invalid-policy` bad mode/window; `updates.window-closed` outside allowed local window; `updates.confirmation` apply without confirmation; `updates.check-failed`/`updates.apply-failed` source/mutation failure; `updates.not-due` nothing to do under policy.

## Game install updates / verify / versions
`game-update.unavailable` no source; `.ambiguous-game`; `.no-instance`; `.confirmation` apply without confirmation; `.download-not-allowed`; `.not-owned` external launcher owns transport; `.game-running` client running; `.check-failed`/`.apply-failed`; `.repair-required` verify found files needing repair; `.versions-unavailable`; `.version-unsupported`; `.invalid-policy`/`.verify-failed`. `GameUpdateCheck.ExternalCommand` names exact store command when store owns update; `IGameUpdateGate.PrepareLaunchAsync` blocks only mandatory available update, adapter failure is warning.

## Saves
`save.no-set`; `save.no-snapshot`; `save.incomplete` declared root/blob missing; `save.confirmation` restore/delete without `--yes`; `save.target-outside` escapes declared root; `save.invalid-set` relative root/duplicate id/no roots.

## Targets
`target.no-game`; `target.no-target`; `target.no-switch` no `IGameTargetSwitch`; `target.ambiguous`; `target.select-failed`; `target.confirmation` `use` without `--yes`; `target.no-lifecycle` no create/delete; `target.no-create`/`target.no-delete` policy forbids; `target.create-failed`/`delete-failed`; `target.no-checkpoint`/`checkpoint-failed`/`checkpoint-missing`.

## Sharing
`share.profile-not-found`; `share.game-unsupported` no `IShareGame`; `share.invalid-profile`; `share.sources-not-allowed` source prefix not granted; `share.write-not-allowed`; `share.local-changes`; `share.feed-older`/`revision-conflict`; `share.feed-unreachable`/`no-feed`; `share.apply-failed`/`plan-changed`; `share.rollback-unavailable`; `share.auto-apply-unsupported`; `share.checkpoint-required`/`checkpoint-failed`; `share.feed-identity-changed`.

## Accounts
`account.provider-unavailable` provider not installed; `account.interactive-required` login needs prompt channel; `account.timeout`; `identity-mismatch` refresh returned different profile; capability mismatch; `account.required` needs selected account; OAuth/HTTP failure retains provider status/error description.

## Diagnostics and captures
`diagnostics.unavailable`/`ambiguous-game`/`no-instance`; `diagnostics.no-source`/`invalid-request`/`invalid-report`; `diagnostics.source-unreadable`; `captures.unavailable`/`no-source`/`invalid-source`; `captures.invalid-request`/`no-capture`/`share-failed`/`open-failed`.

## Recipes and packs
`pack-feed.signature-invalid`; `pack-feed.digest-mismatch`; `pack-feed.revoked`; `pack-feed.admission-unavailable` no host admission for external pack; `recipe.*` pack missing/unsupported/effects disabled/loader failure; inspect `rl recipe status`.

## Platform commands and reporting
`command.failed` generic failure; `UsageError` envelope status unknown/bare group or bad args (exit 2); `RecoveryRequired` interrupted operation needs recovery; `module.registry.*` registry verify/resolve/download failure. Reporting a missing code: add observed code, command, module version and expected action to author guide or friction log; a code without fixing action is itself a defect.
