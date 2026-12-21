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
| `execution` | `in-process` or absent/empty | the only accepted value; `isolated` and other values are refused before load |
| `after` | string[] | legacy required dependency spelling; normalized into `requires`; <=64 entries total; no self/duplicates |
| `afterOptional` | string[] | legacy ordering-hint spelling; normalized into optional `requires`; absent is ignored |
| `requires` | object[] | `{id, range?, optional?}` typed dependencies; ids unique across `requires`, `after` and `afterOptional`; required deps must be installed inside their semantic range |
| `minHostApi` | int, default 1 | 1..host contract (5); above is refused |
| `contractVersion` | int? | descriptive only; the PE reference to `Re.Module.Contracts` major 5 is authoritative |
| `permissions` | string[] | advisory metadata; <=128 chars; no delimiter; no duplicates; not enforced |
| `settings` | string[] | exact allowlist for `ModuleOptions.Setting`; <=128; no duplicates |
| `capabilities` | string[] | <=32 lowercase `domain:name`; 3-96 chars; segments <=48/47; no duplicates; descriptive only |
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
8. Placement: registry packages carrying `sandbox.grants.json` use the Linux x86-64 guest runtime
   when available; unqualified platforms refuse guest placement instead of loading them in-process.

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
