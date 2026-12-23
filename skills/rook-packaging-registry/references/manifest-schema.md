# Manifest schema

Contract-5 manifest (schema 5 only). Source of truth: `rook/src/Re.Modules/ModuleManifest.cs`. Host accepts schema 5 exactly; schema 1-4 and unknown JSON fields are rejected. Reader is case-insensitive for field names.

## Fields

| Field | Type / default | Rules |
|---|---|---|
| `schemaVersion` | int, required | must be `5`; missing/duplicate/other refused |
| `packageFormat` | int, default `2` | must be `2` exactly |
| `id` | string, required | <=64 chars; starts alnum; then alnum `-` `_` `.` `:`; equals module `Id` |
| `assembly` | string, required | DLL below module dir; <=260 chars; no control chars |
| `entry` | string, required | fully qualified type; <=260 chars; no control chars |
| `version` | string, default `1.0.0` | non-empty <=64; registry requires semver |
| `kind` | `game`, `extension`, absent | absent reads extension; unknown refused before load |
| `distribution` | `bundled`, `registry`, absent | absent = bundled; only `registry` updates via registry |
| `execution` | `in-process` or absent/empty | only accepted value; `isolated`/others refused. Declaration, never placement selector |
| `after` | string[] | legacy required deps, normalized into `requires`; <=64 total; no self/dupes |
| `afterOptional` | string[] | legacy ordering hints, normalized into optional `requires`; absent ignored |
| `requires` | object[] | `{id, range?, optional?}`; ids unique across `requires`/`after`/`afterOptional`; required deps installed inside semantic range |
| `minHostApi` | int, default 1 | 1..host contract (5); above refused |
| `contractVersion` | int? | descriptive only; PE reference to `Re.Module.Contracts` major 5 is authoritative |
| `permissions` | string[] | advisory; <=128 chars; no delimiter; no dupes; not enforced |
| `settings` | string[] | exact allowlist for `ModuleOptions.Setting`; <=128; no dupes |
| `capabilities` | string[] | <=32 lowercase `domain:name`; 3-96 chars; segments <=48/47; no dupes; descriptive except guest `IAccountLaunchWorkflow` requires requested capability declared here |
| `platforms` | string[] | `linux`, `windows`, `macos`, `freebsd`, `android`, `ios`; empty/absent = all; checked before load |
| `contributes` | object | `games[]` catalog (`id`, `name`, optional `storeIds`, `executable`, `roots`, `tools`) and `commandRoots[]` for lazy CLI |
| `sha256` | 64 hex | entry assembly digest; verified when present; pinned requires it |
| `signature` | base64 | ECDSA P-256/SHA-256; signed descriptor v6 only |
| `signatureAlgorithm` | default `ecdsa-p256-sha256` | any other value with signature refused |
| `signatureVersion` | int? | only `6` accepted; absent when unsigned; other refused |
| `files` | `[{path, sha256, bytes}]` | required with signature v6; includes entry assembly; every regular file except `module.json` listed |

`contributes.games`: <=32 games; id contribution token; name <=120; <=16 storeIds with token keys <=32 and values <=128; executable <=512; <=32 roots/tools. `kind: "game"` must declare `contributes.games`; loader compares exact id set with `AddGame`. Schema 5 signed only by v6 canonical descriptor binding complete declaration set, normalized deps, platforms and every listed file path/bytes/SHA-256.

## Validation order
1. JSON parse, no duplicate properties, unknown fields, required identity, `schemaVersion: 5`.
2. `packageFormat: 2`, `signatureVersion`/`files` consistency (only v6; every file needs bytes).
3. `minHostApi` range (1..5). 4. `kind`/`distribution`/`execution`/platform tokens.
5. Identity grammar, dependency/requirement graph (no self/dupe/cycle), contribution rules. 6. Capability grammar.
7. On load: PE `Re.Module.Contracts` major 5, assembly stamp 5, digest/signature/revocation.
8. Placement is host policy (`modules.placement`/`RL_MODULE_PLACEMENT`), not manifest choice; see [`../../../docs/COMPATIBILITY.md`](../../../docs/COMPATIBILITY.md). Ungranted third-party registry modules run in-process with full API; signed grants opt into guest placement/acceptance; protected release members stay in-process, not grant-eligible; guest placement Linux x86-64 only. Unsandboxed opt-in is dangerous (full launcher-user rights; signature is admission control, not sandbox), requires reviewed plan hash + explicit confirmation, exact identity/profile binding, audited revocation tombstone, no automatic fallback.

`sandbox.grants.json` is a separate signed capability declaration for guest execution, not a manifest field or mode; host consent/admission/placement decide use. `credentials[]` `usage: "http"` requires `header` + secret-looking `setting` named in manifest `settings` (optional printable-ASCII `prefix`); host resolves `RL_*`/`RELIB_*`, injects per request/redirect hop only for granted origin, never exposes guest. `usage: "launch"`/`"tool"` require secret-looking host `setting` + distinct bounded `placeholder`; launch injects `LaunchSecretMaterial` via approved workflows (merged with account material), tool substitutes/censors at `process-session.start`. Secret-looking settings withheld from guest bootstrap. Guest account launches need requested capability in manifest `capabilities`.

Failure names module and field without taking platform down; refused module's commands/ecosystem absent, rest usable.

## Minimal and extended manifests
Minimal (permissive trust only):
```json
{ "schemaVersion": 5, "packageFormat": 2, "id": "external-sample",
  "assembly": "Re.Sample.ExternalModule.dll", "entry": "Re.Sample.ExternalModule.ExternalModule", "minHostApi": 5 }
```
Extended game:
```json
{ "schemaVersion": 5, "packageFormat": 2, "kind": "game", "distribution": "registry",
  "execution": "in-process", "id": "acme", "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll", "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 5, "requires": [], "afterOptional": ["accounts"], "permissions": [],
  "settings": ["RELIB_ACME_ROOT"], "capabilities": ["acme:instances", "acme:launch"],
  "contributes": { "games": [{ "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }] } }
```

## Common refusals
`module.abi-mismatch`/`MODULE_ABI_MISMATCH` PE contract major mismatch; module speaks contract N assembly stamp mismatch; manifest schema N (not 5); package format N (not 2); signature version N (not 6); unknown field; unknown kind/distribution/execution; missing dependency (`after`/`requires` absent); cycle; duplicate module id (first stays, later refused); invalid capability; `game.no-presence` (`kind: game` without `AddGame`); catalog mismatch (`contributes.games` differs from `AddGame` ids).

## Versioning
Manifest version drives assembly version (`-p:ModuleVersion`), archive name (`<id>-<version>.tar.gz`) and registry entry version. Do not set separate `Version` property. Registry monotonic: no downgrade or byte change under same version; a signed package is signed by v6 only.
