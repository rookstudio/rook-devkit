---
name: rook-packaging-registry
description: Package, sign, verify and publish a Rook module. Covers manifest rules, signature versions, provenance stripping, deterministic archives, child registries, root index, trust anchors and release constraints.
---

# Packaging and registry

A module is not shipped until its manifest, files, signature and registry entry agree. This skill
turns a built module into a package a user can install under the trust mode you claim.

`rl module pack` is the authoring pipeline: publish, strip host-owned assemblies, write
`provenance.json`, sign version 5, verify the staged package and write an archive with stable
ordering and timestamps. The
official repository scripts remain for CI, but an external author uses the launcher command.

## 1. Manifest review

Before packaging:

- [ ] `id` equals `ILauncherModule.Id`, the directory and the command root.
- [ ] `kind` is `game` or `extension`; a game declares schema 3-or-later `contributes.games`
      matching `AddGame` exactly.
- [ ] `version` drives the assembly version and the archive name. No separate `Version` property.
- [ ] `minHostApi` is 4, the supported source host contract.
- [ ] `assembly` and `entry` name the real file/type.
- [ ] `after` only for hard dependencies; `afterOptional` for ordering.
- [ ] `settings` lists exactly the names read through `ModuleOptions.Setting`.
- [ ] `capabilities` are descriptive, lowercase `domain:name`, and actually implemented.
- [ ] Unknown fields are absent (the reader rejects them).

A recommended game manifest is in `docs/COMPATIBILITY.md`. The exact schema and validation rules
are in [`references/manifest-schema.md`](references/manifest-schema.md).

## 2. Build the package

```bash
# Publish for the host RID, strip, sign, verify and archive.
rl module pack <module-dir> --key <private.pem>

# Cross-publish, or omit the RID for a portable build.
rl module pack <module-dir> --rid win-x64 --key <private.pem>
rl module pack <module-dir> --portable --key <private.pem>

# Re-pack an already published directory without invoking dotnet publish.
rl module pack --from-publish <stage>/modules/<id> --key <private.pem>

# Write the archive somewhere else.
rl module pack <module-dir> --output dist --key <private.pem>
```

`--key` falls back to `RL_MODULE_SIGNING_KEY`. The launcher verifies the staged package through the
same trust audit before it writes the archive. It needs no checkout, `jq` or GNU tar. The official
`package-module.sh` scripts remain for official repositories, but an external author should use the
launcher command.

Rules:

- The archive root is `<id>/`; `module.json` is at its root.
- Ship only the module's own code and private libraries. Host-owned assemblies (`Re.Module.Contracts`,
  `Re.Module.Sdk`, `Re.Abi`, `Re.Accounts`, `Re.Application`, `Re.Host`, `Re.Kernel`, `Re.Product`,
  `Re.Platform.Local`, `Re.Cli*`, `Re.Modules`, `Re.Vocab.Core`, `Re.Contracts.*`, Respect,
  Spectre, Microsoft.Extensions, SkiaSharp, SQLite, native assets, PDB/XML) are stripped.
- `rl module pack` writes `provenance.json` and refuses to continue while a platform contract DLL remains.
- Two modules that ship the same module-owned library must ship identical bytes.
- The devkit chooses the host RID by default (`win-x64`, `linux-x64`, `osx-arm64` or `osx-x64`);
  pass `--rid` to cross-publish and `--portable` to omit `--runtime` for local or evaluator use.
- `RL_REQUIRE_SIGNED_MODULES=1` refuses an unsigned release archive.

`tools/rook audit` is a thin adapter over `rl dev audit`: it prints the native source policy,
check, pack, verify and registry checks from one scorecard. `tools/rook package` is a thin wrapper
over `rl module pack`. The `dev` wrapper commands need the optional native `dev` module; install it
with `rl module registry install dev`, or build and install the `rook-modules` package. Verify a
signed archive with the publisher key:

```bash
tools/rook verify artifacts/modules/<id>-<version>.tar.gz \
  --trust-key publisher.pem --trust-mode pinned
```

## 3. Sign

Trust modes:

| Mode | Source contract-4 line requires |
|---|---|
| `permissive` (default) | Nothing; a present digest/signature is still verified and fails closed on tamper |
| `pinned` | `sha256`, `files[]`, `signatureVersion` 4 (or 5 when `platforms` are declared), a signature from an anchored key |

The pinned requirements above are the only supported release contract. An older contract manifest is
not a target; rebuild against the current SDK package.

Signature versions:

- v1 covers the entry assembly only; accepted outside pinned trust, evidence `signed-entry-only`.
- v2 covers every listed file, not manifest declarations; accepted under permissive, refused under
  pinned.
- v3 covers the manifest declarations the loader acts on (schema, kind, distribution, assembly,
  entry, execution, contract version, `after`, `afterOptional`, settings, capabilities, games,
  command roots) and every listed file.
- v4 adds the normalized `requires` dependency graph; required for pinned trust.
- v5 adds the declared operating-system platforms; required whenever `platforms` is declared.

The canonical text is exact UTF-8 with `\n`, permissions sorted. A single changed declaration or
file requires a re-sign. The full payload is in [`references/signing.md`](references/signing.md).

Use your own P-256 key for a community module:

```bash
openssl ecparam -name prime256v1 -genkey -noout -out publisher-private.pem
openssl ec -in publisher-private.pem -pubout -out publisher-public.pem
rl module pack <module-dir> --key publisher-private.pem
```

