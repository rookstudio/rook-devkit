# External author proof

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md)

`tests/external.sh` proves the third-party author path end to end: an installed `rl`, the packaged
SDK feed and this devkit. No Rook source checkout is present, referenced or discovered.

## What it proves

| Step | Assertion |
|---|---|
| Launcher | `rl --version` reports `module contract 3`; `rl module pack` exists |
| Scaffold | `rl module new External.Golden` with `--contracts-version`, `--testing-version`, `--sdk-feed` and no `--contracts-project`, `ROOK_ROOT` or `ROOK_CORE_ROOT` |
| References | the module csproj uses `PackageReference` for `Re.Module.Contracts` and `Re.Module.Analyzers` and contains no `ProjectReference`; the test csproj package-references `Re.Module.Testing` and has no Rook source project reference |
| Feed | the generated `nuget.config` points at the supplied feed |
| Build | `dotnet restore` and `dotnet test` of the generated test project with an isolated `NUGET_PACKAGES` |
| Native gate | `rl module check --tests` and `rl module pack` succeed; an archive is produced |
| Optional dev | when `RL_DEV_PACKAGE` is supplied it is installed into the temporary profile; otherwise a launcher-exposed `rl dev test` is used; absent is a named skip |

The script sets a temporary `HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`,
`NUGET_PACKAGES` and `DOTNET_CLI_HOME`, and unsets `ROOK_ROOT`, `ROOK_CORE_ROOT`, `RL_MODULES`,
`RL_PROFILE` and `ROOK_PROFILE`. The temporary tree is removed on exit.

## Run it

```bash
RL_BINARY=/path/to/rl \
RL_SDK_FEED=/path/to/sdk-feed \
  ./tests/external.sh
```

On a launcher release the feed sits next to `rl` as `sdk-feed/`. From a source build it is
`rook/artifacts/sdk-feed`, written by `rook/scripts/pack-sdk.sh`. With the current Debug launcher:

```bash
RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net10.0/rl \
RL_SDK_FEED=../rook/artifacts/sdk-feed \
  ./tests/external.sh
```

By default the script uses the newest feed version that carries `Re.Module.Contracts`,
`Re.Module.Testing` and `Re.Module.Analyzers` together. Override the resolved packages with
`RL_CONTRACTS_VERSION` and `RL_TESTING_VERSION`; the analyzer package follows the contracts version.

Set `RL_DEV_PACKAGE` to a `dev-*.tar.gz` package to install it into the temporary profile and
exercise `rl dev test`. Without it, the script uses a `dev` module already exposed by the active
profile, or reports a named skip.

The `0.1.0-pre` SDK packages are published on nuget.org. A local SDK feed is repacked with the same
version while the contract is stabilizing; NuGet caches that version by id, so after a local repack
use a fresh `NUGET_PACKAGES` directory (the proof scripts do) or clear the global package cache. A
published feed must bump the version instead of replacing an artifact.

A green run ends with one `EXTERNAL GREEN` line and an evidence summary. Exit codes:

| Code | Meaning |
|---|---|
| `0` | every proof step passed; optional `dev` may be a named skip |
| `1` | a proof step failed; the failing command's log tail is printed |
| `2` | a prerequisite is missing or wrong: unset environment, non-contract-3 `rl`, no .NET SDK, no matching feed packages |

## Dev loop proof

`tests/dev-loop.sh` is the complementary opt-in proof for the optional native `dev` module. It
exercises the inner loop that `tests/external.sh` leaves to a named skip: a real `dev-*.tar.gz`
installed into a temporary profile, then `dev test --install` and `dev scenario --install` against a
generated package-only module.

| Step | Assertion |
|---|---|
| Dev package | `rl --version` reports `module contract 3`; the package manifest id is `dev`; `rl module install` into the temporary profile succeeds and exposes `rl dev test`/`rl dev scenario` |
| Scaffold | `rl module new Dev.Loop` is package-only (`PackageReference` only, no `ProjectReference` in the module csproj), uses the resolved feed version and declares the generated `re.product/dev-loop.hello` command |
| `dev test` | `--install --keep` passes source check, tests, pack, native install, load and the command registry; its temporary profile contains `user-modules/dev-loop` |
| `dev scenario` | `--install --keep` passes three assertions: `commands` exit 0 and lists `rl dev-loop hello`; `hello world` exit 0 with `Hello, world from dev-loop.`; a missing argument exits 2 with `RCL1008` |
| Isolation | neither the temporary default profile (`XDG_DATA_HOME`) nor the selected dev profile gains `dev-loop`; only the dev command's own temporary profile does |

The script isolates `HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `NUGET_PACKAGES`
and `DOTNET_CLI_HOME`, unsets the ambient Rook roots and module paths, and removes its work tree and
both `--keep` roots on exit.

```bash
RL_BINARY=/path/to/rl \
RL_SDK_FEED=/path/to/sdk-feed \
RL_DEV_PACKAGE=/path/to/dev-0.19.0-pre.tar.gz \
  ./tests/dev-loop.sh
```

With the current Debug launcher and the sibling checkouts:

```bash
RL_BINARY=../rook/src/Re.Cli.App/bin/Debug/net10.0/rl \
RL_SDK_FEED=../rook/artifacts/sdk-feed \
RL_DEV_PACKAGE=../rook-modules/registries/dev/packages/dev-0.19.0-pre.tar.gz \
  ./tests/dev-loop.sh
```

The feed version defaults to the newest that carries `Re.Module.Contracts`, `Re.Module.Testing`,
`Re.Module.Analyzers` and `Re.Module.Sdk` together; override with `RL_CONTRACTS_VERSION` and
`RL_TESTING_VERSION`. A green run prints one `DEV LOOP GREEN` line and evidence: dev version, module
id, install/load/commands, scenario exit codes and the isolation paths. Exit codes match the external
proof: `0` green, `1` a proof step failed, `2` a prerequisite is missing or wrong. An unset
`RL_DEV_PACKAGE` is a named `DEV LOOP SKIP` with exit `2`, never a pass.

## What is deliberately not covered

- Real game, store and account paths, a live launch, playtime or saves.
- Signing, `provenance.json`, trust policy, registry publication and revocation. The archive is
  packed unsigned; signing and publication are covered by
  [`rook-packaging-registry`](../skills/rook-packaging-registry/SKILL.md).
- The desktop shell and daemon. The script drives the CLI only.
- The optional native `dev` module when the launcher does not expose it. That is reported as a named
  skip, never as a pass.

## In the devkit gate

`tests/check.sh --lint-only` checks `tests/external.sh` and `tests/dev-loop.sh` for shell syntax and
ShellCheck because it globs `tests/*.sh`, but it does not run either proof: they need a launcher, an
SDK feed and, for the dev loop, a `dev-*.tar.gz` that the devkit CI does not carry. Run them
explicitly, as above, or from a job that builds `rl`, the SDK feed and the dev package first (for
example the platform workflow's source build). The source-checkout path stays with
[`platform.sh`](../tests/platform.sh). The dev loop is not a CI default: supply
`RL_BINARY`, `RL_SDK_FEED` and `RL_DEV_PACKAGE` to opt in.
