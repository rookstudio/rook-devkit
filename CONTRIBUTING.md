# Contributing to Rook Devkit

The devkit is a documentation and tooling product. Its value is accuracy: an agent that follows a
wrong path wastes more time than an agent with no skill at all.

## What belongs here

| Belongs | Does not belong |
|---|---|
| Agent skills and decision trees for Rook development | A copy of the Rook source tree |
| Thin tools that compose Rook's own commands | A second launcher, installer or registry implementation |
| Verified compatibility facts with paths and commands | Guesses about planned APIs |
| Task briefs, review checklists and persona prompts | Marketing copy without a runnable path |
| Local friction entries and current compatibility facts | A changelog of every edit |

## Changing a skill

1. Find the source of truth in the launcher or a sibling checkout. Quote paths and signatures, not prose.
2. Edit the smallest file that owns the fact: `SKILL.md` for a decision, `references/` for a table.
3. Keep the trigger description specific. It is the only text an agent may see before loading the
   skill.
4. Run `./tests/check.sh` and the manual smoke for the affected tool.
5. If the change encodes a workaround, record the missing seam in the friction log and name the
   condition that removes the workaround.

## Adding a skill

A skill is `skills/<name>/SKILL.md` with YAML frontmatter:

```yaml
---
name: rook-example
description: One or two sentences: what task this unlocks and when to use it.
---
```

Rules:

- Directory name equals the frontmatter `name`.
- The first paragraph says what the skill is for and what it is not.
- The skill routes to related skills instead of repeating them.
- Every referenced path must exist in the devkit or be explicitly a sibling-checkout path.
- If a section is longer than a screen, move it to `references/<topic>.md`.

## Changing a tool

- Bash 4+, `set -euo pipefail`, quoted expansions, and no GNU-only flags in devkit-owned code.
- Authoring checks and packaging belong to `rl module check`, `rl module verify` and `rl module pack`.
  Dev commands belong to the optional native `dev` module: `rl dev run`, `rl dev audit`,
  `rl dev verify` and `rl dev registry add|remove|check`. Do not reintroduce a devkit manifest
  mirror, audit policy, tar-based registry writer, `jq`, GNU `tar`, `sha256sum` or `sed -i` in the
  devkit path.
- `tools/rook dev`, `audit` and `registry` are thin adapters. Map flags, read the native scorecard,
  and fail with an install path when the optional `dev` module is absent.
- Windows is supported through `tools/rook.ps1` and Git for Windows. The wrapper must keep using
  the Bash implementation; do not fork the commands into PowerShell.
- Every command supports `--help`; mutating commands support a dry run where practical.
- Machine output is available with `--json` and is stable enough to parse.
- Never require network access for `doctor` beyond a short NuGet probe with a timeout.
- Never execute a downloaded module in the devkit; `--load` delegates to `rl` and is explicit.

## Verification

`./tests/check.sh` is the gate. It checks:

- every skill has valid frontmatter, a matching directory and an H1;
- every relative Markdown link resolves;
- every shell file parses with `bash -n`, and ShellCheck runs when installed;
- `tools/rook doctor --json` is valid JSON;
- `tools/rook install-skills` into a temporary directory produces the expected skill count;
- no `audit_policy` references remain and `registry.sh` has no tar/manifest writer;
- a `new-game` scaffold builds and passes `rl module check --tests --load` when a contract-3 `rl`
  is available;
- with the optional `dev` module, `tools/rook audit` and direct `rl dev audit` produce the same
  hard/warnings/checks for the scaffolded module. Without it the check prints a named skip.

The scaffold check needs a contract-3 launcher. Set `ROOK_ROOT` to a source checkout or install a
release; without one, the check reports a skip with the reason instead of failing. The native
audit/dev drift check additionally needs the optional `dev` module; it skips with that reason.

`ROOK_ROOT=../rook ./tests/platform.sh` is the source-path gate. It needs a built
`artifacts/rl-publish/rl` (or `rl.exe`) and a sibling `rook-core`; it generates modules, runs their
tests, probes `--load`, packs and signs with native `rl`, verifies under pinned trust, installs into
a clean root and executes the generated command. The nightly `platform` workflow runs the same
script on Linux.

Windows CI runs `tests/windows.ps1` under PowerShell with Git for Windows. It proves the wrapper,
path conversion, `doctor --json`, friction, `brief`, `install-skills` and `--help`; it does not build
a Rook host. Full launcher support on Windows remains experimental.

## Release

`VERSION` is the single version owner; update `CHANGELOG.md` and tag `v<VERSION>`. The release
workflow builds a deterministic source archive and publishes it with `SHA256SUMS`. See
[`docs/RELEASE.md`](docs/RELEASE.md) for the complete checklist and support boundaries.

## Style

- English only, no emoji in repository files.
- Prefer tables and command blocks over paragraphs.
- Name the failure mode before the fix.
- Do not claim "works" without an observed command and result.

## Commit style

Follow the Rook workspace convention:

```
<type>(<scope>): <short imperative description>
```

Types: `feat`, `fix`, `docs`, `test`, `chore`, `refactor`. Scopes: `skills`, `tools`, `docs`,
`templates`, `ci`.
