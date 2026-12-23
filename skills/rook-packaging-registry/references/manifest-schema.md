# Manifest schema

This reference describes the public contract-5 manifest (schema 5 only). Source of truth:
`rook/src/Re.Modules/ModuleManifest.cs`. Current schema `5`; the host accepts schema 5 exactly and
refuses schema 1-4. Unknown JSON fields are rejected. The reader is case-insensitive for field
names.

## Fields

| Field | Type / default | Rules |
|---|---|---|
| `schemaVersion` | int, required | must be `5`; missing, duplicate or any other value is refused |
| `packageFormat` | int, default `2` | must be `2` exactly |
| `id` | string, required | <=64 chars; starts alnum; then alnum, `-`, `_`, `.`, `:`; equals module `Id` |
| `assembly` | string, required | DLL below the module dir; <=260 chars; no control chars |
| `entry` | string, required | fully qualified type; <=260 chars; no control chars |
| `version` | string, default `1.0.0` | non-empty, <=64 chars; registry requires semver |
| `kind` | `game`, `extension`, absent | absent reads as extension; unknown refused before load |
| `distribution` | `bundled`, `registry`, absent | absent = bundled; only `registry` updates via registry |
| `execution` | `in-process` or absent/empty | the only accepted value; `isolated` and other values are refused before load. A declaration, never a placement selector |
| `after` | string[] | legacy required dependency spelling; normalized into `requires`; <=64 entries total; no self/duplicates |
| `afterOptional` | string[] | legacy ordering-hint spelling; normalized into optional `requires`; absent is ignored |
| `requires` | object[] | `{id, range?, optional?}` typed dependencies; ids unique across `requires`, `after` and `afterOptional`; required deps must be installed inside their semantic range |
| `minHostApi` | int, default 1 | 1..host contract (5); above is refused |
| `contractVersion` | int? | descriptive only; the PE reference to `Re.Module.Contracts` major 5 is authoritative |
| `permissions` | string[] | advisory metadata; <=128 chars; no delimiter; no duplicates; not enforced |
| `settings` | string[] | exact allowlist for `ModuleOptions.Setting`; <=128; no duplicates |
| `capabilities` | string[] | <=32 lowercase `domain:name`; 3-96 chars; segments <=48/47; no duplicates; descriptive metadata, except the guest `IAccountLaunchWorkflow` seam requires the requested account capability to be declared here |
| `platforms` | string[] | `linux`, `windows`, `macos`, `freebsd`, `android`, `ios`; empty/absent means all; checked before load |
| `contributes` | object | `games[]` catalog (`id`, `name`, optional `storeIds`, `executable`, `roots`, `tools`) and `commandRoots[]` for lazy CLI composition |
| `sha256` | 64 hex | entry assembly digest; verified when present; pinned requires it |
| `signature` | base64 | ECDSA P-256/SHA-256; signed descriptor is version 6 only |
| `signatureAlgorithm` | default `ecdsa-p256-sha256` | any other value with a signature is refused |
| `signatureVersion` | int? | only `6` is accepted; absent when unsigned; any other value is refused |
| `files` | `[{path, sha256, bytes}]` | required with signature version 6; must include the entry assembly; every regular file except `module.json` must be listed |

`contributes.games` limits: <=32 games; id is a contribution token; name <=120; <=16 storeIds with
token keys <=32 and values <=128; executable <=512; <=32 roots/tools. A `kind: "game"` module must
declare `contributes.games`, and the loader compares the exact id set with `AddGame`. Schema 5
manifests are signed only by canonical descriptor signature version 6, which binds the complete
declaration set, normalized dependencies, platforms and every listed file path, byte size and
SHA-256.

## Validation order

