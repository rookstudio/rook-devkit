# Onboarding

Three audiences, three paths. The devkit needs Bash 4+ (Git Bash on Windows), coreutils, `git`,
Python 3 (`python3`, `python`, or `py -3`) and the .NET 10 SDK. `jq` is needed only for packaging;
`curl` only for the NuGet probe; `openssl` only for signing. Rook has no supported public release;
development uses a source checkout and a built launcher.

## Path A - A user who wants to play

There is currently no supported installable Rook release. The `1.0.0` artifact was withdrawn as a
premature snapshot. A player must build the source launcher and install module packages from a
registry explicitly; do not present that as a stable release path. See `rook/docs/install.md`,
`rook/docs/support-matrix.md` and `rook/STATUS.md` for the current state. The devkit starts when
you want to change or add behavior.

## Path B - A developer or agent adding a module

There is no release shortcut. A local `rl 1.0.0` is a withdrawn artifact, not a target; the
scaffolder refuses `--release`. Start with the source checkout.

### 1. Get a Rook checkout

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

Build the launcher once. On Linux:

```bash
cd ~/Projects/rookstudio/ws/rook
./gate.sh --app-only        # iteration build; the full gate is the green authority
# or, for a narrow build:
dotnet publish src/Re.Cli.App/Re.Cli.App.csproj -c Release \
  -p:PublishProfile=linux-x64 -o artifacts/rl-publish
```

On Windows PowerShell use the Windows publish profile and run `rl.exe`:

```powershell
cd C:\src\rookstudio\ws\rook
dotnet publish src/Re.Cli.App/Re.Cli.App.csproj -c Release `
  -p:PublishProfile=win-x64 -o artifacts/rl-publish
.\artifacts\rl-publish\rl.exe --version
```

The built binary is `artifacts/rl-publish/rl` (`rl.exe` on Windows). Verify it:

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

On Windows run the same commands through `.\tools\rook.ps1`. The wrapper translates
to the Git Bash form and uses the same implementation; do not maintain a second set of commands.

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

Windows PowerShell:

```powershell
.\tools\rook.ps1 new-game Acme.Game --source C:\src\rookstudio\ws\rook --output C:\src
```

The command:

- picks the built contract-3 `rl` from the checkout and refuses a mismatched binary;
- runs the official `rl module new` scaffold with `--contracts-project`, which emits schema 3,
  `contributes.games`, a unique command root and an inferred `Re.Module.Testing` host test;
- adds the `Re.Module.Sdk` project reference, fills the display name and writes
  `Acme.Game/GAME-BRIEF.md` plus `ROOK-FRICTION.md`;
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
- append a `ROOK-FRICTION.md` entry when a shared seam forced a workaround;
- never hand-edit a baseline, skip count or a managed-repo pin.

## Common first-hour failures

| Symptom | Cause | Fix |
|---|---|---|
| `NU1102` / `NU1603` for `Re.Module.Contracts 0.1.0-pre` | The current SDK line is not on nuget.org | Run from a source checkout: the CLI auto-detects it. An external source author uses `rook/artifacts/sdk-feed`; see `docs/COMPATIBILITY.md`. |
| Build cannot find `Respect.CommandLine` | `rook` resolves it two levels above its root | Use the `ws/` layout above, or pass `-p:RespectRoot=/absolute/path`. |
| `--release` is refused | The `1.0.0` public artifact was withdrawn | Build the source launcher; scaffold with `--source <rook-checkout>`. |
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
