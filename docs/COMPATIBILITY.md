# Compatibility

Status: current · Owner: rook-devkit · Read next: [PLATFORM-MAP.md](PLATFORM-MAP.md), [ONBOARDING.md](ONBOARDING.md)

Rook modules target the public launcher line. The launcher owns the manifest reader, module loader,
trust audit and authoring gates; the devkit follows that line rather than maintaining a separate
schema.

| Selector | Supported value |
|---|---|
| **Launcher** | The current Rook release, or a contract-5 source build for platform work |
| **Host contract** | `5` (`ModuleContract.Version`) |
| **Manifest schema** | `5` exactly; schema 1-4 are refused |
| **Package format** | `2` exactly |
| **`minHostApi`** | `5` in generated scaffolds; the host accepts 1-5 |
| **SDK package** | `Re.Module.Contracts` / `Re.Module.Sdk` at the launcher's package version; a release carries `sdk-feed/` |
| **Signing** | ECDSA P-256, canonical descriptor signature version 6 only |

The launcher refuses a module whose entry assembly does not reference `Re.Module.Contracts` major
5, even if the manifest claims otherwise. The PE reference is authoritative; `minHostApi` is not a
negotiation.

## Authoring commands

| Command | What it proves |
|---|---|
| `rl module new <Name> --template game\|extension` | Writes a project, schema 5 manifest (package format 2, `in-process`, `minHostApi` 5), generated tests, `AGENTS.md` and README. It ships without `sandbox.grants.json` by default, so the module starts in-process with the full API; add signed grants only for guest placement. A game owns one catalog card; an extension owns none. It never overwrites a target. |
| `rl module check <project> --tests --load` | Reads the manifest, builds/tests, checks entry and dependency ABI, and with `--load` performs the structural entry metadata check without loading the assembly or executing module code. |
| `rl module pack <project> [--key PEM]` | Publishes, strips host-owned binaries, writes `provenance.json`, signs the canonical version-6 descriptor when requested, and writes an archive with stable ordering and timestamps (the signature itself is randomized). |
| `rl module verify <package> [--load]` | Manifest, digest, signature, trust policy, dependencies and entry metadata; `--load` adds only the structural entry metadata check. It never loads the assembly or executes package code. |
| `rl module install <package>` | Admission into the user module root; it stages, validates data-only and commits. The next launcher startup places the admitted module by host policy (`modules.placement`, overridden by `RL_MODULE_PLACEMENT`): official and third-party modules follow the same grant/no-grant ladder (`official-guest` default: granted -> guest when available; ungranted and guest-unavailable -> in-process; `official-in-process`, `in-process` disabling the guest sandbox for every admitted module, or `force-guest` requiring signed grants and the guest runtime with no in-process fallback). Ungranted third-party packages run in-process with the full API; signed grants opt them into guest placement. An explicit per-module unsandboxed grant (`rl module unsandboxed plan|grant|revoke`, typed API and desktop UI) overrides guest placement for a granted package outside `in-process`/`force-guest`; protected release members stay in-process and are not grant-eligible. Guest placement is Linux x86-64 only. |
| `tools/rook check` | Thin wrapper over `rl module check`; keeps the user module root empty. |
| `tools/rook dev` | Thin wrapper over `rl dev run`; the native module packs, stages beside bundled modules in an isolated root and runs the nested `rl`. |
| `tools/rook audit` | Thin wrapper over `rl dev audit`; prints the native checks/hard/warnings from the `--report` scorecard and preserves its exit status. |
| `tools/rook package` | Thin wrapper over `rl module pack`; it adds no packaging logic. |
| `tools/rook verify` | Thin wrapper over `rl dev verify`; `--tests`/`--trust-mode` use `rl module verify` because `dev verify` cannot express them. It sets no trust environment variables. |
| `tools/rook registry` add/remove/verify | Thin wrappers over `rl dev registry add`, `remove` and `check`. No tar reader, JSON writer or policy lives in the devkit. |
| `tools/rook registry build` | Runs `rl dev registry check`, then the official `rook-registry` builder. |

## Optional native `dev` module

`dev` is an optional extension module; the base launcher does not bundle it. The `rl dev` command
group and the devkit wrappers that depend on it are unavailable until it is installed:

