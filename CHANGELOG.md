# Changelog

All notable changes to the devkit. The platform itself is versioned by its own repositories; this
file tracks guidance and tooling.

## Unreleased

- `tests/platform.sh` and the `platform` workflow: build a real `rook` checkout, scaffold with and
  without flags, run the generated host tests, probe `--load`, sign with an ephemeral key, verify
  under pinned trust, install and execute the generated command.
- `tools/rook verify --load` passes the production loader probe through.
- Source `rl module new` auto-detects the checkout, so a no-argument scaffold works before the SDK
  package is published.
- `doctor` classifies expected release/source skew and the unpublished SDK as `INFO`; only
  actionable setup problems count as warnings.
- `module verify` now offers an explicit `--load` probe; the default remains trust-only.
- `tools/rook registry init|add|build`: create a child registry from a package, then delegate the
  canonical signed document to `rook-registry/scripts/build-registry.py`.
- Public install-from-release, security policy, issue template and pull-request checklist.

## 0.1.0

- Nine agent skills: orientation, module design, game integration, content/mods, accounts,
  testing/verification, packaging/registry, platform contribution and troubleshooting.
- `tools/rook`: `doctor`, `bootstrap`, `install-skills`, `new-game`, `verify`, `package`, `brief`,
  `version`.
- Task briefs, review checklist, persona prompts and a dated simulation report.
- Compatibility, platform map, onboarding, workflow, adoption loop and upstream findings.
