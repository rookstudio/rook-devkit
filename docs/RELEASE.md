# Releasing and supporting the devkit

Status: current · Owner: rook-devkit · Read next: [WORKFLOW.md](WORKFLOW.md), [EXTERNAL.md](EXTERNAL.md)

The devkit is a shell/Markdown repository. A release is a tag, a deterministic archive and a tested
compatibility claim; it does not republish Rook or the SDK packages.

## Release

1. Update `CHANGELOG.md`; `VERSION` is the single version owner.
2. Run `./tests/check.sh` and, against a built source checkout,
   `ROOK_ROOT=../rook ./tests/platform.sh`.
3. Tag `v<VERSION>` and push the tag. `.github/workflows/release.yml` verifies the tag against
   `VERSION`, runs lint, writes a deterministic `git archive`, attaches `SHA256SUMS` and creates the
   GitHub release.
4. Do not move a published tag. A bad release gets a new patch tag.

The archive is source, not a launcher. A user extracts it and runs `./tools/rook doctor` (or
`.\tools\rook.ps1 doctor`); skills are installed into an agent harness separately. The Windows path
requires Git for Windows.

## What CI proves

| Workflow | Trigger | Proves |
|---|---|---|
| `ci.yml` | PR, push, merge queue | Linux checks and a Windows PowerShell/Git Bash smoke: frontmatter, links, shell syntax, doctor JSON, installer, friction, and a scaffolded module when a contract-5 `rl` is available |
| `platform.yml` | nightly, push to `main`, manual | Builds `rook`, `rook-core` and `rook-registry`; scaffolds, tests, loads, packs, signs and verifies a module, then installs and runs it |
| `release.yml` | `v*` tag | Tag/VERSION agreement, lint, deterministic archive and GitHub release |

`platform.yml` is the compatibility claim. A green lint run alone says nothing about whether the
current Rook line still accepts the scaffold.

## Supporting users

- Ask for `./tools/rook doctor --json` and `rl --version` first. The launcher line and the devkit
  version are different things.
- Ask for the exact command, exit code and `--json` payload.
- A module author's failure is not automatically a platform defect. Use
  `skills/rook-troubleshooting/SKILL.md` to classify it.
- If the correct platform path was harder than it should be, add a friction entry. If the devkit
  guidance was wrong, fix the skill and add a persona case.
- Never ask a user to publish a private key, paste a session token or commit a `nuget.config` that
  replaces their global feeds.

## Boundaries

- The launcher release is the module author's runtime and SDK source. The devkit does not bundle
  either.
- `rl module verify` is trust-only by default; `--load` adds only the structural entry metadata check
  and never loads the assembly or executes module code. Tests and `ModuleTestHost` remain the
  behavior proof.
- A community registry hosted by a publisher is technically supported; it is not an official
  compatibility guarantee or a submission path into the official index.

## Upgrades

`install-skills` records the source hash. Re-run it after updating the devkit; it refuses to
overwrite a different installed tree unless `--force` is given. The clone path is embedded in
installed commands, so moving the devkit requires reinstalling the skills.