```bash
rl module registry install dev          # when a configured registry offers dev
# or from the optional rook-modules checkout:
rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
rl module install /tmp/rook-dev/dev-*.tar.gz
```

If `dev` is installed only in an isolated profile, set `RL_PROFILE` to that profile. The wrappers
probe `rl dev --help` and fail with this install path; they never fall back to a second audit
policy, registry writer or stager. `tools/rook check` and `package` work without it, and
`tools/rook verify --tests` uses `rl module verify`.

`rl module check` is the author gate. `rl module verify` and `--load` are structural and never
execute package code; a test project or `ModuleTestHost` is the behavior proof. `pack` never loads
module code; it verifies the staged package before writing the archive.

## Clean module root

`RL_MODULES` replaces the user module root and suppresses bundled modules. The loader scans the
immediate subdirectories of a root, so a development root points at the parent of the framework
output:

```bash
clean=$(mktemp -d)
RL_MODULES="$clean" rl status
RL_MODULES="$PWD/bin/Debug" rl <group> hello world
```

Use a clean empty root for launcher smoke tests. A mixed module root is fast to scan but noisy; it
must not be used for a green claim.

## Admission: three gates

1. **PE reference.** Before `AssemblyLoadFromAssemblyPath`, the loader reads the entry assembly
   metadata and requires a reference to `Re.Module.Contracts` with major `5`. A missing or
   different major is refused with `MODULE_ABI_MISMATCH`; the assembly never enters the process.
   Every dependency DLL carrying the contract reference is checked too.
2. **Assembly stamp.** After load, `[assembly: LauncherModuleContract(ModuleContract.Version)]`
   must equal `5`.
3. **Manifest.** Exact schema `5`, package format `2` and, when signed, signature version `6`.
   `minHostApi` must be between 1 and the host's contract (`5`); unknown fields are rejected.
   `execution` accepts only `in-process` (or absent/empty); `isolated` is refused.

Rebuild against the SDK package the launcher ships. Do not hand-edit `minHostApi`; the PE reference
still refuses it. The manifest `execution` field is a declaration, not a placement selector, and
`sandbox.grants.json` is a signed capability declaration for guest execution, not a module-selected
mode. Host consent, admission and placement decide whether and how it is used.

## One game-module model and host placement

Every game module — official and third-party — uses the same authoring and `IModuleConfiguration`
API: declarative commands and descriptors plus typed host-owned capabilities and operations.
Ungranted third-party modules run in-process by default with the full API; signed
`sandbox.grants.json` opts a module into guest placement and acceptance. Official status changes
admission, trust and placement only, never the module API surface; in-process execution is a host
placement adapter, not a second module model. Privileged effects — launch/process, content deploy,
accounts/session material, HTTP and selected files — stay host-owned for both placements.

Placement is host policy configured by `modules.placement` with the `RL_MODULE_PLACEMENT`
environment override:

| Value | Behavior |
|---|---|
| `official-guest` (default) | Modules with grants are placed in the guest when the guest runtime is available; modules without grants, and granted modules on platforms without a guest runtime, run in-process. A valid per-module unsandboxed grant overrides guest placement for that exact identity. |
| `official-in-process` | Official modules run trusted in-process even when they carry grants (fast path); third-party modules keep the same grant/no-grant ladder as `official-guest`. |
| `in-process` | Compatibility escape hatch: the guest sandbox is disabled and every admitted module runs in-process; grants are ignored for placement and host-trusted components are allowed. |
| `force-guest` | Emergency/strict: all official and third-party modules must carry signed grants and run as guests; missing grants, missing guest runtime and unsandboxed grants are refused with no in-process fallback. |

Official and third-party registry modules follow the same ladder: ungranted third-party packages
run in-process with the full `IModuleConfiguration` API, and signed grants opt them into guest
placement and acceptance. The explicit per-module unsandboxed grant overrides guest placement for a
granted package outside `in-process`/`force-guest`; protected release members stay in-process and
are not grant-eligible. Guest placement is qualified on Linux x86-64 only; a guest dispatch
failure never falls back in-process (`sandbox.unavailable` on missing controls). Policy is
host-owned; no module or guest can toggle placement, and changes apply on startup or the next
generation, never per invocation.

