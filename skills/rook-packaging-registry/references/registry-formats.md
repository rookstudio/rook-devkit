# Registry formats

Two signed documents and one package layout. Source: `rook/src/Re.Modules/ModuleRegistry.cs`,
`ModuleRegistryIndex.cs`, `rook-registry/docs/registry.md`, `rook-registry/scripts/build-registry.py`.

## Package layout

```text
<id>/
  module.json
  <assembly>.dll
  <module-owned>.dll
  provenance.json
  data files            # only what the module owns
```

The archive is `<id>-<version>.tar.gz`, structurally reproducible (sorted, `mtime 0`, numeric owner; an
ECDSA signature is randomized), with the
module directory at its root. It contains no host-owned assembly, PDB/XML, native Skia/SQLite asset,
private key or machine path.

## Child registry

Kind `re.module-registry`, schema 3:

```json
{
  "schemaVersion": 3,
  "kind": "re.module-registry",
  "name": "Acme games",
  "issuedAt": "2026-12-12T00:00:00.0000000+00:00",
  "expiresAt": "2027-12-12T00:00:00.0000000+00:00",
  "modules": [ ... ],
  "signatureAlgorithm": "ecdsa-p256-sha256",
  "signature": "<base64>"
}
```

Entry fields: `id`, `version` (semver), `kind` (`game|extension|assets`), `displayName` (<=120),
`summary` (<=512), `package{url,sha256}`, `dependencies[{id,range}]`, `optional`, `default`,
`group` (<=64), `tags` (<=16), `license` (<=64), `homepage`/`source` (<=2048), `minHostApi`
(structurally 1..10000; offers above the host API are hidden per candidate at resolution with a
warning), `platforms` (optional supported-platform tokens), and `triggers` (optional sorted
closed-vocabulary discovery hints).

Canonical signed text:

```text
re.module-registry\n3\n<name>\n<issuedAt>\n<expiresAt>\n
<id>\t<version>\t<kind>\t<displayName>\t<summary>\t<package.url>\t<package.sha256>\t<optional>\t<default>\t<group>\t<minHostApi>\t<dep-id=range,...>\t<tags>\t<homepage>\t<source>\t<license>\t<platforms>\t<triggers>\n...
```

Entries sorted by id then version; dependencies sorted by id/range; tags, platforms and triggers
sorted ordinally; booleans lowercase; nullable fields empty. Tabs/newlines are forbidden in values.

`kind: "assets"` is a data-only archive with no `module.json`; it may not declare dependencies and
is never mixed with executable modules in one resolution.

## Root index

Kind `re.module-registry-index`, schema 2:

```json
{
  "schemaVersion": 2,
  "kind": "re.module-registry-index",
  "name": "Acme index",
  "issuedAt": "2026-12-12T00:00:00.0000000+00:00",
  "expiresAt": "2027-12-12T00:00:00.0000000+00:00",
  "registries": [
    {
      "id": "acme",
      "displayName": "Acme games",
      "url": "https://example.invalid/acme/registry.json",
      "publisher": "Acme",
      "tier": "community",
      "sha256": "<child document digest>",
      "tags": ["steam"],
      "homepage": "https://example.invalid/acme"
    }
  ],
  "signatureAlgorithm": "ecdsa-p256-sha256",
  "signature": "<base64>"
}
```

Canonical text:

```text
re.module-registry-index\n2\n<name>\n<issuedAt>\n<expiresAt>\n
<id>\t<displayName>\t<url>\t<publisher>\t<tier>\t<sha256>\t<tags sorted, comma>\t<homepage>\n...
```

Registries sorted by id; timestamps in invariant UTC `O` form. The child digest is checked before
the child signature, so a compromised host cannot swap a pinned child.

## Loading and selection

1. Load the index from `--registry`, `RL_REGISTRY`, or the default official URL. Verify signature,
   freshness and document shape.
2. Verify each child's `sha256` from the index, then its signature.
3. Combine entries, rejecting duplicate `id@version` digest conflicts. Resolution deterministically
   backtracks over signed offers and installed/provided versions within a 10,000-step bound;
   offers whose `minHostApi` exceeds the host are hidden per candidate with a warning, and a
   graph with no single version satisfying every range fails.
4. Download the archive over HTTPS (or a local path for a local source), verify the archive SHA-256
   (256 MiB cap), extract, and check the manifest id/version against the offer.
5. Inspect the package data-only (manifest, trust, ABI, entry metadata, dependencies and sealed file
   tree) before committing admission; no package code executes during the mutation.

