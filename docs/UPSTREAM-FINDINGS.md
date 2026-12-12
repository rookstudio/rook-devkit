# Upstream findings

Verified while building the devkit on 2026-12-12 against workspace `main`. Each finding names the
evidence, the impact on a new module author and the narrow fix. The devkit works around all of
them; the workaround must be removed when the upstream fix lands.

## F1 - Absolute `--contracts-project` paths produce broken project references

**Evidence.** From `/tmp/devkit-probe6`, a source-mode scaffold:

```bash
rl module new Acme.Six --output . \
  --contracts-project /home/me/rookstudio/rook/src/Re.Module.Contracts \
  --testing-project /home/me/rookstudio/rook/src/Re.Module.Testing
```

Generated `Acme.Six/Acme.Six.csproj`:

```xml
<ProjectReference Include="../../../home/me/rookstudio/rook/src/Re.Module.Contracts/Re.Module.Contracts.csproj" />
<ProjectReference Include="../../../home/me/rookstudio/rook-core/src/Re.Abi/Re.Abi.csproj" />
```

The generator prefixes `../../../` unconditionally, assuming the in-repo layout
`games/<id>/modules/<project>`. From `/tmp/devkit-probe6/Acme.Six` the path resolves to
`/tmp/devkit-probe6/home/...`, which does not exist. The generated test project also has a blank
line where a `Re.Module.Testing` project reference should be; the host test file is generated, but
the reference is missing.

**Impact.** The documented command for an external author produces a project that cannot restore or
build.

**Narrow fix.** Convert `--contracts-project`/`--testing-project` to an absolute path with
`Path.GetFullPath` and emit it verbatim; when the input is already absolute, do not prefix. Do the
same for the testing project and add a test that builds a scaffold from a temp directory outside
the assumed layout. The generator is in `rook/src/Re.Modules/ModuleTemplate.cs`.

**Devkit workaround.** `tools/rook new-game` rewrites every `<ProjectReference>` to an absolute path
and adds the testing reference when it was requested.

## F2 - The current SDK packages are not published to nuget.org

**Evidence.**

```text
$ curl -s https://api.nuget.org/v3-flatcontainer/re.module.contracts/index.json
{"versions":["1.0.0","1.1.0","2.0.0"]}
$ curl -s https://api.nuget.org/v3-flatcontainer/re.module.sdk/index.json
{"versions":["1.0.0","1.1.0","2.0.0"]}
```

The source line in `rook/src/Re.Module.Contracts/Re.Module.Contracts.csproj` is `0.1.0-pre` with
assembly `3.0.0.0`. A fresh scaffold from the contract-3 CLI references `0.1.0-pre` and fails:

```text
error NU1603: Acme.Five depends on Re.Module.Contracts (>= 0.1.0-pre) but
Re.Module.Contracts 0.1.0-pre was not found. Re.Module.Contracts 1.0.0 was
resolved instead.
```

Because the generated project sets `TreatWarningsAsErrors`, the warning is a restore failure.

**Impact.** The advertised external path (`rl module new` + `dotnet test`) does not work against the
current host line. The only working source-mode paths are project references or the local feed
built by `rook/scripts/pack-sdk.sh`.

**Narrow fix.** Either publish `0.1.0-pre` to nuget.org from the current SDK line, or make the
scaffold default to a version that is actually published and document the host contract it
targets. If the release line is intentionally `2.x`, the source scaffold should target `2.x` until
the next SDK release, not an unpublished version.

**Devkit workaround.** `doctor` reports the gap; `new-game --source` uses project references;
`docs/COMPATIBILITY.md` documents the local feed.

## F3 - A contract-2 installed module set stalls a contract-3 source build

**Evidence.** The normal user module root contained modules from the released line:

```text
$ ls ~/.local/share/rook/user-modules
accounts.elyby accounts.microsoft discord drg hytale library minecraft recipes rimworld steam sunrise terraria
```

With those present, a contract-3 build from `rook/artifacts/rl-publish/rl` took 160 seconds to
answer `rl module new` and produced no output until then. With a clean root:

```bash
mkdir -p /tmp/rook-empty-modules
time RL_MODULES=/tmp/rook-empty-modules ./artifacts/rl-publish/rl module new Acme.Five --output /tmp/x
# completes immediately
```

The admission refusal itself must be a diagnostic; the delay suggests repeated verification or a
daemon reload path over modules that cannot load. This was observed, not profiled.

**Impact.** A developer working on `main` with a normal install experiences an apparently hung CLI,
then often "fixes" it by downgrading the SDK or copying binaries.

**Narrow fix.** Profile the loader with a mixed-contract root; short-circuit a refused module before
any assembly or file work that does not affect the diagnostic, and ensure the daemon does not wait
on a generation that cannot admit. Add a test with a fixture module built for a different contract
major asserting a bounded startup time and one diagnostic.

