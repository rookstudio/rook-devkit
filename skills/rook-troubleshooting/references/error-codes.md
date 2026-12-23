# Error code reference

Codes are stable machine tokens. Prefer the code over the prose. A `Next` command is the fixing
action; a code without one is a platform or module gap.

## Loader, manifest and trust

| Code / text | Meaning | Fix |
|---|---|---|
| `MODULE_ABI_MISMATCH` / `module.abi-mismatch` | The assembly references another `Re.Module.Contracts` major | Rebuild against the host's contract; no negotiation |
| `Module '<id>' speaks contract N; this host speaks 5` | The assembly stamp differs | Rebuild |
| unknown field | Manifest has a field the host does not know | Remove it; check the schema version |
| unknown kind/distribution/execution | Invalid token | Use `game`/`extension`, `bundled`/`registry`, `in-process` |
| manifest schema N | Schema is not exactly 5 | Rebuild/update the manifest; schema 1-4 are refused |
| package format N | Package format is not exactly 2 | Re-pack with the current launcher |
| signature version N | Signature version is not exactly 6 | Re-sign with the current launcher (`--v6`) and reinstall |
| missing dependency | A required `after`/`requires` id is absent | Install it or make the edge optional |
| dependency cycle | Ordering graph | Break the cycle |
| duplicate module id | Two manifests claim the id | Remove one; first stays |
| invalid capability | Grammar/duplicate | Lowercase `domain:name`, no duplicates |
| signature/digest failure | Tampered or wrong files | Re-sign after the last change |
| `revoked` | A signed revocation matches | Do not bypass; publish a new version |

## Sandbox and placement

| Code / text | Meaning | Fix |
|---|---|---|
| `sandbox.unavailable` | Guest dispatch/placement on Linux requires guest controls; missing control | Use a qualified Linux x86-64 host with guest controls; guest placement fails closed, no in-process fallback |
| `module.placement.force-guest-no-grants` / `module.placement.guest-unavailable` | Strict `force-guest` refuses ungranted packages or a host without a guest runtime; unsandboxed grants are ignored | Ship signed grants and guest acceptance, or change `modules.placement` deliberately (`in-process` disables the guest sandbox for every admitted module) |
| `sandbox.grant-consent-required` / `sandbox.grant-denied` | A grants-bearing guest lacks per-profile approval or approval was declined | Approve the declaration through the consent path; do not bypass placement |
| placement refusal under `force-guest` | An official or third-party package lacks signed `sandbox.grants.json`; unsandboxed grants are ignored and there is no in-process fallback | Ship signed grants and guest acceptance; change host policy deliberately, not per module |
| third-party package placement | Ungranted third-party packages run in-process by default with the full API; signed grants opt them into guest placement, and `in-process` disables the guest for every admitted module | Ship signed grants and prove guest acceptance for guest placement, or keep the package ungranted for in-process execution; explicit `rl module unsandboxed plan|grant|revoke` overrides guest placement for a granted package outside `force-guest` |
| `module.unsandboxed.confirm-required` | `rl module unsandboxed grant`/`revoke` lacked `--yes` or grant lacked `--plan-hash`; API `ConsentGrant` lacked required `Write`+`Execute` or plan match | Re-run `plan`, pass the exact `--plan-hash` and `--yes` (or matching API `ConsentGrant`) |
| `module.unsandboxed.stale` | The supplied plan hash no longer matches module identity/policy/grant state | Re-run `rl module unsandboxed plan <id>` and re-confirm |
| `module.unsandboxed.force-guest` | Placement policy is `force-guest`, which ignores every unsandboxed grant and fails closed | Change host policy deliberately; do not bypass guest placement |
| `module.unsandboxed.store-invalid` / `package-invalid` / `refused` / `already-granted` / `no-grant` / `reload-failed` | Malformed grant store (fails closed, refuses overwrite), invalid package/identity/role, ineligible or already granted module, missing grant, or daemon reload failure (a new grant rolls back; revocation stays durable) | Re-plan and fix the named condition; never hand-edit the grant store |
| `guest.legacy-extension-point` | Guest module declared a legacy CLR generic extension point | Use the generic contract extension-point lane (`ExtensionPointContractDeclaration` + `ExtensionContractContribution`) |
| Host share apply consent refusal | Share apply requested a process effect outside declared source prefixes or launchables | Fix the declaration/request; guest share apply derives one-shot host dispatch consent from declared sources only and preview never receives process consent |
| HTTP credential grant refused | `usage: http` missing/ambiguous/overlapping binding, undeclared/non-secret-looking `setting`, invalid `header`/`prefix`, unknown origin, or guest-supplied header conflicting with a host binding (`host.grant-denied`/`host.invalid-request`) | Fix the grant/manifest setting and supply the `RL_*`/`RELIB_*` deployment value; inject only for granted origins; never pass the secret through guest code |
| `usage: launch` / `usage: tool` credential grant refused | Declared secret-looking host setting missing/invalid, placeholder invalid/repeated, unknown origin, or host injection unavailable | Declare a secret-looking host setting and distinct bounded placeholder in the grant, supply the `RL_*`/`RELIB_*` deployment value (or mark optional), and use `IAccountLaunchWorkflow` for account-derived launch secrets; values stay host-side |
| Account launch denied/failed (`host.grant-denied` / `host.invalid-request` / `host.operation-failed`) | Missing manifest `capabilities` declaration, unselected/unauthorized account, unsupported provider capability, invalid/duplicate placeholder, missing/unmapped material or provider failure | Declare the capability in `module.json`, select/authorize the account, map each secret material name to a distinct placeholder, and use `IAccountLaunchWorkflow`; direct guest broker material/token calls stay refused |

