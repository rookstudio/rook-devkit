# Gates, baselines and the workspace

## What each gate proves

| Gate | Scope |
|---|---|
| `rook/gate.sh` | Core gate, launcher build (warnings as errors), hermetic tests, zero-skip/per-assembly baseline, template/signing/provenance checks, self-contained `rl` publish/smoke, desktop when Flutter exists |
| `rook-core/gate.sh` | ABI build/tests, approval baselines, contract locks |
| `rook-games/gate.sh` | Every game build/test/package/registry; `--game <id>` one corner |
| `rook-modules/gate.sh` | Modules build/test/package, registry canonical parity, pack supply/index/feed checks, signatures |
| `rook-registry/scripts/verify-packages.sh` | Native package gate: entry/archive agreement, manifest, ABI, provenance, host-owned files, publisher signature |
| `rook/workspace/verify.sh` | Managed repo state, contract locks, friction register, downstream consumer build in seconds |
| `rook/workspace/train.sh` | Every managed repository gate; nightly/release |

Green gate is engineering evidence, not production readiness; skipped desktop or unrun live path is still unverified.

## Baseline and contract-lock rules
`tests/test-baseline.txt` and per-assembly baselines record passed+skipped counts. Never hand-edit baseline/skip count; regenerate with repo script (`scripts/update-test-baseline.sh` in `rook`) and commit separately. New test changes baseline deliberately; removed test must not silently shrink it. Approval tests (`PublicApi.*.txt`, `ApprovedApi/*.txt`) are contract shape; shape change is deliberate with reason, not a test edit.

`contracts.lock.json` records SHA-256 + decision per public package:
```bash
UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests
scripts/contracts.sh update Re.Abi --reason "why the surface changed"
unset UPDATE_API_APPROVALS
./gate.sh
```
Never hand-edit `contracts.lock.json`/`ApprovedApi/*.txt`; `UPDATE_API_APPROVALS` and `RL_UPDATE_SDK_API_BASELINE` must be unset when a gate runs. After freeze, public change also needs ADR, version bump, `ROOK_CONTRACT_CHANGE=1`.

## Parallelism and workspace rules
Never run `dotnet build`/`test` in parallel in one tree (shared `obj/`/`bin/`, MSBuild node reuse make results untrustworthy). Parallel agents get disjoint files; one integration owner per repo reconciles and runs gate at join. Do not run full gate mid-edit; edit, narrow checks, gate once. `main` is compatible train: every managed repo's `main` builds against every other's; managed repo uses `ref: main`, not 40-hex pin (stale pin rejected); `gate`/`workspace` jobs and `merge_group` trigger stay; breaking cross-repo change is additive first, migrate consumers, remove later; workaround/escaped bug gets friction entry + guard.

## Choosing cheapest check
Rename/move/import/signature with no behavior -> project build/typecheck (one test file if exists); behavior change -> tests exercising it and callers; new contract/capability -> conformance + host journey + approval/lock update; package/signing -> `rl module verify` under intended trust; cross-repo contract -> `workspace/verify.sh`, then owning gate. Do not run whole suite when narrower test answers; never claim unrun gate. Reporting a green claim names exact command, exit code, scope (one game/repo/workspace), and any skipped rung with reason.
