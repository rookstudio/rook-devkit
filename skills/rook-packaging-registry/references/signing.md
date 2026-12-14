# Signing and trust

This reference describes the contract-4 signature model. Source of truth:
`rook/src/Re.Modules/ModuleTrust.cs`, `rook/docs/module-sdk.md`. `rl module pack` applies the same
canonical payload natively.

## What a signature covers

The payload is exact UTF-8 text with `\n` line endings, no BOM. Permissions are sorted ordinally and
comma-joined; an empty list is an empty line. The entry digest is SHA-256 of the `assembly` file.

### Version 1 (or absent `signatureVersion`)

```text
<id>\n<version>\n<sha256>\n<minHostApi>\n<permissions>\n
```

Covers the entry assembly only. Accepted outside pinned trust as `signed-entry-only`.

### Version 2

```text
<id>\n<version>\n<sha256>\n<minHostApi>\n<permissions>\n2\n
<path>\t<sha256>\n...
```

Every file listed in `files`, sorted by ordinal path. Does not cover manifest declarations.
Accepted under permissive trust as whole-file integrity; refused under pinned.

### Version 3

```text
<id>\n<version>\n<sha256>\n<minHostApi>\n<permissions>\n3\n
<schemaVersion>\n
<normalized kind>\n
<normalized distribution>\n
<assembly>\n
<entry>\n
<normalized execution ("in-process" when absent)>\n
<contractVersion or empty>\n
<after joined by ",">\n
<afterOptional joined by ",">\n
<settings sorted, comma-joined>\n
<capabilities sorted, comma-joined>\n
game\t<id>\t<name>\t<store key=value sorted, comma-joined>\t<executable>\t<roots comma-joined>\t<tools comma-joined>\n   (one per game, sorted by id)
commandRoot\t<root>\n   (one per contributed command root, sorted ordinally)
<path>\t<sha256>\n...
```

### Version 4

The version-3 payload, with the signature version line `4`, plus one dependency line per
normalized requirement (from `requires`, `after` and `afterOptional`) before the file lines:

```text
requires\t<id>\t<range or *>\t<optional 0|1>\n   (one per dependency, sorted by id)
```

### Version 5

The version-4 payload, with the signature version line `5`, plus the declared platforms line before
the file lines:

```text
platforms\t<sorted declared operating systems, comma-joined>\n
```

Normalization is trim + lowercase; whitespace-only becomes empty. `sign-module.sh` reproduces this
with `jq`/`printf`. Changing any declaration, the entry assembly or any listed file requires a new
signature.

`signatureVersion` 2/3/4/5 require a non-empty `files` array including the entry assembly. Every listed
path must be relative, contain no `..`, absolute root, backslash, drive/stream separator or NUL,
resolve inside the module directory to a regular file, and match its SHA-256. The manifest `sha256`
must equal the entry's `files` entry. Every regular file under the directory except `module.json`
must be listed; symlinks/reparse points are skipped and refused when listed.

Version 1 must not declare `files` and is accepted only outside pinned trust.

## Trust modes

| Mode | Behavior |
|---|---|
| `permissive` (default) | Unsigned modules load. A declared digest/signature is still verified and fails closed. v1 -> `signed-entry-only`; v2-v5 -> `signed`. |
| `pinned` | Every module requires `sha256` + signature version 4 (version 5 when `platforms` are declared). v1/v2/v3 are refused with a diagnostic explaining what they do not bind. A missing key refuses. |

Evidence recorded per module: `unsigned`, `digest-only`, `signed-entry-only`, `signed`, `revoked`.
The record is derived from verification, not from manifest claims; a manifest that merely contains
a signature string is not `signed`.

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

Document kind `re.module-revocations`, schema 1, `issuedAt`/`expiresAt`, entries
`{id, version?, sha256?, reason}` and a signature. Canonical text:

```text
re.module-revocations\n1\n<issuedAt O-form>\n<expiresAt O-form>\n
<id>\t<version>\t<sha256>\t<reason>\n   (sorted by id, version, sha256, reason)
```

An id-only entry revokes every version; id+version that version; id+sha256 that assembly digest.
The loader matches before `LoadFromAssemblyPath`. A missing, unreadable, badly signed or
expired-beyond-grace list refuses pinned startup instead of silently skipping. Startup and module
load never fetch the feed; only audit/verify/registry install do, and they cache it.

## Signing a package

```bash
openssl ecparam -name prime256v1 -genkey -noout -out publisher-private.pem
openssl ec -in publisher-private.pem -pubout -out publisher-public.pem

<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem        # v5 default
<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem --v4  # no platforms line
<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem --v2  # files only
<rook>/scripts/sign-module.sh <package-dir> publisher-private.pem --v1  # entry only
```

The script computes the entry digest, lists every regular file except `module.json`, writes
`sha256`, `signature`, `signatureAlgorithm`, `signatureVersion` and `files`. Re-run it after any
change.

Verify:

```bash
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module verify ./package-dir-or.tar.gz
```

`verify` does not load the assembly. `install` executes it. Signing is admission control, not a
sandbox.

## Rotation

A rotation keeps the old anchor accepted during a window and signs the new document with the new
key. The launcher supports a primary and an optional previous anchor for update/revocation/module;
registry rotation is staged separately. Do not delete the old public key before every deployment
has the new one.
