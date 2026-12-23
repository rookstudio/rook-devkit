---
name: rook-troubleshooting
description: Diagnose a Rook module that will not load, a command that is missing, a game absent from rl status, a refused launch/install/content/account operation, or a red gate. Turns symptoms into one reproducible check and a fix.
---

# Troubleshooting Rook

Work outside in. A contract mismatch looks like a command bug; missing registration looks like a CLI bug; stubbed capability looks like a game bug. Establish the layer before editing.

## 0. Non-negotiable first checks
```bash
./tools/rook doctor
rl --version
rl module list --health
rl module audit
rl doctor
```
Record host line (`module contract N`, `contracts N.N.N`), module root (`RL_MODULES` or default), module verification evidence (`unsigned`, `digest-only`, `signed`), whether loaded and each plugin state. For quiet output use clean root (`clean=$(mktemp -d); RL_MODULES="$clean" rl status`); loader refuses old ABI before snapshotting (this is not a hang escape).

## 1. Triage tree

### Launcher does not start or command hangs
1. Contract skew: installed modules from another host line; `doctor` reports, loader names `MODULE_ABI_MISMATCH`; use clean `RL_MODULES`. True hang after ABI refusal is a different fault.
2. Broken profile/state: `--root <temp>` starts clean profile; if works, product state is issue (back up, do not delete yet).
3. Daemon: `rl daemon status`; stale socket/token under `${XDG_RUNTIME_DIR}/rook` is runtime state, can regenerate by stopping daemon. Never delete user product DB to fix module; copy/back up first.

### Module not listed
Directory under module root with `module.json`? `rl module list` reads manifest; `--health` loads. Manifest error names module. `RL_MODULES` replaces user root (bundled root not added); check right root. Duplicate id: first stays, later refused. Missing required `after` dependency: module and dependents skipped. `module.abi-mismatch`: rebuild against host contract major.

### Module listed but not loaded
`rl module list --health` names plugin/activation failure; `rl module audit` checks manifest/digest/signature/revocation without executing code. `Configure` threw -> diagnostic names module (`module.register-failed`); malformed contribution degrades that module, not CLI. Dynamic command source root not in `Groups` throws during config. `ModuleOptions.Setting("X")` throws if `X` not in manifest `settings`. File write in `Configure` can fail on read-only root; move to activation/command.

### Module refused by placement or guest execution fails
`sandbox.unavailable`: guest dispatch on Linux needs qualified host with helper/profile controls; never falls back in-process. Placement is host policy; grants/placement/unsupported guest families/persistent setup roots are canonical in [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md). `sandbox.grants.json` is signed capability declaration, not mode/authority; `sandbox.grant-consent-required`/`grant-denied` means per-profile approval missing/declined — use consent path, do not disable placement. Official packages without grants are transitional in-process only and refused under `force-guest`; new/migrated official games need signed grants + guest acceptance. While porting third-party modules, set `modules.placement=in-process` deliberately (all admitted modules in-process) rather than disabling checks. Guest-migrated: Sunrise, SS14, HoYo family, RimWorld, Terraria, Minecraft, Hytale, DRG; refusal is not a bug to bypass. Hytale `accounts.hytale`/SS14 `accounts.ss14` and DRG `drg-codec` are host-trusted components inside single game packages (`components.json`), skipped under `force-guest`; `drg-mint` independent via `drg/integration@2`. DRG guest reaches declared mod.io origins and explicit roots; undeclared local sources/third-party URLs fail closed.
Dangerous opt-in `rl module unsandboxed plan|grant|revoke` (`IModulesApi.*ModuleUnsandboxed*`) requires reviewed plan hash + explicit confirmation (`ConsentGrant` with `Write`+`Execute`), profile-scoped, exact identity, invalidated by update/identity change, audited tombstone, fails closed on malformed store, no guest-failure fallback, ignored by `force-guest`. Stale plan `module.unsandboxed.stale`; missing confirm `module.unsandboxed.confirm-required`; force-guest `module.unsandboxed.force-guest`. Unsandboxed in-process has full launcher-user rights; signature is admission control, not sandbox. Never suggest unsandboxed grant to bypass guest failure; use deliberate `modules.placement=in-process` or keep module ungranted (in-process default).
Guest contributions supported: game/status, doctor probes, content-sort, share, netplay, server-browser (including join), launch extensions, plugin attachments, vocabulary, fixed plugin exports; unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads/documents use host-owned chunked blob staging under 48 KiB/64 KiB envelopes; guest share apply gets host-derived one-shot dispatch consent only for declared source prefixes/launchables. Relative selected-file CLI params resolve against host cwd; daemon-originated relative invocations uncovered. Legacy CLR extension points in-process only (`guest.legacy-extension-point`); ContractGen v2 supports optional `extensionPoints` typed adapters while generic lane carries bounded opaque strict JSON.
HTTP credential grants: `usage: http` requires `header` + secret-looking manifest `setting` (optional printable-ASCII `prefix`). Missing required values, non-secret-looking/undeclared settings, invalid header/prefix, unknown origin or overlapping same-header bindings fail closed at guest session creation; request-time missing/ambiguous -> `host.grant-denied`; guest-supplied matching header refused before HTTP call. Secret injected per request/redirect hop only for granted origins, never in guest config/request/reply/logs. `usage: launch`/`tool` bind declared secret-looking settings to distinct bounded placeholders; launch injects `LaunchSecretMaterial` through approved workflows (merged with account material), tool substitutes/censors at `process-session.start` with post-substitution validation; `launchable.process-start` injects none. Fix declaration or supply `RL_*`/`RELIB_*`; never expect guest code to read token.
Account launch material: use `IAccountLaunchWorkflow` with bounded `AccountLaunchMaterialRequest` (account id, capability, parameters, distinct material→placeholder map). Failures: capability not in manifest `capabilities`/unsupported by provider (`host.grant-denied`), account not selected/authorized (`host.grant-denied`), invalid request/duplicate placeholder (`host.invalid-request`), missing/unmapped material or provider failure (`host.operation-failed`, provider message redacted), missing one-shot `AllowLaunch` consent (`host.grant-denied`). Direct guest `IAccountSessionBroker` material/token calls still fail.

