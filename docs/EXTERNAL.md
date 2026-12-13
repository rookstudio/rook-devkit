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

A green run ends with one `EXTERNAL GREEN` line and an evidence summary. Exit codes:

| Code | Meaning |
|---|---|
| `0` | every proof step passed; optional `dev` may be a named skip |
| `1` | a proof step failed; the failing command's log tail is printed |
| `2` | a prerequisite is missing or wrong: unset environment, non-contract-3 `rl`, no .NET SDK, no matching feed packages |

## What is deliberately not covered

- Real game, store and account paths, a live launch, playtime or saves.
- Signing, `provenance.json`, trust policy, registry publication and revocation. The archive is
  packed unsigned; signing and publication are covered by
  [`rook-packaging-registry`](../skills/rook-packaging-registry/SKILL.md).
- The desktop shell and daemon. The script drives the CLI only.
- The optional native `dev` module when the launcher does not expose it. That is reported as a named
  skip, never as a pass.

## In the devkit gate

`tests/check.sh --lint-only` checks this script's shell syntax and ShellCheck result because it
globs `tests/*.sh`, but it does not run the proof: the proof needs a launcher and a feed that the
devkit CI does not carry. Run it explicitly, as above, or from a job that builds `rl` and the SDK
feed first (for example the platform workflow's source build). The source-checkout path stays with
[`platform.sh`](../tests/platform.sh).