**Devkit workaround.** `doctor` detects the skew and prints the `RL_MODULES` clean-root command;
all source-mode smoke instructions in `docs/COMPATIBILITY.md` and `docs/ONBOARDING.md` use it.

## F4 - The release and `main` speak different contracts, but the generated manifest does not say which

**Evidence.**

```text
$ rl --version
rl 1.0.0 (module contract 2; contracts 2.0.0)
$ ./rook/artifacts/rl-publish/rl --version
rl 0.1.0-pre (module contract 3; contracts 3.0.0)
```

`rl module new` from the release line writes `minHostApi: 2` and `Re.Module.Contracts 1.0.0`; the
source line writes `minHostApi: 3` and `0.1.0-pre`. Both manifests are schema 1 and look
interchangeable. The loader refuses the mismatch before constructing any type. A user who upgrades
`rl` without rebuilding the module sees `MODULE_ABI_MISMATCH`, which is correct but surprising.

**Impact.** Tutorials, CI caches and local projects silently target the wrong host line.

**Narrow fix.** Print the host contract and package version in the scaffold summary (it prints the
warning but not the compatibility line), and add a `--contract-version`/`--package-version` echo to
`module.json` as descriptive metadata. Keep `minHostApi` authoritative; this is about visible
intent.

**Devkit workaround.** `doctor` prints both lines, `new-game` records the chosen mode in the brief,
and `docs/COMPATIBILITY.md` is the single compatibility table.

## F5 - Documentation drift in the game-authoring path

**Evidence.**

- `rook/docs/cli.md:43` says the module contract is version 2; the code says 3.
- `rook-games/docs/adding-a-game.md` shows `"schemaVersion": 1` and a `minHostApi: 3` manifest
  without `contributes.games`, while every shipping game manifest is schema 3 with
  `contributes.games`. The same guide says a module project must set `<ModuleProject>true</ModuleProject>`,
  but `rook/samples/Re.Sample.Game/Re.Sample.Game.csproj` does not, and that property is defined by
  the `rook-modules`/`rook-games` build props, not by the SDK.
- The same guide's illustrative `AddDaemonHandler("terraria-install", ...)` does not match the
  shipping Terraria module, which has no daemon handler.
- `rook/samples/Re.Sample.Game` draws a four-line `FetchArtLine` logo while the guide requires a
  32x32 `FetchArt.FromPixels` logo for an official game.

**Impact.** An agent that copies the guide or the sample produces a module that is legal but does
not match the shipping convention; an official submission then needs rework.

**Narrow fix.** Make the guide's manifest snippet schema 3, remove `<ModuleProject>` from the
external checklist or explain that it is a repository build property, and update the sample to the
32x32 art and the shipping command pattern. Link the `rook-games` adding guide from the sample.

**Devkit workaround.** The game-integration skill names the shipping convention as the source of
truth and marks the sample as a shape reference, not a copy target.

## F6 - `rl module new` emits schema 1 for a game module

**Evidence.** Both contract lines generate schema 1 for a game:

```json
{
  "schemaVersion": 1,
  "kind": "game",
  "minHostApi": 3,
  ...
}
```

The source line writes `minHostApi: 3`; the `1.0.0` release line writes `minHostApi: 2`. Neither
writes `contributes.games`. The source loader accepts schema 1, but `rl module show`, the registry
and the desktop cannot name the game without loading the assembly. The platform's own game docs
recommend schema 3. The `1.0.0` host refuses schema 3, so the fix is line-specific.

**Impact.** Every scaffolded game on the source line starts one schema behind the shipping
convention; a release-line scaffold cannot use the catalog at all.

**Narrow fix.** For a contract-3 generator, emit schema 3 with a `contributes.games` placeholder
for `kind: "game"` (or ask for the display name). Keep the minimal manifest valid for an extension
and for the older line. Do not emit schema 3 unconditionally.

**Devkit workaround.** `new-game` rewrites the manifest to schema 3 only when the selected host
reports contract 3, and leaves schema 1 on the `1.0.0` line; the brief records the display name.

## F7 - `rl module verify` is not a build verifier

**Evidence.** `rook/docs/module-sdk.md` and the command help are clear: `module verify` reads the
manifest, digest/signature, file list and declared dependencies without loading the assembly. It
does not prove the entry type exists, that `Register` succeeds or that commands route. Host test
and conformance do that.

**Impact.** An author can pass `verify` with a wrong `entry`, then fail at install, which executes
the loader. The devkit must not present `verify` as the last rung.

**Devkit workaround.** The verification skill orders conformance and `ModuleTestHost` before
package verification, and `tools/rook verify --tests` runs the test project first when present.
This is a documentation fix upstream, not a code defect.

## Reporting a new finding

Add it here with:

1. the exact command and observed output;
2. the source path and symbol;
3. the impact on an author;
4. the narrow fix and a test that would catch it;
5. the devkit workaround and its removal condition.

If the platform made a correct path harder, also add a friction entry under
`rook/workspace/friction/ledger/` with the required symptom, cause, resolution and guard.
