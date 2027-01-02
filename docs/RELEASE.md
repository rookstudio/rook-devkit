# Releasing and supporting the devkit

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [EXTERNAL.md](EXTERNAL.md)

The devkit is shell/Markdown. A release is a tag, deterministic archive and tested compatibility
claim; it does not republish Rook or SDK packages.

## Release

1. Update `CHANGELOG.md`; `VERSION` is the single version owner.
2. Run `./tests/check.sh` and, against built source, `ROOK_ROOT=../rook ./tests/platform.sh`.
3. Tag `v<VERSION>` and push. `.github/workflows/release.yml` verifies tag vs `VERSION`, runs lint,
   writes deterministic `git archive`, attaches `SHA256SUMS` and creates the GitHub release.
4. Never move a published tag; a bad release gets a new patch tag.

Archive is source, not a launcher. Extract and run `./tools/rook doctor` (or `.\tools\rook.ps1
doctor`); install skills separately. Windows needs Git for Windows.

## What CI proves

| Workflow | Trigger | Proves |
|---|---|---|
| `ci.yml` | PR, push, merge queue | Linux checks + Windows PowerShell/Git Bash smoke: frontmatter, links, shell syntax, doctor JSON, installer, friction, scaffolded module when contract-5 `rl` available |
| `platform.yml` | nightly, push `main`, manual | builds `rook`, `rook-core`, `rook-modules`, `rook-registry`; scaffolds, tests, loads, packs, signs, verifies, installs and runs a module |
| `release.yml` | `v*` tag | tag/VERSION agreement, lint, deterministic archive, GitHub release |

`platform.yml` is the compatibility claim; green lint alone does not prove the current Rook line
accepts the scaffold.

## Supporting users

Ask for `./tools/rook doctor --json` and `rl --version` first (launcher and devkit versions differ),
then exact command, exit code and `--json` payload. Classify with
`skills/rook-troubleshooting/SKILL.md`; author failure is not automatically a platform defect. Add a
friction entry if the correct path was harder; fix wrong guidance and add a persona case. Never ask
for a private key, session token or `nuget.config` that replaces global feeds.

## Boundaries and upgrades

Launcher release is the author runtime and SDK source; the devkit bundles neither. `rl module
verify` is trust-only by default; `--load` adds structural entry metadata check without loading or
executing code. Tests/`ModuleTestHost` prove behavior. Community registries are technically
supported but not an official compatibility guarantee or official submission path. `install-skills`
records source hash; re-run after updating (refuses different tree without `--force`). Moving the
devkit requires reinstalling skills because the clone path is embedded.
