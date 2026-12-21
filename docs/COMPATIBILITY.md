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
| `rl module new <Name> --template game\|extension` | Writes a project, schema 5 manifest (package format 2, `in-process`, `minHostApi` 5), `sandbox.grants.json`, generated tests and README. A game owns one catalog card; an extension owns none. It never overwrites a target. |
| `rl module check <project> --tests --load` | Reads the manifest, builds/tests, checks entry and dependency ABI, and with `--load` performs the structural entry metadata check without loading the assembly or executing module code. |
| `rl module pack <project> [--key PEM]` | Publishes, strips host-owned binaries, writes `provenance.json`, signs the canonical version-6 descriptor when requested, and writes an archive with stable ordering and timestamps (the signature itself is randomized). |
| `rl module verify <package> [--load]` | Manifest, digest, signature, trust policy, dependencies and entry metadata; `--load` adds only the structural entry metadata check. It never loads the assembly or executes package code. |
| `rl module install <package>` | Admission into the user module root; it stages, validates data-only and commits. The next launcher startup places the admitted module: registry packages carrying `sandbox.grants.json` run in the Linux x86-64 guest runtime when available; bundled release members and approved official add-ons run in-process. |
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
still refuses it. The manifest `execution` field is a declaration, not a placement selector:
registry packages carrying `sandbox.grants.json` run in the Linux x86-64 guest runtime when
available, unqualified platforms refuse guest placement (`sandbox.unavailable`) instead of loading
them in-process, and bundled release members plus approved official add-ons run in-process.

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