1. JSON parse, no duplicate properties, unknown fields, required identity and `schemaVersion: 5`.
2. `packageFormat: 2`, `signatureVersion` and `files` consistency (only v6; every file needs bytes).
3. `minHostApi` range (1..5).
4. `kind`, `distribution`, `execution` (only `in-process`), platform tokens.
5. identity token grammar, dependency/requirement graph (no self/duplicate/cycle), contribution rules.
6. capabilities grammar.
7. On load: PE `Re.Module.Contracts` major 5, assembly stamp 5, digest/signature/revocation.
8. Placement is host policy (`modules.placement` / `RL_MODULE_PLACEMENT`), not a manifest choice:
   `official-guest` (default: granted modules -> guest when available; ungranted and guest-unavailable
   -> in-process; an explicit per-module unsandboxed grant overrides guest placement for that exact
   identity), `official-in-process` (official add-ons trusted fast path; third-party modules keep
   the grant/no-grant ladder), `in-process` (compatibility escape hatch: guest sandbox disabled
   for every admitted module) or `force-guest` (signed grants and guest runtime required, no
   in-process fallback). Ungranted third-party registry modules run in-process with the full
   `IModuleConfiguration` API; signed grants opt them into guest placement and acceptance.
   Protected release members stay in-process and are not grant-eligible. Guest placement is
   qualified on Linux x86-64 only. On platforms without a guest runtime, granted and ungranted
   modules resolve in-process under the non-strict policies while `force-guest` refuses with no
   in-process fallback. The unsandboxed opt-in is dangerous (full launcher-user rights; signature is
   admission control, not a sandbox), requires reviewed plan hash + explicit confirmation, is bound
   to exact module identity/profile, leaves an audited revocation tombstone and has no automatic
   fallback; desktop UI implements reviewed plan, grant and revoke flows.

`sandbox.grants.json` is a separate signed capability declaration for guest execution, not a
manifest field and not a module-selected mode; host consent, admission and placement decide use.
For `credentials[]` grants with `usage: "http"`, the declaration requires `header` and a
secret-looking `setting` named in the manifest `settings` list (optional printable-ASCII `prefix`);
the host resolves the `RL_*`/`RELIB_*` deployment value and injects it per request/redirect hop
only for the granted origin, never exposing it to the guest. `usage: "launch"`/`"tool"` grants
name a secret-looking host `setting` and distinct bounded `placeholder`; launch injects
`LaunchSecretMaterial` into approved launch workflows (merged with account material) and tool
substitutes/censors placeholders at `process-session.start`. Secret-looking declared settings
are withheld from the guest bootstrap configuration/environment. For guest account launches, the
requested account capability must appear in manifest `capabilities`.
Every game module — official and third-party — uses one authoring and integration model and must
pass guest-runtime registration and acceptance. Official packages without grants are accepted in
transition in-process only (not `force-guest` eligible), but all new or migrated official games
must ship signed grants and pass guest acceptance; CI exercises both placements for grants-bearing
official games. In-process official code remains trusted and can technically bypass API
conventions; the guest placement is the enforced boundary.

A failure names the module and field and does not take the platform down. A refused module's
commands and ecosystem are absent; the rest of the surface remains usable.

## Minimal and extended manifests

Minimal (permissive trust only):

```json
{
  "schemaVersion": 5,
  "packageFormat": 2,
  "id": "external-sample",
  "assembly": "Re.Sample.ExternalModule.dll",
  "entry": "Re.Sample.ExternalModule.ExternalModule",
  "minHostApi": 5
}
```

Extended game:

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
    "games": [
      { "id": "eco:acme", "name": "Acme", "storeIds": { "steam": "123456" } }
    ]
  }
}
```

## Common refusals

| Code | Cause |
|---|---|
| `module.abi-mismatch` / `MODULE_ABI_MISMATCH` | PE reference to another contract major |
| module speaks contract N | assembly stamp differs from the host contract (5) |
| manifest schema N | schema is not exactly 5 |
| package format N | package format is not exactly 2 |
| signature version N | signature version is not exactly 6 |
| unknown field | typo or a future field on this host |
| unknown kind/distribution/execution | invalid token; execution accepts only `in-process` |
| missing dependency | `after`/`requires` names an absent required module |
| cycle | ordering graph |
| duplicate module id | first manifest stays, later one is refused |
| invalid capability | grammar/duplicate |
| `game.no-presence` | `kind: "game"` with no `AddGame` (loader + conformance) |
| catalog mismatch | `contributes.games` differs from `AddGame` ids |

## Versioning

The manifest version drives the assembly version (`-p:ModuleVersion`), the archive name
(`<id>-<version>.tar.gz`) and the registry entry version. Do not set a separate `Version` property in
the module project. The registry is monotonic: no downgrade and no byte change under the same
version.
