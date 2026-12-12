# Compatibility: host lines, SDK lines and manifest schemas

Three runtime selectors decide whether a module loads. The package version is a fourth number, but
it is a distribution line, not a selector. Confusing them is the most common onboarding failure.

| Selector | Where it comes from | What it selects |
|---|---|---|
| **Host contract** | `ModuleContract.Version` in `Re.Module.Contracts` | Binary compatibility of the module entry surface. Source: **3**. Release `1.0.0`: **2**. |
| **Manifest schema** | `schemaVersion` in `module.json` | Which manifest fields the host accepts. Source: **1-3**. Release `1.0.0`: **1 only**. Missing means 1. |
| **`minHostApi`** | Manifest integer | The oldest host contract the module needs. Source accepts 1-3; release `1.0.0` accepts 1-2. |
| **Package version** (not a selector) | NuGet version of `Re.Module.Contracts` / `Re.Module.Sdk` | A distribution line. Source: **0.1.0-pre** (assembly `3.0.0.0`). |

## Current lines

| Line | Host reports | SDK packages | Manifest | Signature | Status |
|---|---|---|---|---|---|
| Source / `main` | `rl 0.1.0-pre (module contract 3; contracts 3.0.0)` | `0.1.0-pre` in a checkout or the local `rook/artifacts/sdk-feed` | schema 1-3 | v1/v2/v3; pinned needs v3 | Development. The devkit targets this line. |
| Release `1.0.0` (observed) | `rl 1.0.0 (module contract 2; contracts 2.0.0)` | nuget.org has `1.0.0`, `1.1.0`, `2.0.0` | schema 1 only | v1/v2; pinned accepts either | Older line. A contract-3 module or schema 3 is refused. |
| Release `1.1.0` / `2.0.0` | not inspected here | matching package | check the tag | check the tag | Read the tag's `ModuleContract.Version`, `CurrentSchemaVersion` and signature constants; do not infer. |

Verify, do not assume:

```bash
command -v rl && rl --version
/path/to/rook/artifacts/rl-publish/rl --version
python3 - <<'PY'
import json,urllib.request
for pkg in ("re.module.contracts","re.module.sdk"):
    url=f"https://api.nuget.org/v3-flatcontainer/{pkg}/index.json"
    print(pkg, json.load(urllib.request.urlopen(url, timeout=10))["versions"])
PY
```

`./tools/rook doctor` performs the same checks, plus the installed-module skew described below.

## Admission: three gates, in order

1. **PE reference.** Before `Assembly.LoadFromAssemblyPath`, the loader reads the module assembly's
   metadata and requires a reference to `Re.Module.Contracts` with the host's major version. A
   missing or different major is refused with `MODULE_ABI_MISMATCH` / `module.abi-mismatch`. The
   assembly never enters the process. Every dependency DLL that carries the contract reference is
   checked too.
2. **Assembly stamp.** After load, `[assembly: LauncherModuleContract(ModuleContract.Version)]`
   must equal the host value exactly. The stamp is the second check for an assembly that lies about
   or omits its reference.
3. **Manifest.** `minHostApi` must be within the host's accepted range; a schema the host does not
   know is refused; unknown fields are rejected, not ignored. Release `1.0.0` accepts schema 1 only
   and `minHostApi` 1-2; the source line accepts schema 1-3 and `minHostApi` 1-3.

A module built against contract 2 has the wrong PE major and cannot negotiate. There is no binary
fallback. Rebuilding against the matching Contracts package is the only fix.

## Which mode am I in?

| Signal | Source mode | Release mode |
|---|---|---|
| `rl --version` | `0.1.0-pre (module contract 3; contracts 3.0.0)` | `1.0.0 (module contract 2; contracts 2.0.0)` or another published line |
| `module.json` generated | schema 3 with `contributes.games`, `minHostApi: 3`, package `0.1.0-pre` | schema 1, `minHostApi: 2`, package `1.0.0` |
| Restore source | Source CLI auto-detects its checkout and uses project references; an external source author uses the local feed. `0.1.0-pre` is **not on nuget.org** | Package restores from nuget.org |
| Typical command | `./tools/rook new-game ... --source <rook-checkout>` | `./tools/rook new-game ... --release` |

Without `--source`, the tool may auto-detect a sibling Rook checkout and use source mode; pass
`--release` to force the installed line. The two lines are not interchangeable.

The source scaffolder now emits schema 3 with `contributes.games`; the devkit only fills the
display name. The `1.0.0` release host still refuses schema 3, so release mode leaves schema 1.

## Source mode setup

### Option A: project references (in-workspace development)

