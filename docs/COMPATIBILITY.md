# Compatibility: one supported line

Rook has **one supported host line**: a build from the current source checkout
(`0.1.0-pre`, module contract `3`). The `1.0.0` GitHub release was withdrawn as a premature
development snapshot. A local `rl 1.0.0` may still exist; it is a legacy artifact, not a target.

| Selector | Where it comes from | Supported value |
|---|---|---|
| **Host contract** | `ModuleContract.Version` in `Re.Module.Contracts` | **3** |
| **Manifest schema** | `schemaVersion` in `module.json` | **3** for a game; schema 1-3 load |
| **`minHostApi`** | Manifest integer | **3** |
| **SDK package** | NuGet version of `Re.Module.Contracts` / `Re.Module.Sdk` | **`0.1.0-pre`**, from a checkout or `rook/artifacts/sdk-feed`; not on nuget.org |

## The withdrawn 1.0.0 artifact

The public `v1.0.0` release and its `v1.0.0`/`sdk-v1.0.0` tags were removed from GitHub. They
described an early contract-2/package-1.0.0 snapshot that was never a supported release. The NuGet
package versions `1.0.0`, `1.1.0` and `2.0.0` may still be visible; they are also not a supported
target.

- Contract 2 modules are refused by the contract-3 host before the type is constructed.
- Schema-1 manifests with `minHostApi: 2` are legacy; do not generate new ones.
- A local installed `rl 1.0.0` makes `doctor` print a warning and a clean `RL_MODULES` root keeps
  source commands quiet.
- There is no `--release` scaffold path. `new-game --release` is refused.

## Source setup

The project files expect this layout:

```text
~/Projects/rookstudio/
  Respect.CommandLine/
  ws/
    rook/
    rook-core/
    rook-games/        # optional
    rook-modules/      # optional
    rook-registry/     # for child registries
```

`rook-core` is a sibling of `rook`; `Respect.CommandLine` is two levels above `rook`. Build the
launcher:

```bash
cd ~/Projects/rookstudio/ws/rook
dotnet publish src/Re.Cli.App/Re.Cli.App.csproj -c Release \
  -p:PublishProfile=linux-x64 -o artifacts/rl-publish
./artifacts/rl-publish/rl --version
# rl 0.1.0-pre (module contract 3; contracts 3.0.0)
```

On Windows use `-p:PublishProfile=win-x64` and run `artifacts\rl-publish\rl.exe`. Use
`.\tools\rook.ps1` for the devkit commands; it invokes the same Bash implementation through Git
for Windows. The source host is tested on Linux x86-64; the Windows host remains experimental.

Then scaffold and verify:

```bash
./tools/rook new-game Acme.Game --source ~/Projects/rookstudio/ws/rook --output ~/src
./tools/rook verify ~/src/Acme.Game --tests --load
```

The scaffolder uses project references to the local contracts, ABI, command contracts and
`Re.Module.Testing`. It emits schema 3 with `contributes.games`, a unique command root and an
inferred host test, then adds `Re.Module.Sdk`, the display name, `GAME-BRIEF.md` and
`ROOK-FRICTION.md`.

### Local SDK feed

For package-shaped testing of the source line:

```bash
(cd ~/Projects/rookstudio/ws/rook && scripts/pack-sdk.sh)   # writes artifacts/sdk-feed
```

Point the module's own `nuget.config` at `/absolute/path/to/rook/artifacts/sdk-feed`, keep
nuget.org as a fallback, and pin `0.1.0-pre` exactly. Do not overwrite the tracked
`rook/nuget.config`.

## Clean module root

`RL_MODULES` replaces the user module root and suppresses bundled modules. The loader scans the
immediate subdirectories of a root, so a development root points at the parent of the framework
output:

```bash
mkdir -p /tmp/rook-empty-modules
RL_MODULES=/tmp/rook-empty-modules <rook>/artifacts/rl-publish/rl status

# Build-output root for one module:
RL_MODULES=<project>/bin/Debug <rook>/artifacts/rl-publish/rl <group> hello world
```

Use a clean empty root for launcher smoke tests. A directory of contract-2 modules produces fast
`MODULE_ABI_MISMATCH` diagnostics; it must not be used for a green claim.

## Admission: three gates

1. **PE reference.** Before `Assembly.LoadFromAssemblyPath`, the loader reads the entry assembly's
   metadata and requires a reference to `Re.Module.Contracts` with major `3`. A missing or different
   major is refused with `MODULE_ABI_MISMATCH`; the assembly never enters the process. Every
   dependency DLL carrying the contract reference is checked too.
2. **Assembly stamp.** After load, `[assembly: LauncherModuleContract(ModuleContract.Version)]`
   must equal `3`.
3. **Manifest.** `minHostApi` must be at most `3`; unknown fields are rejected. A schema the host
   does not know is refused.

A contract-2 module cannot negotiate. Rebuilding against the source Contracts package is the only
fix. Do not hand-edit `minHostApi`; the PE reference still refuses it.

## Manifest schemas

| Schema | Adds | Notes |
|---|---|---|
| 1 | Base identity, kind, distribution, execution, ordering, settings, capabilities | Missing means 1. Legacy only. |
| 2 | `afterOptional` | Ordering hint; absent module is ignored. |
| 3 | `contributes.games` catalog | Required for a current game module; the loader compares declared ids with `AddGame` exactly. A signed manifest that declares `contributes` requires signature version 3. |

Unknown fields are rejected. A future format adds a schema version rather than reusing one.

Recommended game manifest:

```json
{
  "schemaVersion": 3,
  "kind": "game",
  "id": "acme",
  "version": "0.1.0",
  "distribution": "registry",
  "assembly": "Re.Module.Acme.dll",
  "entry": "Re.Module.Acme.AcmeModule",
  "minHostApi": 3,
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

The source line supports two trust modes:

- **`permissive` (default).** Unsigned modules load; a declared digest or signature is still
  verified and fails closed on tamper.
- **`pinned`.** Every module needs a digest and a **signature version 3** from an anchored key.
  Versions 1 and 2 are refused.

Signature versions on the source line:

- v1 covers the entry assembly only; evidence `signed-entry-only`, not pinned.
- v2 covers the listed files, not manifest declarations; refused under pinned.
- v3 covers the manifest declarations the loader acts on plus every file; required for pinned.

Do not carry a withdrawn contract-2 signature model into a new package.

## Doctor signals

`./tools/rook doctor` checks the source checkout, the built launcher, SDK availability and the user
module root. Expected observations:

- no checkout: a warning with the clone/build fix;
- local `rl 1.0.0`: a warning that the artifact was withdrawn, not a supported host;
- contract-2 modules in the user root: `INFO` skew, with `RL_MODULES` advice;
- source package not on nuget.org: `INFO`, with the checkout/local-feed path.
