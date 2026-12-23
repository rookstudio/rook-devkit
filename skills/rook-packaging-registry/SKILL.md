---
name: rook-packaging-registry
description: Package, sign, verify and publish a Rook module. Covers manifest rules, signature versions, provenance stripping, deterministic archives, child registries, root index, trust anchors and release constraints.
---

# Packaging and registry

A module is not shipped until manifest, files, signature and registry entry agree. All game modules — official and third-party — use one authoring, packaging and guest-acceptance path; official status changes admission, trust and placement only. Grants/placement/trust canonical: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md). `rl module pack` publishes, strips host-owned assemblies, writes `provenance.json`, signs canonical v6 descriptor, verifies staged package, writes archive with stable ordering/timestamps.

## 1. Manifest review
- [ ] `id` equals `ILauncherModule.Id`, directory and command root; `kind` is `game`/`extension`; game declares schema 5 `contributes.games` matching `AddGame` exactly.
- [ ] `schemaVersion` 5, `packageFormat` 2 (1-4/other refused), `execution` only `in-process` (declaration, not placement selector); `version` drives assembly version/archive name (no separate `Version` property); `minHostApi` 5; `assembly`/`entry` name real file/type.
- [ ] `requires` typed deps; `after` only hard deps, `afterOptional` ordering hints (same normalized graph); `settings` exactly names read via `ModuleOptions.Setting`; `capabilities` lowercase `domain:name`, actually implemented; no unknown fields.
- [ ] Guest placement opt-in: no `sandbox.grants.json` -> runs in-process with full API; when shipping it is signed capability declaration (not mode/authority). `credentials[]` `http` names `header` + secret-looking manifest `setting` (optional printable-ASCII `prefix`); `launch`/`tool` name secret-looking `setting` + distinct bounded `placeholder`; never literal secret. Guest account launches declare capability in manifest `capabilities`.

Recommended manifest: [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md). Fields/validation: [`references/manifest-schema.md`](references/manifest-schema.md).

## 2. Build the package
```bash
rl module pack <module-dir> --key <private.pem>
rl module pack <module-dir> --rid win-x64 --key <private.pem>
rl module pack <module-dir> --portable --key <private.pem>
rl module pack --from-publish <stage>/modules/<id> --key <private.pem>
rl module pack <module-dir> --output dist --key <private.pem>
```
`--key` falls back to `RL_MODULE_SIGNING_KEY`; launcher verifies staged package via same trust audit before writing archive; no checkout/`jq`/GNU tar needed. Archive root `<id>/` with `module.json` at root; ship only module code/private libraries. Host-owned assemblies (`Re.Module.*`, `Re.Abi`, `Re.Accounts`, `Re.Application`, `Re.Host`, `Re.Kernel`, `Re.Product`, `Re.Platform.Local`, `Re.Cli*`, `Re.Modules`, `Re.Vocab.Core`, `Re.Contracts.*`, Respect, Spectre, Microsoft.Extensions, SkiaSharp, SQLite, native assets, PDB/XML) are stripped. `pack` writes `provenance.json` and refuses while platform contract DLL remains; modules shipping same module-owned library ship identical bytes. Devkit chooses host RID (`win-x64`, `linux-x64`, `osx-arm64`, `osx-x64`); `--rid` cross-publishes; `--portable` omits `--runtime` for local/evaluator. `RL_REQUIRE_SIGNED_MODULES=1` refuses unsigned release archive.
`tools/rook audit` wraps `rl dev audit` (policy/check/pack/verify/registry scorecard); `tools/rook package` wraps `rl module pack`; `dev` wrappers need optional `dev` (`rl module registry install dev`, or build/install `rook-modules` package). Verify: `tools/rook verify artifacts/modules/<id>-<version>.tar.gz --trust-key publisher.pem --trust-mode pinned`.

