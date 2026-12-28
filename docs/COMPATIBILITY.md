Status: current · Owner: rook-devkit · Read next: [PLATFORM-MAP.md](PLATFORM-MAP.md), [ONBOARDING.md](ONBOARDING.md)

# Compatibility

The launcher owns manifest reader, loader, trust audit and authoring gates; the devkit follows that line and keeps no separate schema.

| Selector | Supported value |
|---|---|
| Launcher | Current Rook release, or contract-5 source build for platform work |
| Host contract | `5` (`ModuleContract.Version`) |
| Manifest schema | `5` exactly; schema 1-4 refused |
| Package format | `2` exactly |
| `minHostApi` | `5` in scaffolds; host accepts 1-5 |
| SDK package | `Re.Module.Contracts` / `Re.Module.Sdk` at launcher package version; release carries `sdk-feed/` |
| Signing | ECDSA P-256, canonical descriptor signature version 6 only |

Entry assembly must reference `Re.Module.Contracts` major 5; PE reference is authoritative, `minHostApi` is not negotiation.

Native desktop views must be built against the target launcher's `Rook.Desktop.Sdk` and
`Respect.Avalonia.UI` together. Rebuild views using enum-based icons for hosts with value-type
`GlyphKind` icons. Data-only `SurfaceGlyph` declarations do not require a native view.

## Authoring commands

| Command | Proves / does |
|---|---|
| `rl module new <Name> --template game\|extension` | Writes project, schema 5 manifest (format 2, `in-process`, `minHostApi` 5), tests, `AGENTS.md`, README; no `sandbox.grants.json` by default (in-process, full API). Game owns one catalog card; extension none. Never overwrites target. |
| `rl module check <project> --tests --load` | Manifest, build/tests, entry/dependency ABI; `--load` adds structural entry metadata check without loading assembly/running code. |
| `rl module pack <project> [--key PEM]` | Publishes, strips host-owned binaries, writes `provenance.json`, signs canonical v6 descriptor when keyed, verifies staged package, writes deterministic archive (signature randomized). |
| `rl module verify <package> [--load]` | Manifest, digest, signature, trust policy, dependencies, optional structural entry check; never loads/executes package code. |
| `rl module install <package>` | Stages, validates data-only, commits to user module root; next startup places by host policy. |
| `tools/rook check` / `package` | Thin wrappers over `rl module check` / `rl module pack`; no extra logic. |
| `tools/rook dev` | Thin wrapper over `rl dev run`: native module packs, stages in isolated root, runs nested `rl`. |
| `tools/rook audit` | Thin wrapper over `rl dev audit`; prints native checks/hard/warnings and preserves exit status. |
| `tools/rook verify` | Thin wrapper over `rl dev verify`; `--tests`/`--trust-mode` use `rl module verify`; sets no trust env. |
| `tools/rook registry add/remove/verify` | Thin wrappers over `rl dev registry add\|remove\|check`; no tar reader/JSON writer/policy. |
| `tools/rook registry build` | Runs `rl dev registry check`, then official `rook-registry` builder. |

## Optional native `dev` module

Not bundled; `rl dev` and wrappers need it: `rl module registry install dev`, or from `rook-modules` checkout `rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev` then `rl module install /tmp/rook-dev/dev-*.tar.gz`. Set `RL_PROFILE` for isolated profile. Wrappers probe `rl dev --help` and fail with this path; no fallback policy/writer/stager. `check`/`package` work without it; `verify --tests` uses `rl module verify`.

## Clean module root

`RL_MODULES` replaces the user root and suppresses bundled modules; loader scans immediate subdirectories, so point at parent of framework output: `clean=$(mktemp -d); RL_MODULES="$clean" rl status` or `RL_MODULES="$PWD/bin/Debug" rl <group> hello world`. Use a clean root for smoke tests; mixed root must not back a green claim.

## Admission: three gates

1. **PE reference.** Entry assembly metadata must reference `Re.Module.Contracts` major `5`; mismatch/missing refuses with `MODULE_ABI_MISMATCH` before load. Every dependency DLL with contract reference is checked.
2. **Assembly stamp.** `[assembly: LauncherModuleContract(ModuleContract.Version)]` must equal `5`.
3. **Manifest.** Exact schema `5`, package format `2`, signature version `6` when signed; `minHostApi` 1..5; unknown fields rejected; `execution` only `in-process` (or absent/empty), `isolated` refused. `execution` is a declaration, not a placement selector.

## One game model and host placement

