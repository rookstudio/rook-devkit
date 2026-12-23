# Signing and trust

Contract-5 signature model. Source of truth: `rook/src/Re.Modules/ModuleTrust.cs`, `CanonicalModuleDescriptor.cs`, `rook/docs/module-sdk.md`. `rl module pack` applies same canonical payload natively.

## What a signature covers
Signature version **6** is the only accepted signature; signs domain-separated canonical JSON (`rook.module.descriptor.v6\n`) emitted by `ModuleDescriptorCanonical`. Binds publisher, identity/version, entry assembly digest, `minHostApi`, package format 2, schema 5 declarations (kind, distribution, assembly, entry, execution, contract version, ordering, normalized deps, settings, capabilities, platforms, games, command roots), targets, schema references/digests, routes, exports/imports/scopes/limits, descriptor limits and every covered file path/bytes/SHA-256. Versions 1-5 used line-oriented text payloads and are refused; schema 1-4 and package formats other than 2 refused. Every listed path relative/safe, resolves inside package to regular file matching size/digest; every regular file except `module.json` listed; manifest `sha256` equals entry file digest. Verification records `unsigned`, `digest-only`, `signed` or `revoked`; `signed` only after complete v6 verification, not manifest claim. `rl module list`/`module audit` report verified evidence without loading code.

## Trust modes
- `permissive` (default): unsigned loads; declared digest/signature still verified and fails closed; verified v6 records `signed`.
- `pinned`: requires `sha256` + v6 signature from anchored key; versions 1-5 refused; missing key refuses.

## Keys and environment
`RL_MODULE_TRUST_MODE` (`permissive`/`pinned`); `RL_MODULE_TRUST_KEY` (public key PEM path); `RL_MODULE_TRUST_KEYS` (ordered set `id=path` separated by `;`, or `:` before another `id=`); `RL_MODULE_REVOCATIONS` (local signed revocation document, wins over URL); `RL_MODULE_REVOCATIONS_URL` (feed URL override, no mirror added); `RL_MODULE_REVOCATION_GRACE_DAYS` (offline grace, default 30); `RL_REVOCATION_TRUST_KEY`/`RL_REVOCATION_PREVIOUS_TRUST_KEY` (revocation anchors); `RL_MODULE_SIGNING_KEY` (publisher key for packaging scripts); `RL_REQUIRE_SIGNED_MODULES=1` (refuse unsigned release); `RL_RELEASE_SIGNING=1` (allow official key outside GitHub Actions). PEM must be public P-256; private-key PEM refused. Official private keys never enter a checkout.

## Revocation
Signed schema-2 per-domain document configured by path or fetched from official feed with 15-minute cache. Loader matches id/version/assembly digest before assembly admission; missing/unreadable/badly signed/expired-beyond-grace document refuses pinned startup. Schema-1 line documents refused. Startup/module load never fetch; only audit/verify/registry install do. Canonical encoding/watermark/rotation anchors: `rook/docs/module-sdk.md`, `rook/docs/security.md`.

## Signing and verifying
```bash
openssl ecparam -name prime256v1 -genkey -noout -out publisher-private.pem
openssl ec -in publisher-private.pem -pubout -out publisher-public.pem
rl module pack <module-dir> --key publisher-private.pem
# or re-sign existing package dir:
<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem rl module verify ./package-dir-or.tar.gz
```
`sign-module.sh` accepts only `--v6` (`--v1`..`--v5` refused); computes entry digest, lists every regular file except `module.json` with bytes/SHA-256, writes `sha256`, `signature`, `signatureAlgorithm`, `signatureVersion: 6`, `files`; re-run after any change. `verify`/`install`/`update` inspect data-only and never load/execute module code. Signature binds every listed file including `sandbox.grants.json` when present. Placement after admission is host policy; grants/placement/guest rules and trust boundaries: [`../../../docs/COMPATIBILITY.md`](../../../docs/COMPATIBILITY.md). Signing is admission control, not a sandbox: unsandboxed in-process module has full launcher-user rights; grant bound to exact identity/profile, requires double confirmation, invalidated by update/identity change, no guest-failure fallback.

## Rotation
Keep old anchor accepted during window and sign new document with new key. Launcher supports primary + optional previous anchor for update/revocation/module; registry rotation staged separately. Do not delete old public key before every deployment has new one.
