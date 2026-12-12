# Onboarding

Three audiences, three paths. The devkit needs Bash 5, coreutils, `git`, `python3`, `jq`,
`curl` and the .NET 10 SDK. Source mode also needs a built Rook binary and a sibling `rook-core`.

## Path A - A user who wants to play

This is not a devkit task. Install Rook from a release and install a game module:

```bash
rl module registry install minecraft
rl status
rl minecraft play
```

Read `rook/docs/install.md`, `rook/docs/support-matrix.md` and `rook/STATUS.md`. The devkit starts
when you want to change or add behavior.

## Path B - A developer or agent adding a module

A module for the installed release does not need a source checkout:

```bash
./tools/rook new-game Acme.Game --release --output ~/src
./tools/rook verify ~/src/Acme.Game --tests
```

`--load` is a contract-3 source probe; the installed `1.0.0` verifier has no such option. The
release path stops at packaging: `tools/rook package` and `registry build` use the platform
checkout scripts. Use the source path below for those, or when the module must target `main`.

### 1. Get a Rook checkout (recommended)

Use the layout the project files expect. `rook` resolves `rook-core` as a sibling and
`Respect.CommandLine` two levels above `rook`; putting every checkout under `ws/` matches the
public CI:

```bash
mkdir -p ~/Projects/rookstudio/ws
git clone https://github.com/rookstudio/rook.git ~/Projects/rookstudio/ws/rook
git clone https://github.com/rookstudio/rook-core.git ~/Projects/rookstudio/ws/rook-core
git clone https://github.com/rookstudio/rook-games.git ~/Projects/rookstudio/ws/rook-games
git clone https://github.com/rookstudio/rook-modules.git ~/Projects/rookstudio/ws/rook-modules
git clone https://github.com/rookstudio/rook-registry.git ~/Projects/rookstudio/ws/rook-registry
git clone https://github.com/Hoxiee/Respect.CommandLine.git ~/Projects/rookstudio/Respect.CommandLine
```

`rook-core` must be beside `rook`; `Respect.CommandLine` must be one directory above `ws`. If your
checkout moves, build with `-p:RespectRoot=/absolute/path/to/Respect.CommandLine` or set
`RespectRoot` in `rook/Directory.Build.props.user`. See `rook/CONTRIBUTING.md` for the remaining
game-specific properties.

Build the launcher once:

```bash
cd ~/Projects/rookstudio/ws/rook
./gate.sh --app-only        # iteration build; the full gate is the green authority
# or, for a narrow build:
dotnet publish src/Re.Cli.App/Re.Cli.App.csproj -c Release \
  -p:PublishProfile=linux-x64 -o artifacts/rl-publish
```

The built binary is `artifacts/rl-publish/rl`. Verify it:

```bash
./artifacts/rl-publish/rl --version
# rl 0.1.0-pre (module contract 3; contracts 3.0.0)
```

### 2. Install the devkit skills

```bash
git clone https://github.com/rookstudio/rook-devkit.git
cd rook-devkit
./tools/rook doctor
./tools/rook install-skills --harness claude --scope user
```

For omp use `--harness omp`. For a project-local setup use
`--harness codex --scope project --project-dir ~/src/Acme.Game`, which installs the skills under
`.rook-devkit/skills` and writes a marked `AGENTS.md` block pointing at them. Claude project scope
uses `.claude/skills`; omp uses `.omp/skills`.

### 3. Start a game module

```bash
./tools/rook new-game Acme.Game \
  --source ~/Projects/rookstudio/ws/rook \
  --output ~/src
```

The command:

- picks a matching `rl` (a built contract-3 binary in source mode; the installed `rl` in release
  mode), and refuses to pair source project references with a different contract;
- runs the official `rl module new` scaffold with `--contracts-project`, which now emits schema 3,
  `contributes.games`, a unique command root and an inferred `Re.Module.Testing` host test;
- adds the `Re.Module.Sdk` project reference, fills the display name and writes
  `Acme.Game/GAME-BRIEF.md`;
- runs the generated conformance and host tests unless `--no-test` is passed.

### 4. Read in this order

1. `skills/rook-orientation/SKILL.md` - the map and the rules.
2. `skills/rook-module-design/SKILL.md` - confirm the level and the seams.
3. `skills/rook-game-integration/SKILL.md` - implement the game.
4. The capability skill you need (`rook-content-mods`, `rook-accounts-identity`).
5. `skills/rook-testing-verification/SKILL.md` - prove it.
6. `skills/rook-packaging-registry/SKILL.md` - ship it.

An agent should load one skill at a time and follow its "next" pointer. Loading all nine is noise.

### 5. The first working command

A minimal module is done when this works:

```bash
dotnet test ~/src/Acme.Game/tests/Acme.Game.Tests/Acme.Game.Tests.csproj
./tools/rook verify ~/src/Acme.Game --tests
```

and the `ModuleTestHost` test shows:

```text
rl acme status
```

with a typed payload and a next command. A game that is not visible in `rl status` is not
integrated, even if its commands run.

## Path C - A contributor changing Rook itself

Read `skills/rook-platform-contrib/SKILL.md` before touching a contract. The short version:

- find the owning repository first; the base must stay game-free;
- read `rook/docs/canon.md` (eleven invariants);
- contract changes move the approval baseline and `contracts.lock.json` together, and need an ADR;
- run `./workspace/verify.sh` before a green claim, and the owning repository gate once at the join;
- add a friction entry when a workaround was needed;
- never hand-edit a baseline, skip count or a managed-repo pin.

## Common first-hour failures

| Symptom | Cause | Fix |
|---|---|---|
| `NU1102` / `NU1603` for `Re.Module.Contracts 0.1.0-pre` | The current SDK line is not on nuget.org | Run from a source checkout: the CLI auto-detects it. An external source author uses `rook/artifacts/sdk-feed`; see `docs/COMPATIBILITY.md`. |
| Build cannot find `Respect.CommandLine` | `rook` resolves it two levels above its root | Use the `ws/` layout above, or pass `-p:RespectRoot=/absolute/path`. |
| `Unknown option '--load'` | The installed `1.0.0` verifier predates the contract-3 load probe | `tools/rook verify ... --tests` for release mode; `--load` needs the built source binary. |
| Source CLI prints many `MODULE_ABI_MISMATCH` lines | Contract-2 modules in the user root; the source line refuses them in under a second now | `RL_MODULES=/tmp/rook-empty-modules ...` keeps the output quiet |
| `MODULE_ABI_MISMATCH` | Module built for another contract major | Rebuild against the host's Contracts package; a rebuild is mandatory. |
| `game.no-presence` | `kind: "game"` but no `AddGame` | Add the game status or change the manifest kind. |
| Command runs but `rl status` is empty | No `IGameStatus` or the status throws | Check `rl module list --health` and the status projection. |
| Generated test has no host test | An older `rl` did not infer `Re.Module.Testing` | Rebuild the checkout, or pass `--testing-project` explicitly. |
| Tests pass but the game does not launch | No approved `LaunchDescription` or a re-plan in `StartAsync` | Follow `rook-game-integration` launch section. |
| `content.consent-required` | Apply called without `Confirmed` | The platform passes `--yes`; the module must refuse before any effect otherwise. |

## What "done" means

- A person who has never seen the game can run `rl status`, follow the printed next command and
  reach a launched game.
- `rl <game> --help` lists the commands and `--json` returns the same facts.
- A crash leaves a typed recovery outcome.
- Removing the module removes every command and ecosystem it owned and leaves the platform usable.
- The package verifies under the trust mode you claim to support.
