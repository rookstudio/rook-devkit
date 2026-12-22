# Onboarding

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [COMPATIBILITY.md](COMPATIBILITY.md)

## Path A - Play

Install the current Rook launcher release and follow `rook/docs/install.md`. Rook is pre-release;
the launcher, support matrix and release notes are the authority for host status. This devkit
starts when you want to add or change module behavior.

## Path B - Add a module

No Rook source checkout is required. You need the launcher release, the .NET 10 SDK, and Python 3
for the devkit helpers.

### 1. Install the launcher and the devkit

```bash
rl --version                 # module contract 5
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
```

The optional native `dev` module powers `tools/rook dev`, `audit` and `registry`. Install it when
you use those commands:

```bash
rl module registry install dev          # when a configured registry offers dev
# or build and install it from the optional rook-modules checkout:
rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
rl module install /tmp/rook-dev/dev-*.tar.gz
```

Set `RL_PROFILE=<dir>` when `dev` is installed only in an isolated profile. The wrappers name this
install path and exit non-zero when the module is absent.

For omp use `--harness omp`. For a project-local setup use
`--harness codex --scope project --project-dir ~/src/Acme.Game`, which installs skills under
`.rook-devkit/skills` and writes a marked `AGENTS.md` block. Claude project scope uses
`.claude/skills`; omp uses `.omp/skills`.

### 2. Create the module

```bash
rl module new Acme.Game --output ~/src
rl module new Acme.Plugin --output ~/src --template extension
```

The launcher writes a project from the SDK shape, a schema-5 manifest, generated conformance tests,
`AGENTS.md` and a README. It deliberately ships **without** `sandbox.grants.json`: under the default
policy an ungranted module runs in-process with the full `IModuleConfiguration` API and no sandbox
approval. `--template game` owns one catalog card; `--template extension` contributes commands or
shared providers without a game card. The launcher release carries `sdk-feed/`, so the generated
project restores the SDK packages without a source checkout or a global NuGet change.

Every game module — official and third-party — uses the same authoring and `IModuleConfiguration`
API. Official status changes admission, trust and placement only, never the API surface. Signed
`sandbox.grants.json` is a capability declaration for guest execution, not a module-selected mode or
authority grant; add it only when the module is ready for guest placement and acceptance. Host
placement policy (`modules.placement` / `RL_MODULE_PLACEMENT`) defaults to `official-guest`: granted
modules run in the guest when available and all others run in-process. `official-in-process` runs
official add-ons in-process; `in-process` is the compatibility escape hatch that disables the guest
sandbox for every admitted module; `force-guest` requires signed grants and the guest runtime with
no in-process fallback. An explicit per-module unsandboxed grant (backend/CLI/API/desktop UI)
overrides guest placement for a granted package outside `in-process`/`force-guest`. Guest placement
is Linux x86-64 only. New or migrated official games must ship signed grants and pass guest
acceptance, with CI covering both placements. See [`COMPATIBILITY.md`](COMPATIBILITY.md).

The devkit wrapper adds a filled brief and the local friction log:

```bash
./tools/rook new-module Acme.Game --output ~/src
./tools/rook new-module Acme.Plugin --template extension --output ~/src
```

### 3. Check before you write

```bash
rl module check ~/src/Acme.Game --tests
```

This reads the manifest with the host reader, builds or tests, checks the entry and dependency ABI,
and reports the next action. Add `--load` to run the structural entry metadata check without
loading the assembly or executing module code:

```bash
rl module check ~/src/Acme.Game --tests --load
```

`--load` is structural; a test project or host fixture still proves behavior. Conformance proves
shape, not a live install or launch.

### 4. Read in this order

1. `skills/rook-orientation/SKILL.md` - the map and the rules.
2. `skills/rook-module-design/SKILL.md` - choose a data pack, extension, compiled game or platform
   change.
