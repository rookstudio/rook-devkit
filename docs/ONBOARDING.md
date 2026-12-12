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

### 1. Get a Rook checkout (recommended)

```bash
git clone https://github.com/rookstudio/rook.git
git clone https://github.com/rookstudio/rook-core.git
git clone https://github.com/rookstudio/rook-games.git
git clone https://github.com/rookstudio/rook-modules.git
```

Keep them as siblings. `rook` expects `../rook-core`, `../../Respect.CommandLine` and (for games)
`../libs/ReLib`; see `rook/CONTRIBUTING.md` for the exact properties. Build the launcher once:

```bash
cd rook
./gate.sh --app-only        # iteration build; the full gate is the green authority
# or, for a narrow build:
dotnet build src/Re.Cli.App/Re.Cli.App.csproj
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
  --source ~/Projects/rookstudio/rook \
  --output ~/src
```

The command:

- picks a matching `rl` (a built contract-3 binary in source mode; the installed `rl` in release
  mode), and refuses to pair source project references with a different contract;
- runs the official `rl module new` scaffold;
- rewrites project references to absolute paths (the generator's relative paths are wrong for an
  out-of-tree project);
- upgrades `module.json` to schema 3 with `contributes.games`;
- writes `Acme.Game/GAME-BRIEF.md`;
- runs the generated conformance test unless `--no-test` is passed.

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
| `NU1102` / `NU1603` for `Re.Module.Contracts 0.1.0-pre` | The current SDK line is not on nuget.org | Use source mode project references or `rook/artifacts/sdk-feed`; see `docs/COMPATIBILITY.md`. |
| Source CLI hangs or takes minutes | Contract-2 modules installed in the user root | `RL_MODULES=/tmp/rook-empty-modules ...` |
| `MODULE_ABI_MISMATCH` | Module built for another contract major | Rebuild against the host's Contracts package; a rebuild is mandatory. |
| `game.no-presence` | `kind: "game"` but no `AddGame` | Add the game status or change the manifest kind. |
| Command runs but `rl status` is empty | No `IGameStatus` or the status throws | Check `rl module list --health` and the status projection. |
| Generated project cannot find `../../../home/...` | `rl module new --contracts-project` bug with absolute paths | Let `tools/rook new-game` fix the references, or pass paths relative to the assumed layout. |
| Tests pass but the game does not launch | No approved `LaunchDescription` or a re-plan in `StartAsync` | Follow `rook-game-integration` launch section. |
| `content.consent-required` | Apply called without `Confirmed` | The platform passes `--yes`; the module must refuse before any effect otherwise. |

## What "done" means

- A person who has never seen the game can run `rl status`, follow the printed next command and
  reach a launched game.
- `rl <game> --help` lists the commands and `--json` returns the same facts.
- A crash leaves a typed recovery outcome.
- Removing the module removes every command and ecosystem it owned and leaves the platform usable.
- The package verifies under the trust mode you claim to support.
