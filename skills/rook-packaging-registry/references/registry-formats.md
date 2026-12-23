# Registry formats

Two signed documents and one package layout. Source: `rook/src/Re.Modules/ModuleRegistry.cs`, `ModuleRegistryIndex.cs`, `rook-registry/docs/registry.md`, `rook-registry/scripts/build-registry.py`.

## Package layout
`<id>/{module.json, <assembly>.dll, <module-owned>.dll, provenance.json, data files}`. Archive `<id>-<version>.tar.gz`, structurally reproducible (sorted, mtime 0, numeric owner; ECDSA signature randomized), module directory at root; no host-owned assembly, PDB/XML, native Skia/SQLite asset, private key or machine path.

## Child registry
Kind `re.module-registry`, schema 3:
```json
{
  "schemaVersion": 3, "kind": "re.module-registry", "name": "Acme games",
  "issuedAt": "2026-12-12T00:00:00.0000000+00:00",
  "expiresAt": "2027-12-12T00:00:00.0000000+00:00",
  "modules": [ ... ], "signatureAlgorithm": "ecdsa-p256-sha256", "signature": "<base64>"
}
```
Entry fields: `id`, `version` (semver), `kind` (`game|extension|assets`), `displayName` (<=120), `summary` (<=512), `package{url,sha256}`, `dependencies[{id,range}]`, `optional`, `default`, `group` (<=64), `tags` (<=16), `license` (<=64), `homepage`/`source` (<=2048), `minHostApi` (1..10000; offers above host API hidden per candidate with warning), optional `platforms` tokens, optional sorted closed-vocabulary `triggers` hints.
Canonical signed text: `re.module-registry\n3\n<name>\n<issuedAt>\n<expiresAt>\n` then per entry `<id>\t<version>\t<kind>\t<displayName>\t<summary>\t<package.url>\t<package.sha256>\t<optional>\t<default>\t<group>\t<minHostApi>\t<dep-id=range,...>\t<tags>\t<homepage>\t<source>\t<license>\t<platforms>\t<triggers>\n`. Entries sorted by id then version; deps by id/range; tags/platforms/triggers ordinal; booleans lowercase; nullable empty; tabs/newlines forbidden in values. `kind: "assets"` is data-only archive with no `module.json`, may not declare deps, never mixed with executable modules in one resolution.

## Root index
Kind `re.module-registry-index`, schema 2:
```json
{
  "schemaVersion": 2, "kind": "re.module-registry-index", "name": "Acme index",
  "issuedAt": "2026-12-12T00:00:00.0000000+00:00",
  "expiresAt": "2027-12-12T00:00:00.0000000+00:00",
  "registries": [{ "id": "acme", "displayName": "Acme games",
    "url": "https://example.invalid/acme/registry.json", "publisher": "Acme", "tier": "community",
    "sha256": "<child document digest>", "tags": ["steam"], "homepage": "https://example.invalid/acme" }],
  "signatureAlgorithm": "ecdsa-p256-sha256", "signature": "<base64>"
}
```
Canonical text: `re.module-registry-index\n2\n<name>\n<issuedAt>\n<expiresAt>\n` then per registry `<id>\t<displayName>\t<url>\t<publisher>\t<tier>\t<sha256>\t<tags sorted, comma>\t<homepage>\n`. Registries sorted by id; timestamps invariant UTC `O` form. Child digest checked before child signature, so compromised host cannot swap pinned child.

## Loading and selection
1. Load index from `--registry`, `RL_REGISTRY` or default official URL; verify signature, freshness, shape.
2. Verify each child `sha256` from index, then child signature.
3. Combine entries, rejecting duplicate `id@version` digest conflicts. Resolution deterministically backtracks over signed offers and installed/provided versions within 10,000-step bound; offers with `minHostApi` above host hidden per candidate with warning; graph with no single version satisfying every range fails.
4. Download archive over HTTPS (or local path), verify SHA-256 (256 MiB cap), extract, check manifest id/version against offer.
5. Inspect package data-only (manifest, trust, ABI, entry metadata, deps, sealed file tree) before admission; no package code executes during mutation.
Cache per document (5 min); last-known-good during outage inside offline grace; `--refresh` bypasses. Broken child skipped with warning; duplicate digest conflict refuses catalog.

## Publishing commands
Devkit wraps native writer/builder, does not reimplement:
```bash
tools/rook registry init ~/registry --name "Acme modules"
tools/rook registry add ~/src/Acme.Game/artifacts/modules/acme-1.0.0.tar.gz \
  --registry ~/registry --display-name "Acme" --summary "Acme game integration" \
  --group games --license MPL-2.0
tools/rook registry verify ~/registry --trust-key publisher-public.pem
tools/rook registry build ~/registry --rook-registry /path/to/rook-registry \
  --name "Acme modules" --key publisher-private.pem --trust-key publisher-public.pem \
  --package-base-url https://example.invalid/acme
```
`registry add|remove|verify` delegate to `rl dev registry add|remove|check`; `add` copies archive, derives id/version/kind/`after` deps from manifest, writes `modules/<id>.json` through native module (no tar reader/JSON writer in devkit); `--kind`, `--min-host-api`, `--depends` refused because manifest authoritative. Commands need optional `dev` (`rl module registry install dev`, or build/install `rook-modules` dev package). `registry build` runs `rl dev registry check` before canonical builder, so mismatched manifest/ABI/provenance/host-owned assembly/unsigned package cannot reach signed document; signing/ordering stay in `rook-registry/scripts/build-registry.py`; serve `registry.json` and `packages/` from same HTTPS base.

From `rook-registry` checkout: `python3 scripts/build-registry.py --dir registries/acme --name "Acme games" [--key ...] [--package-base-url ...]`; `python3 scripts/build-registry-set.py [--key ...]` (all children + root); `./scripts/stage-packages.sh ../rook-modules/artifacts/modules [--update]`; `./scripts/gate.sh`; `./scripts/release-registry.sh registry-vYYYY-MM-DD.N --key <registry-private.pem>`. `build-registry.py` computes `package.sha256` from staged archive and validates fields; `rl module registry check` validates archive bytes/manifest/ABI/provenance/signature (official release runs it with official key and refuses unsigned); `stage-packages.sh` routes by first path segment (module id) and refuses version bump without `--update`.

## Release constraints
Package asset immutable (version cannot change bytes); root index pins child digest (re-sign/re-pin together); release keys CI/offline only (dev machine holds no official module/registry/revocation key); revocation signed with expiry (stale beyond grace unusable); official index has no public third-party submission path; community publisher hosts own child/index, user opts in via `--registry`/`RL_REGISTRY` + matching anchor.

## What a user runs
```bash
rl module registry install minecraft
RL_MODULE_TRUST_MODE=pinned \
RL_REGISTRY_TRUST_KEY=$PWD/publisher-public.pem \
RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module registry install acme --registry https://example.invalid/acme/index.json
rl module install ./acme-0.1.0.tar.gz --replace
```
All game modules share authoring/`IModuleConfiguration` API; official status changes admission/trust/placement only. User must know trust anchor and placement. Grant/placement ladder, guest acceptance and `sandbox.grants.json` rules are canonical in [`../../../docs/COMPATIBILITY.md`](../../../docs/COMPATIBILITY.md); say which boundary applies in README; never call in-process module sandboxed or claim guest isolation on a platform without guest runtime.
