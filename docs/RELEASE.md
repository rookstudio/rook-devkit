# Releasing and supporting the devkit

The devkit is a small shell/Markdown repository. A release is a tag, an archive and a tested
compatibility claim; it is not a NuGet package and it does not republish Rook.

## Release

1. Update `CHANGELOG.md`; `VERSION` is the single version owner.
2. Run `./tests/check.sh` and, against a built source checkout,
   `ROOK_ROOT=../rook ./tests/platform.sh`.
3. Tag `v<VERSION>` and push the tag. `.github/workflows/release.yml` verifies that the tag matches
   `VERSION`, runs the lint gate, writes a deterministic `git archive`, attaches `SHA256SUMS` and
   creates the GitHub release.
4. Do not move a published tag. A bad release gets a new patch tag and a changelog entry.

The archive is source, not a compiled launcher. A user extracts it and runs `./tools/rook doctor`
(or `.\tools\rook.ps1 doctor` on Windows); the skills are installed into an agent harness
separately. The Windows path requires Git for Windows; native PowerShell alone is not supported.

## What CI proves

| Workflow | Trigger | Proves |
|---|---|---|
| `ci.yml` | PR, push, merge queue | Linux checks plus the Windows PowerShell/Git Bash smoke: frontmatter, links, Python helpers, manifest validation, archive round-trip, doctor JSON, installer and friction |
| `platform.yml` | nightly, push to `main`, manual | Builds `rook` + `rook-core` + `Respect.CommandLine`; no-flag source scaffold, devkit scaffold, host tests, `verify --load`, signed package under pinned trust, signed child registry, install and run |
| `release.yml` | `v*` tag | Tag/VERSION agreement, lint, deterministic archive and GitHub release |

`platform.yml` is the compatibility claim. A green lint run alone says nothing about whether the
current `rook` `main` still accepts the scaffold.

## Supporting users

- Ask for `./tools/rook doctor` output first. It prints the source and installed contract lines, the
  local feed and module skew; expected cross-line state is `INFO`, not a warning.
- Ask for the exact command, the exit code and the `--json` payload when one exists.
- A module author's failure is not automatically a platform defect. Use
  `skills/rook-troubleshooting/SKILL.md` to classify it before filing.
- If the correct platform path was harder than it should be, add a friction entry in
  `rook/workspace/friction/ledger/`; if the devkit guidance was wrong, fix the skill and add the
  case to a persona run.
- Never ask a user to publish a private key, paste a session token or commit a `nuget.config` that
  replaces their global feeds.

## Support boundaries

- There is no supported public Rook release. The `1.0.0` artifact was withdrawn as a premature
  snapshot; do not treat a local `rl 1.0.0` as a target. The supported line is source contract 3;
  the compatibility table is `docs/COMPATIBILITY.md`.
- The contract-3 SDK packages are not on nuget.org yet. A source checkout works without them; an
  external package consumer needs the local feed until the SDK release lands.
- `module verify` is trust-only by default. `--load` executes module code deliberately; tests and
  `module install` remain the behavior proof. `--load` requires the built source launcher.
- A community registry hosted by a publisher is technically supported; it is not an official
  compatibility guarantee or a submission path into the official index.

## Upgrades

`install-skills` records the source hash. Re-run it after updating the devkit; it refuses to
overwrite a different installed tree unless `--force` is given. The clone path is embedded in
installed commands, so moving the devkit requires reinstalling the skills. Keep the release archive
until the installed skills are upgraded.