Verify before publishing:

```bash
RL_MODULE_TRUST_MODE=pinned RL_MODULE_TRUST_KEY=$PWD/publisher-public.pem \
  rl module verify <package-dir-or-archive>
```

`verify` is non-executing. `install` executes the package's registration code. A package that
passes `verify` can still fail `install` on a wrong entry type.

## 4. Local install and update

```bash
rl module install ./Acme.Game-0.1.0.tar.gz --replace
rl module list --health
rl module audit
rl module update ./Acme.Game-0.1.1.tar.gz
rl module rollback acme
rl module remove acme --yes
```

- `install` stages the package, loads it through the production loader, then moves it to the user
  module root. Bundled modules cannot be replaced.
- `update` retains the previous directory under `.backups/<id>/<timestamp>` (newest 3).
- `remove` refuses if another installed module declares a required `after` dependency on it.
- `modules.lock.json` and receipts record the installed transaction; `rl module restore` can
  reinstall exact registry archives. A local-directory install cannot be restored this way.

## 5. Child registry

A publisher hosts a **child registry** (`kind: "re.module-registry"`, schema 1) next to the
packages:

```text
registries/acme/
  source.json
  modules/acme.json
  packages/acme-0.1.0.tar.gz
  registry.json           # generated, signed
```

`modules/acme.json` is the offer:

```json
{
  "id": "acme",
  "version": "0.1.0",
  "kind": "game",
  "displayName": "Acme",
  "summary": "Acme instances, mods and supervised launch.",
  "package": { "url": "packages/acme-0.1.0.tar.gz" },
  "dependencies": [{ "id": "accounts", "range": ">=1.0.0" }],
  "optional": false,
  "default": true,
  "group": "games",
  "tags": ["steam", "mods"],
  "license": "MPL-2.0",
  "homepage": "https://example.invalid/acme",
  "source": "https://example.invalid/acme-src",
  "minHostApi": 4
}
```

Run the native publication gate before the canonical builder:

```bash
rl module registry check registries/acme \
  --trust-key keys/acme-public.pem
```

It reads every entry, hashes the exact archive, extracts it with the launcher limits, matches the
manifest id/version/kind/host API and `after` edges, inspects every managed DLL for the contract
major, rejects host-owned assemblies, PDB/XML files and unreferenced archives, verifies
`provenance.json`, and requires a version-4 or version-5 signature under the supplied key. It never loads
module code. `--allow-unsigned` is only for a local draft.

Then build:

```bash
python3 scripts/build-registry.py --dir registries/acme --name "Acme games" \
  --package-base-url https://example.invalid/acme/
```

The builder computes `package.sha256`, and signs with `--key` when given. The builder validates the
document fields; `rl module registry check` is the package-content gate.

`source.json` carries publisher metadata (`id`, `displayName`, `publisher`, `tier`, `enabled`,
`tags`, `homepage`). `tier` is `official` or `community`; the field is descriptive unless a root
index you do not control signs it.

Formats: [`references/registry-formats.md`](references/registry-formats.md).

## 6. Root index and trust

A **root index** (`kind: "re.module-registry-index"`, schema 1) lists child registries and pins each
child document's SHA-256. The launcher verifies the index signature and freshness, then each child's
digest and signature before reading entries.

A community deployment:

1. Host the child registry and packages over HTTPS.
2. Either publish a root index and point `RL_REGISTRY`/`--registry` at it, with
   `RL_REGISTRY_TRUST_KEY` set to your public key; or point `--registry` directly at a child
   registry under permissive trust (development only).
3. Publish a signed revocation document if you need withdrawal; `RL_MODULE_REVOCATIONS` points at
   it. A pinned start refuses if the revocation state is unusable.
4. Tell users the trust anchor and the exact command. There is no TOFU or key directory for an
   arbitrary community publisher; a user opts in explicitly.

The official root index is signed by Rook's release key. A third party cannot add an entry to it
without that key; the current process has no public submission path. That is a project policy, not
a technical limit of the registry format.

## 7. Release constraints

- A registry version is monotonic: no downgrade and no byte change under the same version.
- A package URL must be immutable; do not overwrite an archive at the same version.
- A signed archive must be published before the registry entry that names it.
- A revocation entry is a deliberate signed document; it is not a mutable JSON list.
- Never publish a private key, a token or a machine path in a package or registry document.
- An official package is signed in CI with the official key; a developer machine must not hold it.
- An official release also needs a green repository gate and, for cross-repo changes, a green
  workspace train.

## 8. Pre-publish checklist

- [ ] Manifest schema/kind/version/id/catalog/entry/assembly are consistent.
- [ ] `rl module verify` passes under the intended trust mode.
- [ ] `rl module registry check` passes for every staged archive with the publisher key.
- [ ] A clean `RL_MODULES` root installs the package and `rl module list --health` is healthy.
- [ ] The game/extension appears in `rl status`/`rl module show` and its commands route.
- [ ] The archive contains no host-owned DLL, PDB, XML or private key.
- [ ] The registry entry version, package URL and archive filename agree.
- [ ] The child registry digest/signature verifies; the root index pin matches.
- [ ] The revocation/expiry state is fresh enough for the deployment.
- [ ] The README names the trust anchor and install command.

## References

- [`references/manifest-schema.md`](references/manifest-schema.md)
- [`references/signing.md`](references/signing.md)
- [`references/registry-formats.md`](references/registry-formats.md)
