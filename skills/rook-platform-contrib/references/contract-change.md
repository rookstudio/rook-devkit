# Contract change procedure

Use when a change reaches `Re.Module.Contracts`, `Re.Module.Sdk`, `Re.Abi`, a kernel contract or any public approval baseline. Deliberate path, not a refactor.

## Which kind of change?

| Change | Contract version | ADR | Lock/baseline |
|---|---|---|---|
| Host implementation, no public surface | No | No | No |
| New additive public member on existing contract | Usually no for assembly stamp; yes if module entry surface changes | Yes if a decision | Yes |
| Module entry/lifecycle surface change | `ModuleContract.Version` +1 | Yes | Yes + module rebuild |
| Manifest field/format change | New schema version | Yes | Yes |
| Kernel/ABI shape change | Per `rook-core` versioning | Yes | Yes |

Assembly stamp is the binary admission gate; package version is not a runtime selector.

## Procedure
1. **Decide and record.** ADR in owning repo (`rook-core/docs/adr/...` or `rook/docs/adr/...`): surface and why it must change; compatibility impact (which modules rebuild); migration path for first-party consumers; guard test preventing drift.
2. **Change surface.** Prefer additive; contract packages interfaces/records/static points only, no implementation; keep direction rule and game-free base; tests for new member, refusal paths, old behavior.
3. **Regenerate approval baseline.** `UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests`, then `unset UPDATE_API_APPROVALS`. For SDK package baselines use `RL_UPDATE_SDK_API_BASELINE=1` for one test run. Never leave either set when a gate runs; the gate refuses.
4. **Update lock with reason.** `scripts/contracts.sh update Re.Abi --reason "why the surface changed"`. Lock records approved file digest + decision; hand-editing lock/approved file is rejected; gate compares both.
5. **Prove.** `./gate.sh` then `cd .. && ./workspace/verify.sh`. Workspace job requires lock diff in same PR; approval-only change is red. Downstream consumer builds against current upstream `main`; breaking change needs additive/migrate/remove, not a pin.
6. **Migrate consumers.** `rook-games`/`rook-modules` rebuild; update scaffold (`ModuleTemplate.Manifest`), SDK sample, `docs/module-sdk.md`, devkit compatibility table, affected skill; add friction entry if migration exposed workaround.
7. **Remove old surface later** after no consumer references it. Temporary shim is acceptable when named with removal condition; no permanent alias.

## Frozen mode
After `workspace/freeze-contracts.sh`: public-surface change needs ADR in same repo and PR; contract version in lock must rise; `ROOK_CONTRACT_CHANGE=1` required when updating lock; workspace job verifies ADR exists in diff and version rose. No unfreeze command; reopening frozen surface is an incident.

## SDK package release
`Re.Module.Contracts` and `Re.Module.Sdk` release together at package version. `ModuleContract.Version` is host API generation (`5` today), not package version. `.github/workflows/sdk-release.yml` gates, packs and publishes from `sdk-vX.Y.Z` tag with NuGet Trusted Publishing. `scripts/pack-sdk.sh` builds same feed locally; `scripts/check-sdk-consumer.sh` compiles consumer against it with fresh cache. Package release does not change assembly stamp unless module entry surface changed.

## Review questions
Does every module rebuild? If yes, say so in ADR/release notes. Is old behavior still testable? Did scaffold/sample move same change? Is devkit compatibility table updated? Is lock diff accompanied by reason + ADR? Did downstream consumer build against new surface?