### Command missing from help
Compare `[Command]` classes with `host.Commands` in test; conformance checks roots, not `AddCommand` registration. Command root must be a `ModuleCommandGroup.Name`. `Visibility.Hidden` omitted from normal help but routable by name. Platform path can shadow module path; check `rl commands --json` for admitted catalog.

### Game absent from `rl status`
`kind: "game"` must call `AddGame`; conformance reports `game.no-presence`. Schema 5 `contributes.games` must match `AddGame` exactly. Dynamic provider queried at read time; throwing provider skipped; check its logs/test. `InspectAsync` throw becomes unavailable row, not crash; read summary. Registry dedupes by display name; store card may win over module card. `rl overview` shares projection; both empty means no contribution or load failure, not CLI bug.

### Status wrong or stale
`InspectAsync` reads local durable state only (cache fine, network probe not). Selected target/instance id published in `Targets`? Missing install should be `not-installed`/`unavailable`, not `installed`. `InstallEvidence` names local evidence; accepted request is not installed. Library keeps stale snapshot for missing id 7 days, marked `Stale`, not silently removed.

### Install or launch refused
Read typed code in `--json` (`data.error.code`) and `Next`. Missing consent: `--yes`, `--allow-network`, `--allow-write`, `--allow-launch`, `--allow-download`, `--allow-sources`. `launch.detach-hooks`: launch with post-exit hooks cannot detach; omit `--detach`. Mandatory client update is only pre-launch block; content warning is not. Target declaring `Backup` checkpoints before destructive apply; failed checkpoint refuses. Store-owned game must not start its own process; use store handoff.

### Content/apply failed
`content.consent-required` -> `Confirmed` false (platform passes `--yes`). `content.download-not-allowed` -> pass `--allow-download`. `content.unresolvable` -> closure cannot satisfy; inspect source/version. `content.edit-unsupported` -> profile `Edit` view does not declare action. Failed apply leaves checkpoint/restore path; do not retry blindly over partial tree. Stale plan -> re-plan; never apply different closure silently.

### Account failure
`account.provider-unavailable` -> install provider module. `account.interactive-required` -> online login needs prompt channel; run interactively or use offline. `identity-mismatch` -> refresh returned different profile, account refused. Capability mismatch -> provider does not advertise requested capability. Token in output = leak; stop and fix seam before retrying.

### Gate red
Read first failure, not summary; `gate.sh` is authority. Baselines/skips regenerate, never hand-edit. Contract lock: update baseline deliberately and record reason; never edit lock alone. Workspace `verify.sh` covers state/locks/friction/consumers; scoped `--repo` is not workspace green. Red gate after green narrow test usually means another project/consumer broke; build owning repo gate, not single project.

### Devkit wrapper fails
`tools/rook audit`, `dev`, `registry add/remove/verify` delegate to optional native `dev`; if absent exit with install path: `rl module registry install dev` or build/install `rook-modules` dev package; set `RL_PROFILE` if isolated. Wrapper is thin adapter: read native checks/hard/warnings or `--json` envelope; no devkit policy to debug/disable.

## 2. Error code families

| Prefix | Owner | Examples |
|---|---|---|
| `module.*`, `MODULE_ABI_MISMATCH` | loader | `module.abi-mismatch`, unknown field, missing dependency |
| `game.no-presence` | conformance/loader | game kind without `AddGame` |
| `command.*` | conformance | missing attribute, empty id, duplicate, undeclared root |
| `content.*` | content | consent, download, unresolvable, no-apply, edit-unsupported |
| `game-update.*` | client update | confirmation, download, not-owned, version-unsupported |
| `save.*` | saves | no-set, no-snapshot, incomplete, confirmation, target-outside |
| `target.*` | targets | no-game, no-target, no-switch, ambiguous, checkpoint |
| `share.*` | sharing | sources-not-allowed, write-not-allowed, local-changes, checkpoint-required |
| `account.*` | accounts | provider-unavailable, interactive-required, timeout, identity-mismatch |
| `launch.*` | launch | consent, detach-hooks, failure |
| `captures.*`, `diagnostics.*` | captures/diagnostics | no-source, invalid-request, source-unreadable |

Full list/causes: [`references/error-codes.md`](references/error-codes.md).

## 3. Reproduce narrowly
1. Copy exact command/environment. 2. Add `--json --no-color`, read `data.error.code`/`next`. 3. Reduce to one module with `RL_MODULES` pointing at root containing only it. 4. Reproduce in test with `ModuleTestHost`/module fixture. 5. Only then edit code. Do not change several variables at once; if narrow test passes, failure is composition, environment or another module.

## 4. When it is a platform defect
Capture command, output, host version, module version, contract; append local `ROOK-FRICTION.md` entry with missing/awkward seam and workaround (`./tools/rook friction add "..." --area ... --observed "..." --seam "..."`); add friction entry if affects module authors; maintainer turns local entry into `rook/workspace/friction/ledger/` with symptom/cause/resolution/guard; no silent fallback or wider retry.

## References
[`references/error-codes.md`](references/error-codes.md); `rook/docs/known-gaps.md` (deliberate omissions); `rook/workspace/friction/INDEX.md` (prior failure modes/guards).