Cache is per document (5 minutes); a last-known-good copy is used during an outage inside the
offline grace. `--refresh` bypasses the cache. A broken child is skipped with a warning; a duplicate
digest conflict refuses the catalog.

## Publishing commands

The devkit wraps the native writer and the canonical builder; it does not reimplement either:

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

`registry add`, `remove` and `verify` delegate to `rl dev registry add|remove|check`. `add` copies
the archive, derives the module id/version/kind/`after` dependencies from the package manifest and
writes `modules/<id>.json` through the native module. The devkit has no tar reader or JSON writer.
`--kind`, `--min-host-api` and `--depends` are refused because the manifest is authoritative.
These commands need the optional native `dev` module (`rl module registry install dev`, or build and
install the `rook-modules` dev package).

`registry build` runs `rl dev registry check` before the canonical builder, so a mismatched
manifest, ABI, provenance, host-owned assembly or unsigned package cannot reach the signed document.
Signing and canonical ordering stay in `rook-registry/scripts/build-registry.py`. Serve
`registry.json` and `packages/` from the same HTTPS base.

From a `rook-registry` checkout:

```bash
# build one child (canonical bytes, optional signature)
python3 scripts/build-registry.py --dir registries/acme --name "Acme games" \
  [--key publisher-private.pem] [--package-base-url https://example.invalid/acme/]

# build every child + the root index
python3 scripts/build-registry-set.py [--key publisher-private.pem]

# stage archives from a publisher repo (central registry)
./scripts/stage-packages.sh ../rook-modules/artifacts/modules [--update]

# validate the official staging tree offline
./scripts/gate.sh

# release: build, sign, upload immutable assets, commit documents to the registry branch
./scripts/release-registry.sh registry-vYYYY-MM-DD.N --key <registry-private.pem>
```

`build-registry.py` computes `package.sha256` from the staged archive and validates the document
fields; `rl module registry check` validates the archive bytes, manifest, ABI, provenance and
signature. The official release runs the latter with the official module key and refuses unsigned
packages.
`build-registry-set.py` fills the root index and can sign it. `stage-packages.sh` routes archives
by the first path segment (the module id) and refuses a version bump without `--update`.

## Release constraints

- A package asset is immutable. A version cannot change bytes.
- A root index pins the child document digest; re-sign and re-pin together.
- Release keys are CI/offline only. A developer machine does not hold the official module,
  registry or revocation key.
- A revocation document is signed and has an expiry; a stale document beyond the grace is unusable.
- The official index has no public third-party submission path today. A community publisher hosts
  its own child/index and the user opts in with `--registry`/`RL_REGISTRY` and the matching anchor.

## What a user runs

```bash
# official
rl module registry install minecraft

# community child, pinned to the publisher's key
RL_MODULE_TRUST_MODE=pinned \
RL_REGISTRY_TRUST_KEY=$PWD/publisher-public.pem \
RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module registry install acme --registry https://example.invalid/acme/index.json

# local package
rl module install ./acme-0.1.0.tar.gz --replace
```

Every game module — official and third-party — uses one authoring and `IModuleConfiguration` API;
official status changes admission, trust and placement only, never the module API surface. A user
who installs a module must know its trust anchor and placement. Official and third-party registry
modules follow the same grant/no-grant ladder: ungranted third-party packages run in-process with
the full API, and signed `sandbox.grants.json` opts them into guest placement and acceptance.
Host placement policy (`modules.placement` / `RL_MODULE_PLACEMENT`) selects `official-guest`
(default: granted modules -> guest when available; ungranted and guest-unavailable -> in-process;
an unsandboxed grant overrides guest placement for that exact identity), `official-in-process`
(official add-ons trusted fast path; third-party modules keep the grant/no-grant ladder),
`in-process` (compatibility escape hatch: guest sandbox disabled for every admitted module) or
`force-guest` (signed grants and guest runtime required, no in-process fallback). Protected release
members stay in-process and are not grant-eligible; guest placement is Linux x86-64 only, and
guest dispatch failures never fall back in-process. `sandbox.grants.json` is a signed capability
declaration for guest execution, not a module-selected mode or authority grant; official packages
are accepted with or without it. The unsandboxed grant is dangerous (full launcher-user rights;
signature is admission control, not a sandbox), bound to exact module identity/profile, requires
double confirmation and has no guest-failure fallback. Official packages without
grants are transitional in-process only (not `force-guest` eligible); new/migrated official games
ship signed grants and pass guest acceptance. Say which boundary applies in the README; never call
an in-process module sandboxed or claim guest isolation on a platform without a guest runtime.