The dangerous per-module unsandboxed opt-in is implemented in the backend, CLI, typed API and
desktop UI:
`rl module unsandboxed plan <id>`, `grant <id> --plan-hash <hash> --yes`, `revoke <id> --yes`, and
`IModulesApi.Plan/Grant/RevokeModuleUnsandboxed*`. A grant is durable in the profile's product
store, bound to exact module id/version/canonical descriptor digest/tree/package digest/verifier/
signer/platform/profile, invalidated by any update/identity change, requires double confirmation
(reviewed plan hash + explicit confirmation; API `ConsentGrant` with `Write` + `Execute`), leaves an
audited revocation tombstone, fails closed on malformed store rows, has no guest-failure fallback,
and is ignored by `force-guest`. `module list/show/audit` display grant state/warnings. Desktop UI implements reviewed plan, grant and revoke flows. An unsandboxed in-process module has full launcher-user rights; a
signature is admission control, not a sandbox.

One signed package carrying grants can run in-process under `in-process`/`official-in-process` or in
the guest under policy/emergency without a different codebase. Official and third-party packages are
accepted with or without `sandbox.grants.json` (a capability declaration, not a mode switch or
authority grant). Third-party packages without grants run in-process with the full
`IModuleConfiguration` API by default; signed grants opt them into guest placement and acceptance.
Official packages without grants remain accepted in transition (in-process only, not `force-guest`
eligible), but all new or migrated official games must ship signed grants and pass guest acceptance;
CI must exercise both placements for grants-bearing official games. In-process code remains trusted
and can technically bypass API conventions; the guest placement is the enforced boundary.

Migration status: Sunrise, SS14, the HoYo family (Genshin, Honkai, HSR, ZZZ), RimWorld, Terraria,
Minecraft, Hytale and DRG carry grants and guest tests. DRG's required `drg-codec` pak codec is a
host-trusted component inside the single `drg` package (`components.json`) reached through the
generic contract lane and `ExtensionOperationScope`; `force-guest` refuses/skips it, so DRG pak
operations fail closed there while the main guest module still loads. `drg-mint` is an independent
optional package contributing through `drg/integration@2` without modifying DRG source. Persistent setup roots require explicit
module settings: RimWorld uses `RL_RIMWORLD_DIR`, `RL_RIMWORLD_CONFIG`; Terraria uses
`RL_TERRARIA_DATA`; Minecraft uses `RL_PRISM_INSTANCES`; Hytale uses `RL_HYTALE_ROOT`,
`RL_HYTALE_GAME_DIR`, `RL_HYTALE_USER_DATA`; HoYo family `RL_GENSHIN_DIR`, `RL_HONKAI_DIR`,
`RL_HSR_DIR`, `RL_ZZZ_DIR`, `RL_HOYOPLAY_DIR`; DRG uses `RL_DRG_DIR`; Steam handoff roots use
`RELIB_STEAM_ROOT`/`RL_STEAM_ROOT`, because a guest cannot use ambient home paths. The official
`accounts.hytale` and `accounts.ss14` account providers are host-trusted components inside the
single `hytale` and `ss14` game packages (`components.json`), not guest contributions; those
components are skipped under `force-guest`. Supported guest
contributions are game/status providers, doctor probes,
content-sort, share, netplay, server-browser (including join), launch extensions, plugin
attachments, vocabulary and fixed plugin exports; unsupported families remain `accountProvider`,
`storeIntegration` and `daemonHandler`. Large share payloads and documents use host-owned chunked
blob staging under the unchanged 48 KiB inner request and 64 KiB host-call envelopes; guest share
apply receives host-derived one-shot dispatch consent only for declared source prefixes and
launchables needed by the approved apply. The CLI resolves relative selected-file parameters to
absolute paths against host cwd; daemon-originated relative invocations remain uncovered.
Module-defined contract extension points use the generic bounded-JSON lane
(`IExtensionContractRuntime`); legacy CLR extension points are in-process only and guest
registration rejects them with `guest.legacy-extension-point`. ContractGen schema v2 accepts
optional `extensionPoints` declarations and generates typed provider/client adapters with payload
validation for their named operations, while the generic lane still carries bounded opaque strict
JSON.