3. `skills/rook-game-integration/SKILL.md` - implement the game.
4. `rook-content-mods` and `rook-accounts-identity` as needed.
5. `skills/rook-testing-verification/SKILL.md` - prove it.
6. `skills/rook-packaging-registry/SKILL.md` - package and publish.
7. `skills/rook-autonomous-delivery/SKILL.md` - run the whole loop with no human in the loop.

Load one skill at a time and follow its "next" pointer. Loading all ten is noise.

### 5. Package and verify

```bash
rl module pack ~/src/Acme.Game --key publisher.pem
rl module verify ~/src/Acme.Game/artifacts/modules/acme-game-1.0.0.tar.gz \
  --trust-key publisher-public.pem --trust-mode pinned

# With the optional dev module: one native scorecard for policy, check, pack, verify and registry.
tools/rook audit ~/src/Acme.Game
```

`pack` publishes, strips host-owned assemblies, writes `provenance.json`, signs the canonical
version-6 descriptor when a key is supplied, and writes an archive with stable ordering and
timestamps. `verify` is trust-only by default; `--load` adds the structural entry metadata check
without loading the assembly or executing module code. A registry install is the consumer path.
`tools/rook verify` delegates to `rl dev verify`, or to `rl module verify` when
`--tests`/`--trust-mode` is used.

### Windows

Install Git for Windows, then use the PowerShell wrapper:

```powershell
.\tools\rook.ps1 doctor
rl module new Acme.Game --output C:\src
rl module check C:\src\Acme.Game --tests --load
```

`tools\rook.cmd` works from `cmd.exe`. Native PowerShell without Git Bash is not supported.

## Path C - Change Rook itself

A platform contributor needs the source repositories, the workspace conductor and the owning
repository gate:

```text
~/Projects/rookstudio/
  ws/
    rook/
    rook-core/
    rook-games/        # optional
    rook-modules/      # optional
    rook-registry/     # for registries
```

Read `skills/rook-platform-contrib/SKILL.md` before touching a contract. Build and run the gate from
`rook/`:

```bash
./gate.sh
./workspace/verify.sh
```

Source work is the only reason to clone the full layout. A module author should never need this.

## Common failures

| Symptom | Cause | Fix |
|---|---|---|
| `NU1102` / `NU1603` for the SDK package | The generated `nuget.config` points at a missing or stale `sdk-feed/` | Install the launcher release that owns the module SDK, or pass `--sdk-feed <dir>` when scaffolding. |
| `No module-contract rl found` | No launcher on `PATH` | Install the current release or pass `--rl /path/to/rl`. |
| `optional native 'dev' module is not available` | The `dev` extension is not installed in the active profile | `rl module registry install dev`, or build/install the `rook-modules` dev package; set `RL_PROFILE` if it lives in an isolated profile. |
| `MODULE_ABI_MISMATCH` | Module built for another contract major | Rebuild against the SDK package the launcher ships. |
| `game.no-presence` | `kind: "game"` but no `AddGame` | Add the game status or change the manifest kind. |
| Command runs but `rl status` is empty | No `IGameStatus` or the status throws | Check `rl module list --health`. |
| Tests pass but the game does not launch | No approved `LaunchDescription` or a re-plan in `StartAsync` | Follow `rook-game-integration` launch. |
| `content.consent-required` | Apply called without `Confirmed` | Pass the typed consent; refuse before any effect otherwise. |
| `package` cannot sign | No key or wrong key type | Supply an ECDSA P-256 private key; never commit it. |
| `verify` reports a bad signature | Package changed after signing | Re-run `rl module pack --from-publish <dir> --key`. |

## What "done" means

- A person who has never seen the game can run `rl status`, follow the next command and reach a
  launched game.
- `rl <game> --help` lists the commands and `--json` returns the same facts.
- A crash leaves a typed recovery outcome.
- Removing the module removes every command and ecosystem it owned.
- The package verifies under the trust mode you claim to support.