## 3. Sign, install and update
Trust modes: `permissive` (default; unsigned loads, declared digest/signature verified/fails closed on tamper) and `pinned` (requires `sha256`, `files[]`, `signatureVersion: 6`, canonical descriptor signature from anchored key). Schema 1-4, package formats other than 2 and signature versions 1-5 refused. v6 signs domain-separated canonical JSON (`rook.module.descriptor.v6\n`): publisher, identity/version, entry digest, `minHostApi`, package format 2, schema 5 declarations, normalized deps, platforms, targets, schema refs, routes, exports/imports/scopes/limits, every listed file path/bytes/SHA-256; every regular file except `module.json` listed; manifest `sha256` equals entry file digest; any change needs re-sign. Full payload/keys/revocation: [`references/signing.md`](references/signing.md).
```bash
openssl ecparam -name prime256v1 -genkey -noout -out publisher-private.pem
openssl ec -in publisher-private.pem -pubout -out publisher-public.pem
rl module pack <module-dir> --key publisher-private.pem
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem rl module verify <package-dir-or-archive>
```
`verify` non-executing, never loads assembly; `install`/`update` stage/inspect data-only before commit. Placement after admission is host policy applied equally to official/third-party; unsandboxed grant dangerous (full launcher-user rights, plan/grant/revoke, exact identity/profile, double confirmation, no fallback, ignored by `force-guest`). See [`../../docs/COMPATIBILITY.md`](../../docs/COMPATIBILITY.md).
Local lifecycle: `rl module install ./Acme.Game-0.1.0.tar.gz --replace`; `rl module list --health`; `rl module audit`; `rl module update ./Acme.Game-0.1.1.tar.gz` (previous dir under `.backups/<id>/<timestamp>`, newest 3); `rl module rollback acme`; `rl module remove acme --yes` (refuses if another module requires it). Bundled modules cannot be replaced. `modules.lock.json`/receipts record transaction; `rl module restore` reinstalls exact registry archives, not local-directory installs.

## 4. Child registry, root index and release
Host child registry (`kind: "re.module-registry"`, schema 3) next to packages: `registries/acme/{source.json,modules/acme.json,packages/acme-0.1.0.tar.gz,registry.json}`. Offer fields: `id`, `version` (semver), `kind`, `displayName`, `summary`, `package{url}`, `dependencies[{id,range}]`, `optional`, `default`, `group`, `tags`, `license`, `homepage`, `source`, `minHostApi`. Run gate then build:
```bash
rl module registry check registries/acme --trust-key keys/acme-public.pem
python3 scripts/build-registry.py --dir registries/acme --name "Acme games" --package-base-url https://example.invalid/acme/
```
Check reads every entry, hashes exact archive, extracts with launcher limits, matches manifest id/version/kind/host API/dependency edges, inspects DLL contract major (5), rejects host-owned assemblies/PDB/XML/unreferenced archives, verifies `provenance.json`, requires v6 signature under key; never loads code. `--allow-unsigned` only local draft. Builder computes `package.sha256`, signs with `--key`, validates document fields; check is package-content gate. `source.json`: publisher metadata (`id`, `displayName`, `publisher`, `tier`, `enabled`, `tags`, `homepage`); `tier` (`official`/`community`) descriptive unless root index signs it. Formats: [`references/registry-formats.md`](references/registry-formats.md).
Root index (`kind: "re.module-registry-index"`, schema 2) lists child registries and pins child document SHA-256. Launcher verifies index signature/freshness, then child digest/signature before entries. Community deployment: host HTTPS child+packages; publish root index and set `RL_REGISTRY`/`--registry` + `RL_REGISTRY_TRUST_KEY` (+ `RL_MODULE_TRUST_KEY` for pinned), or point at child under permissive trust (dev only); publish signed revocation if withdrawal needed (`RL_MODULE_REVOCATIONS`; pinned start refuses unusable state); tell users anchor + exact command (no TOFU/key directory; explicit opt-in). Official root index signed by Rook release key; no public third-party submission path (policy, not format limit).
Release constraints: version monotonic (no downgrade/byte change); package URL immutable; signed archive published before entry naming it; revocation deliberate signed document with expiry, not mutable list; never publish private key/token/machine path; official package signed in CI with official key (dev machine never holds it); official release needs green repo gate + workspace train for cross-repo.

## 5. Pre-publish checklist
- [ ] Manifest schema/kind/version/id/catalog/entry/assembly consistent; `rl module verify` passes under intended trust mode; `rl module registry check` passes for every staged archive with publisher key.
- [ ] Clean `RL_MODULES` root installs package; `rl module list --health` healthy; status/show/commands route.
- [ ] Archive has no host-owned DLL, PDB, XML or private key; ungranted third-party exercised in-process; grants-bearing modules/new-migrated official games have guest acceptance + both CI placements where official.
- [ ] Registry entry version/URL/filename agree; child digest/signature verifies; root index pin matches; revocation/expiry fresh.
- [ ] README names trust anchor, install command and placement/trust boundary accurately.

## References
[`references/manifest-schema.md`](references/manifest-schema.md), [`references/signing.md`](references/signing.md), [`references/registry-formats.md`](references/registry-formats.md).
