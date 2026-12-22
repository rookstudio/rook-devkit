# Signing and trust

This reference describes the contract-5 signature model. Source of truth:
`rook/src/Re.Modules/ModuleTrust.cs`, `rook/src/Re.Modules/CanonicalModuleDescriptor.cs`,
`rook/docs/module-sdk.md`. `rl module pack` applies the same canonical payload natively.

## What a signature covers

Signature version **6** is the only accepted signature. It signs the domain-separated canonical
JSON descriptor (`rook.module.descriptor.v6\n`) emitted by `ModuleDescriptorCanonical`. It binds the
publisher, module identity and version, entry assembly digest, `minHostApi`, package format 2, the
schema 5 declarations (kind, distribution, assembly, entry, execution, contract version, ordering,
normalized dependencies, settings, capabilities, platforms, games and command roots), targets,
schema references/digests, routes, exports/imports/scopes/limits, descriptor limits and every
covered file path, byte size and SHA-256.

Versions 1-5 used line-oriented text payloads and are refused. Schema 1-4 manifests and package
formats other than 2 are also refused. Every listed file path must be relative and safe, resolve
inside the package directory to a regular file, and match its declared size and digest. Every
regular file except `module.json` must be listed. The manifest `sha256` must equal the entry file's
digest.

Verification records `unsigned`, `digest-only`, `signed` or `revoked`. A valid version-6 signature
over the complete file list and declarations records `signed`. `rl module list` and `module audit`
report verified evidence without loading module code; a manifest that merely declares a signature
is not labelled signed until its digest and signature verify.

## Trust modes

| Mode | Behavior |
|---|---|
| `permissive` (default) | Unsigned modules load. A declared digest/signature is still verified and fails closed. A verified v6 signature records `signed`. |
| `pinned` | Every module requires `sha256` plus signature version 6 from an anchored key. Versions 1-5 are refused. A missing key refuses. |

Evidence recorded per module: `unsigned`, `digest-only`, `signed`, `revoked`. The record is derived
from verification, not from manifest claims; a manifest that merely contains a signature string is
not `signed`.

## Keys and environment

| Variable | Effect |
|---|---|
| `RL_MODULE_TRUST_MODE` | `permissive` / `pinned` |
| `RL_MODULE_TRUST_KEY` | a public key PEM path |
| `RL_MODULE_TRUST_KEYS` | ordered set, `id=path` separated by `;` (or `:` before another `id=`) |
| `RL_MODULE_REVOCATIONS` | local signed revocation document (wins over URL) |
| `RL_MODULE_REVOCATIONS_URL` | override feed URL (no mirror added) |
| `RL_MODULE_REVOCATION_GRACE_DAYS` | offline grace, default 30 |
| `RL_REVOCATION_TRUST_KEY` / `RL_REVOCATION_PREVIOUS_TRUST_KEY` | revocation anchors |
| `RL_MODULE_SIGNING_KEY` | publisher key used by packaging scripts |
| `RL_REQUIRE_SIGNED_MODULES=1` | packaging refuses an unsigned release |
| `RL_RELEASE_SIGNING=1` | allows an official key outside GitHub Actions |

A PEM must be a public key and P-256. A private-key PEM is refused. The official private keys never
enter a checkout.

## Revocation

Revocation uses a signed, schema-2 per-domain document configured by path or fetched from the
official feed with a 15-minute cache. The loader matches id, version and assembly digest before
assembly admission; a missing, unreadable, badly signed or expired-beyond-grace document refuses
pinned startup. Schema-1 line-oriented documents are refused. Startup and module load never fetch
the feed; only audit, verify and registry install do. See `rook/docs/module-sdk.md` and
`rook/docs/security.md` for the canonical encoding, watermark rules and rotation anchors.

## Signing a package

```bash
openssl ecparam -name prime256v1 -genkey -noout -out publisher-private.pem
openssl ec -in publisher-private.pem -pubout -out publisher-public.pem

rl module pack <module-dir> --key publisher-private.pem
# or re-sign an existing package directory with the launcher script:
<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem
```

`scripts/sign-module.sh` accepts only `--v6`; `--v1` through `--v5` are refused. The script computes
the entry digest, lists every regular file except `module.json` with its byte size and SHA-256, and
writes `sha256`, `signature`, `signatureAlgorithm`, `signatureVersion: 6` and `files`. Re-run it
after any change.

Verify:

```bash
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module verify ./package-dir-or.tar.gz
```

`verify` does not load the assembly or execute module code. `install`/`update` also inspect packages
data-only before committing; no package code executes during the mutation. The package signature
binds every listed file, including `sandbox.grants.json` when present. `sandbox.grants.json` is a
signed capability declaration for guest execution, not a module-selected mode; host consent,
admission and placement decide use. The next launcher startup places an admitted module by host
policy (`modules.placement` / `RL_MODULE_PLACEMENT`): publisher/third-party registry modules are
guest-only by default, with an explicit per-module unsandboxed grant (CLI/API/backend; desktop UI
pending) as the sole exception outside `force-guest`, which ignores every grant and fails closed.
Official modules follow `official-guest` (default: official with grants -> guest, official without
grants -> in-process; a valid unsandboxed grant overrides guest placement for that exact identity),
`official-in-process` (official trusted fast path even with grants; a valid unsandboxed grant also
authorizes an eligible publisher/third-party registry module) or `force-guest` (all official and
publisher-registry modules guest; missing grants refused with no in-process fallback; grants
ignored). Protected release members stay in-process and are not grant-eligible; guest placement is
Linux x86-64 only. On platforms without a guest runtime, official add-ons resolve in-process under
`official-guest` while publisher/third-party modules require a valid unsandboxed grant or refuse
with `module.placement.guest-unavailable`. Official packages are
accepted with or without grants; official packages without grants are transitional in-process only
(not `force-guest` eligible); new/migrated official games ship signed grants and pass guest
acceptance. Signing is admission control, not a sandbox: an unsandboxed in-process module has full
launcher-user rights and its grant is bound to exact module identity/profile, requires double
confirmation, is invalidated by any update/identity change and has no guest-failure fallback.

## Rotation

A rotation keeps the old anchor accepted during a window and signs the new document with the new
key. The launcher supports a primary and an optional previous anchor for update/revocation/module;
registry rotation is staged separately. Do not delete the old public key before every deployment
has the new one.