Every game module — official and third-party — uses the same authoring and `IModuleConfiguration` API: declarative commands/descriptors plus typed host-owned capabilities. Ungranted third-party modules run in-process by default with full API; signed `sandbox.grants.json` opts into guest placement/acceptance. Official status changes admission, trust and placement only, never module API. In-process execution is a placement adapter, not a second model. Privileged effects (launch/process, content deploy, accounts/session material, HTTP, selected files) stay host-owned in both placements.

Placement is host policy `modules.placement` (`RL_MODULE_PLACEMENT`):

| Value | Behavior |
|---|---|
| `official-guest` (default) | Granted modules run in guest when runtime available; ungranted and guest-unavailable run in-process. A valid per-module unsandboxed grant overrides guest placement for that identity. |
| `official-in-process` | Official modules run trusted in-process even with grants; third-party keep grant/no-grant ladder. |
| `in-process` | Compatibility escape hatch: guest sandbox disabled for every admitted module; grants ignored for placement; host-trusted components allowed. |
| `force-guest` | Strict: all official/third-party modules need signed grants and guest; missing grants/runtime and unsandboxed grants refused with no in-process fallback. |

Registry packages follow the same ladder. Protected release members stay in-process and are not grant-eligible. Guest placement qualifies on Linux x86-64 only; guest dispatch failure never falls back in-process (`sandbox.unavailable` on missing controls). Policy is host-owned; changes apply at startup/next generation, never per invocation.

Per-module unsandboxed opt-in (backend/CLI/API/desktop UI): `rl module unsandboxed plan <id>`, `grant <id> --plan-hash <hash> --yes`, `revoke <id> --yes`, `IModulesApi.Plan/Grant/RevokeModuleUnsandboxed*`. Grant durable in profile store, bound to exact id/version/descriptor digest/tree/package digest/verifier/signer/platform/profile, invalidated by update/identity change, requires reviewed plan hash + explicit confirmation (`ConsentGrant` with `Write`+`Execute`), leaves audited revocation tombstone, fails closed on malformed store, no guest-failure fallback, ignored by `force-guest`. `module list/show/audit` show grant state/warnings. Unsandboxed in-process module has full launcher-user rights; signature is admission control, not sandbox.

Packages are accepted with or without `sandbox.grants.json` (capability declaration for guest execution, not mode switch/authority grant). Official packages without grants are transitional in-process only, not `force-guest` eligible. New/migrated official games must ship signed grants and pass guest acceptance; CI covers both placements. Guest-migrated: Sunrise, SS14, HoYo family (Genshin, Honkai, HSR, ZZZ), RimWorld, Terraria, Minecraft, Hytale, DRG. Hytale `accounts.hytale`, SS14 `accounts.ss14` and DRG `drg-codec` are host-trusted components inside single `hytale`/`ss14`/`drg` packages (`components.json`), not guest contributions; skipped under `force-guest` (DRG pak ops fail closed there while main guest module loads). `drg-mint` is independent optional package via `drg/integration@2`.

Supported guest contributions: game/status providers, doctor probes, content-sort, share, netplay, server-browser (including join), launch extensions, plugin attachments, vocabulary, fixed plugin exports. Unsupported: `accountProvider`, `storeIntegration`, `daemonHandler`. Large share payloads/documents use host-owned chunked blob staging under 48 KiB inner request / 64 KiB host-call envelopes; guest share apply gets host-derived one-shot dispatch consent only for declared source prefixes/launchables needed by approved apply; preview gets no process consent. Contract extension points use bounded-JSON lane (`IExtensionContractRuntime`); legacy CLR points are in-process only, rejected in guests with `guest.legacy-extension-point`. ContractGen schema v2 accepts optional `extensionPoints` declarations and generates typed provider/client adapters with payload validation for named operations.

## Guest seams

