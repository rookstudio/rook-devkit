# Upstream findings

Verified while building the devkit on 2026-12-12 against workspace `main`, then rechecked after the
platform fixes in this change. Each finding keeps the evidence and names the guard or the remaining
release condition.

Status: **F1 retracted, F3/F6/F7 fixed, F5 partly fixed, F2 open. The 1.0.0 GitHub release was
withdrawn; the devkit now targets only the source line, so F4 is no longer a supported-release
condition.**

## F1 - Absolute `--contracts-project` paths produce broken project references (retracted)

**Original evidence.** A scaffold generated from `/tmp` contained:

```xml
<ProjectReference Include="../../../home/me/rookstudio/rook/src/Re.Module.Contracts/Re.Module.Contracts.csproj" />
```

The path was read as relative to the output parent. It is relative to the generated project, and
`../../../home/...` from `/tmp/Acme.Six` resolves to `/home/...`. A recheck built the generated tree
from `/tmp` successfully:

```text
Build succeeded.
    0 Warning(s)
    0 Error(s)
```

The testing project is now inferred from the contracts project, so `--contracts-project` alone
produces both the conformance and host tests. **No platform fix was needed; the finding was wrong.**
The devkit no longer rewrites project references. Guard: `scripts/check-module-template.sh` builds
the scaffold from a temp directory and runs its tests.

## F2 - The current SDK packages are not published to nuget.org (open)

**Evidence.**

```text
$ curl -s https://api.nuget.org/v3-flatcontainer/re.module.contracts/index.json
{"versions":["1.0.0","1.1.0","2.0.0"]}
$ curl -s https://api.nuget.org/v3-flatcontainer/re.module.sdk/index.json
{"versions":["1.0.0","1.1.0","2.0.0"]}
```

The source line is `0.1.0-pre` with assembly `3.0.0.0`. The source CLI now detects its checkout and
uses local project references, so `rl module new` followed by `dotnet test` works without flags
inside the workspace. An external author with no checkout still needs the local feed; a no-argument
package scaffold would fail restore with `NU1603` because `TreatWarningsAsErrors` promotes the
warning.

**Impact.** The source-checkout path is closed. There is no supported release to carry the SDK, so
every current author needs a checkout; an external package consumer needs the local feed.

**Remaining fix.** Publish the contract-3 SDK only as part of a deliberate new release, not by
reviving the withdrawn 1.0.0 line. Until then an external source author uses the local feed with
`--contracts-version`.

**Devkit workaround.** `doctor` reports the gap; `new-game --source` passes an explicit contracts
project; `docs/COMPATIBILITY.md` documents the local feed. The platform no longer needs the
project-reference rewrite. Remove the feed workaround when the SDK release lands.

## F3 - A contract-2 installed module set stalls a contract-3 source build (fixed)

**Evidence.** A normal user module root contained twelve contract-2 modules, each carrying about
500 MB of portable runtime assets. `rl status` did not finish within 40 s; `rl module new` took about
130 s before printing the ABI diagnostics. The loader verified trust and copied every module into a
private snapshot before reading the entry assembly's contract reference. The copy, not admission,
was the delay.

**Fix.** `LauncherModuleLoader` reads the entry PE reference and its dependency references before
`SnapshotModule`; the snapshot is still inspected again after copying as the security boundary. The
same root now answers `rl status` in **481 ms** with one `MODULE_ABI_MISMATCH` diagnostic per old
module.

Guard: `tests/Re.Modules.Tests/ModuleAbiTests.cs`,
`Loader_RefusesAnOldAbiBeforeSnapshottingTheModule`, puts a symlinked directory in the module (which
would fail snapshotting) and requires the ABI error instead. The devkit still recommends a clean
`RL_MODULES` root to keep the diagnostic output quiet, not to avoid a hang.

## F4 - The 1.0.0 artifact was an unsupported early line (withdrawn)

The public `v1.0.0` release and its tags spoke contract 2. It was withdrawn because it was an early
development snapshot, not a stable platform release. The source build is contract 3. The devkit no
longer offers a release scaffold: `new-game --release` is refused, `doctor` flags a local `rl 1.0.0`
as withdrawn, and `docs/COMPATIBILITY.md` documents only the source line.

`rl module new` prints the running contract as `Contract: <version>.0.0 (minHostApi N)`, and the
source manifest carries schema 3 with the catalog. A generated project does not embed the host
contract as metadata; `minHostApi` remains the authoritative field. This is a policy and visibility
fix, not a loader bug.

## F5 - Documentation drift in the game-authoring path (partly fixed)

Fixed in this change:

- `rook/docs/cli.md` now reports contract 3 for the supported source line; the 1.0.0 line is withdrawn.
- `rook-games/docs/adding-a-game.md` shows schema 3 with `contributes.games` and `storeIds`, and the
  release checklist requires the catalog.

Still open in that guide: the `<ModuleProject>` claim (it is a repository build property, not an SDK
requirement), the illustrative `AddDaemonHandler("terraria-install", ...)` that does not match the
shipping module, and the sample's four-line logo versus the official 32×32 requirement. These are
content fixes, not blockers for a first module.

## F6 - `rl module new` emits schema 1 for a game module (fixed)

**Fix.** The source generator now emits schema 3, `contributes.games` with `eco:<id>`, and a command
root derived from the module id instead of the last namespace segment. `--contracts-project` also
infers the sibling `Re.Module.Testing` project and generates the host test.

**Evidence.** A fresh `/tmp` scaffold:

```json
{ "schemaVersion": 3, "id": "ref-probe2",
  "contributes": { "games": [ { "id": "eco:ref-probe2", "name": "Ref.Probe2" } ] } }
```

`Group: ref-probe2`; the generated test suite ran `Passed: 2` (conformance + host journey);
`rl module verify` reported the trust-only result; install plus `rl ref-probe2 hello world` printed
`Hello, world from ref-probe2`.

Guards: `tests/Re.Module.Sdk.Tests/ModuleTemplateTests.cs` and
`scripts/check-module-template.sh` (asserts schema 3/catalog, builds, tests, verifies, installs and
runs the command). The withdrawn 1.0.0 generator remains schema 1 and is not a target.

## F7 - `rl module verify` is not a build verifier (fixed with an opt-in)

`rl module verify` is trust-only by default and no longer says a bare `passed`:

```text
Validation: trust-only passed (manifest, digest, signature, dependencies; no assembly loaded)
Next:       rl module install "./publish" to prove entry, registration and commands
```

`--load` stages the package in a temporary module root and runs the production loader, proving the
entry type and `Register` without installing:

```text
Validation: passed (trust checks plus temporary load; entry constructed and Register ran)
Loaded:     yes (temporary root, then unloaded)
```

The opt-in is explicit because it executes module code. The devkit still orders conformance and
`ModuleTestHost` before package verification; `--load` is the fallback when no test host is present.

## Reporting a new finding

Add it here with:

1. the exact command and observed output;
2. the source path and symbol;
3. the impact on an author;
4. the narrow fix and a test that would catch it;
5. the devkit workaround and its removal condition.

If the platform made a correct path harder, append a local `ROOK-FRICTION.md` entry with
`tools/rook friction add` (missing seam, observed behavior, workaround, generalized fix). A
maintainer can then add the platform ledger entry with the required symptom, cause, resolution and
guard.
