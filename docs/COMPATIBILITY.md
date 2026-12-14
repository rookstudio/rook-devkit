# Compatibility

Status: current · Owner: rook-devkit · Read next: [PLATFORM-MAP.md](PLATFORM-MAP.md), [ONBOARDING.md](ONBOARDING.md)

Rook modules target the public launcher line. The launcher owns the manifest reader, module loader,
trust audit and authoring gates; the devkit follows that line rather than maintaining a separate
schema.

| Selector | Supported value |
|---|---|
| **Launcher** | The current Rook release, or a contract-4 source build for platform work |
| **Host contract** | `4` (`ModuleContract.Version`) |
| **Manifest schema** | `4` for a game; schema 1-4 load |
| **`minHostApi`** | `4` |
| **SDK package** | `Re.Module.Contracts` / `Re.Module.Sdk` at the launcher's package version; a release carries `sdk-feed/` |
| **Signing** | ECDSA P-256, signature version 4 for pinned trust, or version 5 when `platforms` are declared |

The launcher refuses a module whose entry assembly does not reference `Re.Module.Contracts` major
4, even if the manifest claims otherwise. The PE reference is authoritative; `minHostApi` is not a
negotiation.

## Authoring commands

| Command | What it proves |
|---|---|
| `rl module new <Name> --template game\|extension` | Writes a project, manifest, generated tests and README. A game owns one catalog card; an extension owns none. It never overwrites a target. |
| `rl module check <project> --tests --load` | Reads the manifest, builds/tests, checks entry and dependency ABI, and optionally runs the production loader. |
| `rl module pack <project> [--key PEM]` | Publishes, strips host-owned binaries, writes `provenance.json`, signs version 5 when requested, and writes an archive with stable ordering and timestamps (the signature itself is randomized). |
| `rl module verify <package> [--load]` | Manifest, digest, signature, trust policy, dependencies, and optionally entry/registration. |
| `rl module install <package>` | Admission into the user module root; it stages, loads, audits and commits. |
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

`rl module check` is the author gate and may execute module code with `--load`. `rl module verify`
is trust-only by default. `pack` never loads module code; it verifies the staged package before
writing the archive.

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
   metadata and requires a reference to `Re.Module.Contracts` with major `4`. A missing or different
   major is refused with `MODULE_ABI_MISMATCH`; the assembly never enters the process. Every
   dependency DLL carrying the contract reference is checked too.
2. **Assembly stamp.** After load, `[assembly: LauncherModuleContract(ModuleContract.Version)]` must
   equal `4`.
3. **Manifest.** `minHostApi` must be at most the host's contract; unknown fields are rejected. A
   schema the host does not know is refused.

Rebuild against the SDK package the launcher ships. Do not hand-edit `minHostApi`; the PE reference
still refuses it.

## Manifest schemas

| Schema | Adds | Notes |
|---|---|---|
| 1 | Base identity, kind, distribution, execution, ordering, settings, capabilities | Missing means 1. Legacy. |
| 2 | `afterOptional` | Ordering hint; absent module is ignored. |
| 3 | `contributes.games` catalog and `contributes.commandRoots` | Required for a current game module; the loader compares declared ids with `AddGame` exactly. A signed manifest that declares `contributes` requires signature version 3 or later. |
| 4 | `requires` typed dependencies | Current schema. Each entry has `id`, optional semantic `range` and `optional`; normalized with legacy `after`/`afterOptional`. A signed manifest that declares `requires` requires signature version 4; declaring `platforms` requires version 5. |

Recommended game manifest:

```json
{
  "schemaVersion": 4,
  "kind": "game",
  "id": "acme",
  "version": "0.1.0",
  "distribution": "registry",
  "assembly": "Re.Module.Acme.dll",
  "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 4,
  "requires": [],
  "afterOptional": ["accounts"],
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
- **`pinned`.** Every module needs a digest and a **signature version 4** from an anchored key
  (version 5 when the manifest declares `platforms`). Versions 1, 2 and 3 are refused.

Signature versions:

- v1 covers the entry assembly only; evidence `signed-entry-only`, not pinned.
- v2 covers the listed files, not manifest declarations; refused under pinned.
- v3 covers the manifest declarations the loader acts on plus every file.
- v4 adds the normalized dependency graph; required for pinned.
- v5 adds the declared operating-system platforms; required when `platforms` is declared.

A package should be signed with a publisher P-256 key and verified with the matching public key:

```bash
rl module verify package.tar.gz --trust-key publisher-public.pem --trust-mode pinned
```

## Doctor signals

`./tools/rook doctor` checks the launcher, optional source checkout, .NET SDK, Python helpers and
the user module root. Expected results:

- installed contract-4 `rl`: `PASS`;
- installed contract-2 `rl`: `WARN` with an install-current-release fix; an older non-4 line with no built source fails the `contract-4 launcher` check;
- no source checkout: `INFO` (module authors do not need one);
- no `HOME` or `RL_MODULES`: `INFO`, not a crash;
- source package not on nuget.org: `INFO`, with the release/local-feed path.