`sandbox.grants.json` is a signed capability declaration for guest execution, not a module-selected
mode or authority grant; `modules.placement` (`RL_MODULE_PLACEMENT`) selects `official-guest`
(default: granted -> guest when available; ungranted and guest-unavailable -> in-process),
`official-in-process`, `in-process` (guest sandbox disabled for every admitted module) or
`force-guest` (signed grants and guest runtime required, no in-process fallback). Manifest
`execution: in-process` is never a placement bypass. Ungranted third-party packages run in-process
with the full API; signed grants opt them into guest placement. Per-module unsandboxed grants are
dangerous (full launcher-user rights; signature is admission control, not a sandbox), durable,
profile-scoped, bound to exact module identity, invalidated by any update/identity change, and
implemented in backend/CLI/API/desktop UI. Supported guest contributions: game/status, doctor probes,
content-sort, share, netplay,
server-browser (including join), launch extensions, plugin attachments, vocabulary and fixed
plugin exports; unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`.

## Conformance

| Code | Meaning |
|---|---|
| `module.register-failed` | `Configure` threw (diagnostic code name retained) |
| `plugin.configure-failed` | A plugin's `Configure` threw |
| `module.group-empty` | A group name is blank |
| `module.group-duplicate` | Group name repeated |
| `plugin.duplicate` | Same `PluginId` twice |
| `game.duplicate` | Same `IGameStatus.Id` twice |
| `account-provider.duplicate` | Same provider id twice |
| `share-game.duplicate` | Same share game id twice |
| `daemon-kind.duplicate` | Same daemon kind twice |
| `account-provider.id-empty` | Blank provider id |
| `share-game.id-empty` | Blank share game id |
| `game.no-presence` | `ModuleKind.Game` with no `AddGame` |
| `command.attribute-missing` | Registered type lacks `[Command]` |
| `command.id-empty` | Blank command id |
| `command.id-duplicate` | Same command id twice |
| `command.payload-type-invalid` | Typed payload is generic, abstract, interface, by-ref-like or `void` |
| `command.root-undeclared` | Route root not in a declared group |

## Launch

| Code | Meaning |
|---|---|
| `launch.consent` / missing `--allow-launch` | The consent gate held; preview only |
| `launch.detach-hooks` | A launch with post-exit hooks cannot detach |
| `launch.failed` | The process failed to start or exited non-zero |
| `launch.no-target` / ambiguous target | The subject is not addressable or more than one matches |
| `launch.detach` / session failure | The durable session could not be recorded |

A declined launch is exit 0 (the requested state, preview, is in place). A failed apply or a game
process failure is exit 1.

## Content

| Code | Meaning |
|---|---|
| `content.no-game` | Unknown game id |
| `content.no-instance` | Instance not published as a target |
| `content.ambiguous` | More than one profile matches |
| `content.invalid-package` | Malformed package/selection |
| `content.unresolvable` | Dependency/version cannot be satisfied |
| `content.consent-required` | `Confirmed` false |
| `content.download-not-allowed` | Download without `AllowDownload` |
| `content.no-apply` | Game does not implement `IContentApply` |
| `content.no-edit` | Game does not implement `IContentEdit` |
| `content.edit-unsupported` | Method not declared in the edit view |
| `content.install.*` | Installer: unsupported-format, path-escape, duplicate-target, file-vs-folder, choice-required, empty, consent-required, plan-mismatch, source-missing |

## Content updates

| Code | Meaning |
|---|---|
| `updates.unavailable` | Game has no update source |
| `updates.ambiguous-game` | More than one game matches |
| `updates.not-owned` | The store owns updates; no platform mutation |
| `updates.no-instance` | Unknown instance |
| `updates.invalid-policy` | Bad mode/window |
| `updates.window-closed` | Outside the allowed local window |
| `updates.confirmation` | Apply without confirmation |
| `updates.check-failed` / `updates.apply-failed` | Source or mutation failure |
| `updates.not-due` | Nothing to do under the policy |

## Game install updates / verify / versions

| Code | Meaning |
|---|---|
| `game-update.unavailable` | No update source |
| `game-update.ambiguous-game` | More than one game |
| `game-update.no-instance` | Unknown instance |
| `game-update.confirmation` | Apply without confirmation |
| `game-update.download-not-allowed` | Download without `AllowDownload` |
| `game-update.not-owned` | The external launcher owns the patch transport |
| `game-update.game-running` | The client is running |
| `game-update.check-failed` / `apply-failed` | Source or write failure |
| `game-update.repair-required` | Verify found files that need repair |
| `game-update.versions-unavailable` | The game cannot list versions |
| `game-update.version-unsupported` | Requested version cannot be installed |
| `game-update.invalid-policy` / `verify-failed` | Policy or verification failure |

`GameUpdateCheck.ExternalCommand` names the exact store command when the store owns the update.
`IGameUpdateGate.PrepareLaunchAsync` blocks only a mandatory available update; an adapter failure is
a warning.

## Saves

| Code | Meaning |
|---|---|
| `save.no-set` | No save set for the game/instance |
| `save.no-snapshot` | Snapshot does not exist |
| `save.incomplete` | A declared root/blob is missing |
| `save.confirmation` | Restore/delete without `--yes` |
| `save.target-outside` | Entry escapes a declared root |
| `save.invalid-set` | Malformed set (relative root, duplicate id, no roots) |

## Targets

| Code | Meaning |
|---|---|
| `target.no-game` | Unknown game |
| `target.no-target` | Unknown target |
| `target.no-switch` | Game does not implement `IGameTargetSwitch` |
| `target.ambiguous` | More than one target matches |
| `target.select-failed` | The switch refused/failed |
| `target.confirmation` | `use` without `--yes` |
| `target.no-lifecycle` | Game does not implement create/delete |
| `target.no-create` / `target.no-delete` | Policy forbids it |
| `target.create-failed` / `delete-failed` | Mutation failure |
| `target.no-checkpoint` / `checkpoint-failed` / `checkpoint-missing` | Checkpoint required or failed |

## Sharing

| Code | Meaning |
|---|---|
| `share.profile-not-found` | Unknown profile/code |
| `share.game-unsupported` | No `IShareGame` for the game |
| `share.invalid-profile` | Bad document |
| `share.sources-not-allowed` | A source prefix was not granted |
| `share.write-not-allowed` | Write grant missing |
| `share.local-changes` | Local edits conflict with the update |
| `share.feed-older` / `revision-conflict` | Revision ordering conflict |
| `share.feed-unreachable` / `no-feed` | Feed read failure |
| `share.apply-failed` / `plan-changed` | Apply failed or the plan moved |
| `share.rollback-unavailable` | No rollback point |
| `share.auto-apply-unsupported` | Game cannot auto-apply |
| `share.checkpoint-required` / `checkpoint-failed` | Destructive target not checkpointed |
| `share.feed-identity-changed` | Feed id/game/target changed |

## Accounts

| Code | Meaning |
|---|---|
| `account.provider-unavailable` | Provider module not installed |
| `account.interactive-required` | Online login needs a prompt channel |
| `account.timeout` | Provider timed out |
| `identity-mismatch` | Refresh returned a different profile |
| capability mismatch | Provider does not advertise the requested capability |
| `account.required` | Game needs a selected account |
| OAuth/HTTP failure | Retains provider status and error description |

## Diagnostics and captures

| Code | Meaning |
|---|---|
| `diagnostics.unavailable` / `ambiguous-game` / `no-instance` | Capability or target missing |
| `diagnostics.no-source` / `invalid-request` / `invalid-report` | Bad declaration/request/report |
| `diagnostics.source-unreadable` | A declared source cannot be read |
| `captures.unavailable` / `no-source` / `invalid-source` | Capability/source missing or malformed |
| `captures.invalid-request` / `no-capture` / `share-failed` / `open-failed` | Request or file action failed |

## Recipes and packs

| Code family | Meaning |
|---|---|
| `pack-feed.signature-invalid` | Feed index signature failed |
| `pack-feed.digest-mismatch` | A pack does not match the index |
| `pack-feed.revoked` | A pack is revoked |
| `pack-feed.admission-unavailable` | No host admission for an external pack |
| `recipe.*` | Pack missing/unsupported/effects disabled/loader failure; inspect `rl recipe status` |

## Platform commands

| Code | Meaning |
|---|---|
| `command.failed` | Generic command failure |
| `UsageError` (envelope status) | Unknown/bare group or bad arguments; exit 2 |
| `RecoveryRequired` (operation status) | An interrupted operation needs recovery |
| `module.registry.*` | Registry verify/resolve/download failure; read the diagnostic |

## Reporting a missing code

Add the observed code, the command, the module version and the expected action to
the module author guide or friction log. A code that cannot name the fixing action is itself a defect.
