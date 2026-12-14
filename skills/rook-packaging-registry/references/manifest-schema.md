# Manifest schema

This reference describes the public contract-4 manifest (schema 1-4). Source of truth:
`rook/src/Re.Modules/ModuleManifest.cs`. Current schema `4`; the host accepts 1-4.
Unknown JSON fields are rejected. The reader is case-insensitive for field names.

## Fields

| Field | Type / default | Rules |
|---|---|---|
| `id` | string, required | <=64 chars; starts alnum; then alnum, `-`, `_`, `.`, `:`; equals module `Id` |
| `assembly` | string, required | DLL below the module dir; <=260 chars; no control chars |
| `entry` | string, required | fully qualified type; <=260 chars; no control chars |
| `schemaVersion` | int, default 1 | 1, 2, 3 or 4 |
| `version` | string, default `1.0.0` | non-empty, <=64 chars; registry requires semver |
| `kind` | `game`, `extension`, absent | absent reads as extension; unknown refused before load |
| `distribution` | `bundled`, `registry`, absent | absent = bundled; only `registry` updates via registry |
| `execution` | `in-process`, `isolated` | isolated moves command handlers to a worker; registration stays in-process, not a sandbox |
| `after` | string[] | required ordering/dependency edges; <=64; no self/duplicates; missing id skips module and dependents |
| `afterOptional` | string[] | schema >=2; ordering hint; absent is ignored |
| `requires` | object[] | schema 4; `{id, range?, optional?}` typed dependencies; ids unique across `requires`, `after` and `afterOptional`; required deps must be installed inside their semantic range |
| `minHostApi` | int, default 1 | 1..host contract (4); above is refused |
| `contractVersion` | int? | descriptive only; the PE reference is authoritative |
| `permissions` | string[] | advisory; <=128 chars; no delimiter; no duplicates |
| `settings` | string[] | exact allowlist for `ModuleOptions.Setting`; <=128; no duplicates |
| `capabilities` | string[] | <=32 lowercase `domain:name`; 3-96 chars; segments <=48/47; no duplicates |
| `contributes` | object, schema 3 | `games[]` catalog (`id`, `name`, optional `storeIds`, `executable`, `roots`, `tools`) and `commandRoots[]` for lazy CLI composition |
| `sha256` | 64 hex | entry assembly digest; verified when present; pinned requires it |
| `signature` | base64 | ECDSA P-256/SHA-256, P1363 or DER |
| `signatureAlgorithm` | default `ecdsa-p256-sha256` | any other value with a signature is refused |
| `signatureVersion` | int, default 1 | 1, 2, 3, 4 or 5 only |
| `files` | `[{path, sha256}]` | required v2-v5; forbidden v1; must include the entry assembly |
| `platforms` | string[] | schema/platform tokens; empty means all; a manifest declaring `platforms` requires signature version 5 |

`contributes.games` limits: <=32 games; id is a contribution token; name <=120; <=16 storeIds with
token keys <=32 and values <=128; executable <=512; <=32 roots/tools. A schema-3-or-later game
module must declare games, and the loader compares the exact id set with `AddGame`. A signed
manifest with `contributes` requires signature version 3 or later; `requires` requires version 4
under pinned trust, and declared `platforms` requires version 5.

## Validation order

1. JSON parse, unknown fields, required identity.
2. schema in 1..4.
3. `signatureVersion` and `files` consistency (v1 forbids files; v2-v5 require files).
4. `minHostApi` range.
5. `kind`, `distribution`, `execution`, platform tokens.
6. identity token grammar, dependency/requirement graph (no self/duplicate/cycle), contribution rules.
7. capabilities grammar.
8. On load: PE `Re.Module.Contracts` major, assembly stamp, digest/signature/revocation.

A failure names the module and field and does not take the platform down. A refused module's
commands and ecosystem are absent; the rest of the surface remains usable.

## Minimal and extended manifests

Minimal (permissive trust only):

```json
{
  "id": "external-sample",
  "assembly": "Re.Sample.ExternalModule.dll",
  "entry": "Re.Sample.ExternalModule.ExternalModule"
}
```

Extended game:

```json
{
  "schemaVersion": 4,
  "kind": "game",
  "distribution": "registry",
  "execution": "in-process",
  "id": "acme",
  "version": "0.1.0",
  "assembly": "Re.Module.Acme.dll",
  "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 4,
  "requires": [],
  "after": [],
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
| module speaks contract N | assembly stamp differs from the host contract (4) |
| unknown field | typo or a future field on an older host |
| unknown kind/distribution/execution | invalid token |
| missing dependency | `after` names an absent module |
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
