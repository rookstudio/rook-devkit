# External author proof

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md)

`tests/external.sh` proves package-only third-party path: installed `rl`, packaged SDK feed, this devkit; no Rook source checkout referenced/discovered.

## What it proves
| Step | Assertion |
|---|---|
| Launcher | `rl --version` reports `module contract 5`; `rl module pack` exists |
| Scaffold | `rl module new External.Golden` with `--contracts-version`, `--testing-version`, `--sdk-feed`, no `--contracts-project`/`ROOK_ROOT`/`ROOK_CORE_ROOT` |
| References | module csproj package-references `Re.Module.Contracts`/`Re.Module.Analyzers`, no `ProjectReference`; test csproj package-references `Re.Module.Testing`, no Rook source reference |
| Feed/build | generated `nuget.config` points at supplied feed; `dotnet restore` + `dotnet test` with isolated `NUGET_PACKAGES` |
| Native gate | `rl module check --tests` and `rl module pack` succeed and produce archive |
| Optional dev | supplied `RL_DEV_PACKAGE` installed; else launcher-exposed `rl dev test`; absence is named skip |

Script isolates `HOME`, `XDG_*`, `NUGET_PACKAGES`, `DOTNET_CLI_HOME`, unsets `ROOK_ROOT`, `ROOK_CORE_ROOT`, `RL_MODULES`, `RL_PROFILE`, `ROOK_PROFILE`, removes temp tree on exit.

## Run
```bash
RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed ./tests/external.sh
RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net11.0/rl RL_SDK_FEED=../rook/artifacts/sdk-feed ./tests/external.sh
```
Release feed sits beside `rl` as `sdk-feed/`; source feed is `rook/artifacts/sdk-feed` from `rook/scripts/pack-sdk.sh`. Default versions are newest feed version carrying Contracts/Testing/Analyzers (and Sdk for dev-loop) together; override `RL_CONTRACTS_VERSION`/`RL_TESTING_VERSION` (analyzers follow contracts). `RL_DEV_PACKAGE` installs `dev-*.tar.gz` into temp profile to exercise `rl dev test`; else uses exposed `dev` or reports named skip. Local repacks under `0.1.0-pre` need fresh `NUGET_PACKAGES`; published feeds bump version instead of replacing bytes. Green ends with one `EXTERNAL GREEN` line + evidence summary. Exit codes: `0` all required steps passed (optional dev may skip); `1` proof step failed (log tail printed); `2` prerequisite missing/wrong (unset env, non-contract-5 `rl`, no .NET SDK, no matching feed packages).

## Dev loop proof
`tests/dev-loop.sh` proves optional native `dev` inner loop: real `dev-*.tar.gz` installed into temp profile, then `dev test --install` and `dev scenario --install` on generated package-only module.
| Step | Assertion |
|---|---|
| Dev package | contract-5 `rl`; package manifest id `dev`; `rl module install` into temp profile exposes `rl dev test`/`rl dev scenario` |
| Scaffold | `rl module new Dev.Loop` package-only, resolved feed version, declares `re.product/dev-loop.hello` |
| `dev test` | `--install --keep` passes source check/tests/pack/native install/load/command registry; temp profile has `user-modules/dev-loop` |
| `dev scenario` | `--install --keep` passes: `commands` exit 0 lists `rl dev-loop hello`; `hello world` exit 0 prints `Hello, world from dev-loop.`; missing arg exit 2 with `RCL1008` |
| Isolation | temp default profile (`XDG_DATA_HOME`) and selected dev profile gain no `dev-loop`; only dev command's temp profile does |

Isolates same env, unsets ambient Rook roots/module paths, removes work tree and both `--keep` roots on exit.
```bash
RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed RL_DEV_PACKAGE=/path/to/dev-0.19.0-pre.tar.gz ./tests/dev-loop.sh
```
Sibling checkouts use `RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net11.0/rl`, `RL_SDK_FEED=../rook/artifacts/sdk-feed`, `RL_DEV_PACKAGE=../rook-modules/registries/dev/packages/dev-0.19.0-pre.tar.gz`. Green prints `DEV LOOP GREEN` + dev version/module id/install-load-commands/scenario exit codes/isolation paths; exit codes match external proof; unset `RL_DEV_PACKAGE` is named `DEV LOOP SKIP` exit `2`, never pass.

## Not covered / gate
Not covered: real game/store/account paths, live launch/playtime/saves; signing/`provenance.json`/trust/registry publication/revocation (unsigned archive; see [`rook-packaging-registry`](../skills/rook-packaging-registry/SKILL.md)); desktop/daemon; dev module when launcher lacks it (named skip). `tests/check.sh --lint-only` syntax-checks both scripts but runs neither (needs `rl`, feed, dev package); source path stays [`platform.sh`](../tests/platform.sh).