The source CLI detects its checkout from the launch directory and uses the local
`Re.Module.Contracts`, `Re.Abi` and `Re.Contracts.Commands` projects automatically; `rl module new
Acme.Game` works without flags inside the workspace. The generated paths are relative to the module
root and build from a temp directory outside the workspace as well. The sibling
`Re.Module.Testing` host test is inferred. The devkit adds `Re.Module.Sdk` because a game normally
needs host services, kernel sessions, `ProductPaths`/`IStore` or terminal UI; pass `--no-sdk` for a
contract-only module.

### Option B: local SDK feed (package-shaped testing)

```bash
# build the feed once in the checkout
(cd /path/to/rook && scripts/pack-sdk.sh)   # writes /path/to/rook/artifacts/sdk-feed

# apply it to the module project, not to the Rook checkout
cd ~/src/Acme.Game
cat > nuget.config <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="rook-local" value="/absolute/path/to/rook/artifacts/sdk-feed" />
    <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  </packageSources>
</configuration>
EOF
dotnet restore
```

Do not overwrite the tracked `rook/nuget.config`; keep the feed config in the module or pass
`dotnet restore --configfile <path>`.

Package versions in the feed include `0.1.0-pre` and the historical `1.x`/`2.x` lines. Pin exactly
the version you tested; a floating range can resolve the wrong contract line.

### Clean module root for source builds

An installed user module set from another contract line is refused at admission. The source loader
now reads the entry PE reference before snapshotting, so the refusal is fast: a 12-module
contract-2 root measured 481 ms for `rl status` after the fix, down from 40 s+. The errors are still
noise, so a clean root is the recommended smoke environment:

```bash
mkdir -p /tmp/rook-empty-modules
RL_MODULES=/tmp/rook-empty-modules <rook>/artifacts/rl-publish/rl status
```

`RL_MODULES` replaces the user module root. When it is set, the bundled root is not added, so the
clean root is truly empty. Use it for every source-mode smoke test. Restore the normal environment
afterwards.

The loader scans the immediate subdirectories of a root. A development root therefore points at the
parent of the framework output, for example `RL_MODULES=<project>/bin/Debug`, not
`.../bin/Debug/net10.0` (the latter contains no child module directory). The generated run line and
game brief use the parent form.

## Release mode setup

Use the installed `rl` and the SDK packages its contract accepts. The scaffold uses the package
version of the running CLI:

```bash
./tools/rook new-game Acme.Game --release --output ~/src
# or, directly:
rl module new Acme.Game --output ~/src
dotnet test ~/src/Acme.Game/tests/Acme.Game.Tests/Acme.Game.Tests.csproj
./tools/rook verify ~/src/Acme.Game --tests
```

The installed `1.0.0` verifier has no `--load` option; that probe was added to the contract-3
source line. Use `--load` only with the built source binary.

The generated manifest is schema 1, `minHostApi: 2`, and the project references the published
`Re.Module.Sdk`/`Re.Module.Contracts` package line that host speaks. Do not add
`contributes.games`: the `1.0.0` host refuses schema 3.

Do not hand-edit `minHostApi` down to make a newer module load: the PE reference still refuses it.
Do not raise it above the host value: the manifest refuses it.

## Manifest schemas

| Schema | Adds | Notes |
|---|---|---|
| 1 | Base identity, kind, distribution, execution, ordering, settings, capabilities | Missing `schemaVersion` means 1. |
| 2 | `afterOptional` | Ordering hint; absent module is ignored. |
| 3 | `contributes.games` catalog | Required for a schema-3 game module; the loader compares declared ids with `AddGame` exactly. A signed manifest that declares `contributes` requires signature version 3. |

Unknown fields are rejected. A future format must add a new schema version rather than reuse one.

A recommended game manifest:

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

- Source line, default `RL_MODULE_TRUST_MODE=permissive`: unsigned modules load; a declared digest
  or signature is still verified and fails closed on tamper.
- Source line, `pinned`: every module needs a digest and a **signature version 3**; versions 1 and
  2 are refused.
- Release `1.0.0`: pinned requires a digest and a signature, but accepts versions 1 and 2; version 3
  does not exist there. A package signed for the source line is not automatically valid for it.
- Always check the host's accepted signature versions from its tag; do not infer from the package
  version.
- Layer the anchors: registry signature decides discovery, archive SHA-256 decides bytes, manifest
  signature decides code admission, revocation decides withdrawal.
- Signatures are admission control, not a sandbox.

See `skills/rook-packaging-registry/references/signing.md` for the canonical signing text.

## When the platform moves

A change to the module entry surface increments `ModuleContract.Version` and requires every module
to rebuild. A release that only adds host implementation behavior does not change the stamp. A
contract change is deliberate: the approval baseline and `contracts.lock.json` move together, and
an ADR records the decision. See `rook/workspace/README.md` and
`skills/rook-platform-contrib/SKILL.md`.