- Launch `Arguments` (bounded, <=256 args, <=4096 chars each, no control chars) through `LaunchWorkflow`.
- `IExternalHandoff` for declared `store-app`/`external-uri` launchables with one-shot per-dispatch process consent; URI refuses arguments and blocks local/file/network schemes; store-app executable absolute/allowlisted, regular, outside guest-writable roots, inside granted read root.
- `ISelectedFileAccess` for one exact user-selected regular file (2 GiB bound, no links/special files): `StageInputAsync`, `ExportOutputAsync`; consent from `ParamControl.File`/`Directory` and output `ParamEffect.Write`/`Delete`; CLI resolves relative paths against host cwd, daemon-originated relative invocations uncovered; directory staging remains `IImportStaging`.
- `IAccountLaunchWorkflow` (`Re.Application.Launching`): bounded account id/capability/parameters and distinct material-name→placeholder map; requires selected/authorized account, manifest `capabilities` declaration, launch dispatch consent for `AllowLaunch`; host acquires material, injects `LaunchSecretMaterial` placeholders at process boundary, returns only explicitly `Secret: false` visible facts, disposes lease after every outcome. Direct guest `IAccountSessionBroker` material/token calls refused.
- `credentials[]` grants: `usage: "http"` requires `header` + secret-looking manifest `setting` (optional printable-ASCII `prefix`); host resolves `RL_*`/`RELIB_*`, injects per request/redirect hop only for matching granted origins, refuses guest same-name header, never exposes value; missing required/invalid/overlap fail closed; `optional: true` skips missing. `usage: "launch"`/`"tool"` require secret-looking declared `setting` + distinct bounded `placeholder` and known origins; launch injects `LaunchSecretMaterial` via approved launch workflows (merged with account material); tool substitutes/censors at `process-session.start` with post-substitution validation; `launchable.process-start` injects none. Secret-looking settings withheld from guest bootstrap.
- Persistent setup roots need explicit settings: RimWorld `RL_RIMWORLD_DIR`, `RL_RIMWORLD_CONFIG`; Terraria `RL_TERRARIA_DATA`; Minecraft `RL_PRISM_INSTANCES`; Hytale `RL_HYTALE_ROOT`, `RL_HYTALE_GAME_DIR`, `RL_HYTALE_USER_DATA`; HoYo `RL_GENSHIN_DIR`, `RL_HONKAI_DIR`, `RL_HSR_DIR`, `RL_ZZZ_DIR`, `RL_HOYOPLAY_DIR`; DRG `RL_DRG_DIR`; Steam handoff `RELIB_STEAM_ROOT`/`RL_STEAM_ROOT`.

## Manifest schema 5

Only schema 5 accepted; schema 1-4 refused without shim. Fields: identity (`schemaVersion`, `id`, `assembly`, `entry`), `packageFormat: 2`, `kind` (`game`/`extension`), `distribution` (`bundled`/`registry`), `execution`, `version`, `minHostApi`, typed `requires` (`{id, range?, optional?}`; `after`/`afterOptional` normalized), `settings` allowlist, descriptive `capabilities` (lowercase `domain:name`), `platforms`, advisory `permissions`, declarative `contributes` (`games[]`, `commandRoots[]`), signature fields (`sha256`, `signature`, `signatureAlgorithm`, `signatureVersion: 6`, `files[{path, sha256, bytes}]` listing every regular file except `module.json`). Unknown fields rejected. Limits/validation: [`../skills/rook-packaging-registry/references/manifest-schema.md`](../skills/rook-packaging-registry/references/manifest-schema.md).

Minimal game manifest:
```json
{
  "schemaVersion": 5, "packageFormat": 2, "kind": "game", "distribution": "registry",
  "execution": "in-process", "id": "acme", "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll", "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 5, "requires": [], "afterOptional": ["accounts"], "permissions": [],
  "settings": ["RELIB_ACME_ROOT"], "capabilities": ["acme:instances", "acme:launch"],
  "contributes": { "games": [{ "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }] }
}
```
Every `contributes.games.id` must be returned by `AddGame`; `kind: "game"` without `AddGame` refused (`game.no-presence` by conformance).

## Trust and signatures

- **`permissive` (default):** unsigned loads; declared digest/signature still verified, fails closed on tamper.
- **`pinned`:** requires digest and signature version 6 from anchored key; versions 1-5 refused.

Signature v6 signs domain-separated canonical JSON (`rook.module.descriptor.v6\n`): publisher, identity, entry digest, `minHostApi`, package format 2, schema 5 declarations, normalized dependencies, platforms, targets, schema references, routes, exports/imports/scopes/limits, every listed file path/bytes/SHA-256. Manifest `sha256` equals entry file digest. Fields/rules: [`../skills/rook-packaging-registry/references/signing.md`](../skills/rook-packaging-registry/references/signing.md). Verify: `rl module verify package.tar.gz --trust-key publisher-public.pem --trust-mode pinned`.

## Doctor signals

`./tools/rook doctor` checks launcher, optional source checkout, .NET SDK, Python helpers and user module root: contract-5 `rl` -> `PASS`; another contract line -> `WARN` with install fix (non-5 with no built source fails `contract-5 launcher`); no source checkout -> `INFO`; no `HOME`/`RL_MODULES` -> `INFO`, no crash; source package not on nuget.org -> `INFO` with release/local-feed path.