`credentials[]` grants with `usage: "http"` require `header` and a secret-looking host `setting`
declared in the manifest `settings` list (optional printable-ASCII `prefix`). The host resolves the
`RL_*`/`RELIB_*` deployment value and injects it per request/redirect hop only for matching granted
origins, never exposes it to the guest, and refuses a guest-supplied same-name header; missing
required, non-secret-looking/undeclared, invalid or overlapping bindings fail closed, while
`optional: true` skips a missing value. `usage: "launch"` and `usage: "tool"` grants require a
declared secret-looking host `setting`, distinct bounded `placeholder` and known origins; launch
injects `LaunchSecretMaterial` into approved launch workflows (merged with account material) and
tool substitutes/censors placeholders at `process-session.start` with post-substitution validation;
`launchable.process-start` does not inject them. `IAccountLaunchWorkflow` is the
host-owned account launch material seam: the guest supplies a bounded account id, a capability
declared in manifest `capabilities`, bounded parameters and a distinct material-name to placeholder
map; the host requires a selected/authorized account and launch dispatch consent for `AllowLaunch`,
acquires material host-side, injects `LaunchSecretMaterial` placeholders at the process boundary,
returns only values the provider explicitly marked `Secret: false` as visible facts, and disposes
the lease after every outcome. Direct guest `IAccountSessionBroker` material/token calls remain
refused.

## Manifest schema 5

Schema `5` is the only accepted manifest schema; schema 1-4 documents are refused without a
migration shim. It carries identity (`schemaVersion`, `id`, `assembly`, `entry`), `packageFormat: 2`,
`kind`, `distribution`, `execution`, `version`, `minHostApi`, typed `requires` dependencies
(`{id, range?, optional?}`, with `after` and `afterOptional` normalized into the same graph),
`settings`, descriptive `capabilities`, `platforms`, advisory `permissions`, the declarative
`contributes` catalog (`games` and `commandRoots`) and the signature fields (`sha256`, `signature`,
`signatureAlgorithm`, `signatureVersion`, `files`). A signed package uses signature version 6 and
`files[]` entries with `path`, `sha256` and `bytes`; every regular file except `module.json` is
listed. Unknown fields are rejected.

Recommended game manifest:

```json
{
  "schemaVersion": 5,
  "packageFormat": 2,
  "kind": "game",
  "distribution": "registry",
  "execution": "in-process",
  "id": "acme",
  "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll",
  "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 5,
  "requires": [],
  "afterOptional": ["accounts"],
  "permissions": [],
  "settings": ["RELIB_ACME_ROOT"],
  "capabilities": ["acme:instances", "acme:launch"],
  "contributes": {
    "games": [{ "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }]
  }
}
```

Every declared `contributes.games.id` must be returned by `AddGame`. A `kind: "game"` manifest with
no `AddGame` is refused by the loader and reported as `game.no-presence` by conformance.

## Trust and signatures

Two trust modes:

- **`permissive` (default).** Unsigned modules load; a declared digest or signature is still
  verified and fails closed on tamper.
- **`pinned`.** Every module needs a digest and a **signature version 6** canonical descriptor from
  an anchored key. Versions 1-5 are refused.

Signature version 6 is the only accepted signature. It signs the domain-separated canonical JSON
descriptor (`rook.module.descriptor.v6\n`): publisher, identity, entry digest, `minHostApi`, package
format 2, schema 5 declarations, normalized dependencies, platforms, targets, schema references,
routes, exports/imports/scopes/limits and every listed file path, byte size and SHA-256. Every
regular file except `module.json` must be listed; the manifest `sha256` equals the entry file's
digest. Versions 1-5 use removed line-oriented payloads and are refused, as are schema 1-4
manifests and package formats other than 2.

A package should be signed with a publisher P-256 key and verified with the matching public key:

```bash
rl module verify package.tar.gz --trust-key publisher-public.pem --trust-mode pinned
```

## Doctor signals

`./tools/rook doctor` checks the launcher, optional source checkout, .NET SDK, Python helpers and
the user module root. Expected results:

- installed contract-5 `rl`: `PASS`;
- another contract line: `WARN` with an install-current-release fix; a non-5 line with no built
  source fails the `contract-5 launcher` check;
- no source checkout: `INFO` (module authors do not need one);
- no `HOME` or `RL_MODULES`: `INFO`, not a crash;
- source package not on nuget.org: `INFO`, with the release/local-feed path.
