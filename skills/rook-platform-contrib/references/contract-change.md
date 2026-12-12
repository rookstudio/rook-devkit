# Contract change procedure

Use this when a change reaches `Re.Module.Contracts`, `Re.Module.Sdk`, `Re.Abi`, a kernel contract or
any public approval baseline. It is a deliberate path, not a refactor.

## Which kind of change is it?

| Change | Contract version | ADR | Lock/baseline |
|---|---|---|---|
| Host implementation, no public surface | No | No | No |
| New additive public member on an existing contract | Usually no for the assembly stamp; yes if the module entry surface changes | Yes if it is a decision | Yes |
| Module entry/lifecycle surface change | `ModuleContract.Version` +1 | Yes | Yes + module rebuild |
| Manifest field/format change | New schema version | Yes | Yes |
| Kernel/ABI shape change | Per `rook-core` versioning | Yes | Yes |

The assembly stamp is the binary admission gate. The package version is not a runtime selector.

## Procedure

### 1. Decide and record

Write the ADR in the owning repository (`rook-core/docs/adr/...` or `rook/docs/adr/...`). State:

- the surface and why it must change;
- the compatibility impact (which modules rebuild);
- the migration path for first-party consumers;
- the guard test that prevents accidental drift.

### 2. Change the surface

- Prefer additive.
- Keep contract packages interfaces/records/static points only; no implementation.
- Keep the direction rule and game-free base.
- Add tests for the new member, its refusal paths and the old behavior.

### 3. Regenerate the approval baseline

```bash
UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests
unset UPDATE_API_APPROVALS
```

For the SDK package baselines, the variable is `RL_UPDATE_SDK_API_BASELINE=1` for one test run. Never
leave either set when a gate runs; the gate refuses.

### 4. Update the lock with a reason

```bash
scripts/contracts.sh update Re.Abi --reason "why the surface changed"
```

The lock records the approved file digest and the decision. Editing the lock or the approved file
by hand is rejected: the gate compares both.

### 5. Prove

```bash
./gate.sh
cd .. && ./workspace/verify.sh
```

The workspace job requires the lock diff in the same pull request; an approval-only change is red.
A downstream consumer is built against the current upstream `main`; a breaking change needs the
additive/migrate/remove sequence, not a pin.

### 6. Migrate consumers

- `rook-games` and `rook-modules` modules rebuild against the new contract.
- Update the scaffold (`ModuleTemplate.Manifest`) and the SDK sample.
- Update `docs/module-sdk.md`, the devkit compatibility table and the affected skill.
- Add a friction entry if the migration exposed a workaround.

### 7. Remove the old surface later

Only after no consumer references it. A temporary shim is acceptable when it is named and has a
removal condition. Do not keep an alias forever.

## Frozen mode

After `workspace/freeze-contracts.sh`:

1. A public-surface change needs an ADR in the same repository and the same pull request.
2. The contract version in the lock must rise.
3. `ROOK_CONTRACT_CHANGE=1` is required when updating the lock.
4. The workspace job verifies the ADR exists, is part of the diff, and the version rose.

There is no unfreeze command. Reopening a frozen surface is an incident.

## SDK package release

- `Re.Module.Contracts` and `Re.Module.Sdk` release together at the package version.
- `ModuleContract.Version` is the host API generation (3 today), not the package version.
- `.github/workflows/sdk-release.yml` gates, packs and publishes from an `sdk-vX.Y.Z` tag with
  NuGet Trusted Publishing.
- `scripts/pack-sdk.sh` builds the same feed locally; `scripts/check-sdk-consumer.sh` compiles a
  consumer against it with a fresh cache.
- A package release does not change the assembly stamp unless the module entry surface changed.

## Review questions

- Does the change require every module to rebuild? If yes, say so in the ADR and release notes.
- Is the old behavior still testable, or did the test move with the implementation?
- Did the scaffold and sample move in the same change?
- Is the compatibility table in the devkit updated?
- Is the lock diff accompanied by its reason and ADR?
- Did a downstream consumer build against the new surface?
