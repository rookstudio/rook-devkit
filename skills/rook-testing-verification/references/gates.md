# Gates, baselines and the workspace

## What each gate proves

| Gate | Scope |
|---|---|
| `rook/gate.sh` | Rook Core gate, launcher build with warnings as errors, hermetic tests, zero-skip and per-assembly baseline, module template/signing/provenance checks, self-contained `rl` publish and smoke without a system runtime, desktop when Flutter exists |
| `rook-core/gate.sh` | ABI build/tests, approval baselines, contract locks |
| `rook-games/gate.sh` | Every game build/test/package/registry; `--game <id>` for one corner |
| `rook-modules/gate.sh` | Modules build/test/package, registry canonical parity, pack supply/index/feed checks, signatures |
| `rook-registry/scripts/verify-packages.sh` | Native package gate: entry/archive agreement, manifest, ABI, provenance, host-owned files and publisher signature |
| `rook/workspace/verify.sh` | Managed repo state, contract locks, friction register, downstream consumer build in seconds |
| `rook/workspace/train.sh` | Every managed repository gate; nightly and release equivalent |

A green gate is engineering evidence, not a production-readiness claim. A skipped desktop step or a
live path that was not run is still unverified.

## Baseline rules

- `tests/test-baseline.txt` (and per-assembly baselines) record passed+skipped counts.
- Never hand-edit a baseline or a skip count. Regenerate with the repository's script
  (`scripts/update-test-baseline.sh` in `rook`) and commit it as its own change.
- A new test changes the baseline deliberately; a removed test must not silently shrink it.
- Approval tests (`PublicApi.*.txt`, `ApprovedApi/*.txt`) are the contract shape. A shape change is
  a deliberate decision with a reason, not a test edit.

## Contract locks

`contracts.lock.json` records a SHA-256 and a decision for each public package. The flow in
stabilizing mode:

```bash
UPDATE_API_APPROVALS=1 dotnet test tests/Re.Abi.ApprovalTests
scripts/contracts.sh update Re.Abi --reason "why the surface changed"
unset UPDATE_API_APPROVALS
./gate.sh
```

Never edit `contracts.lock.json` or an `ApprovedApi/*.txt` baseline by hand. `UPDATE_API_APPROVALS`
and `RL_UPDATE_SDK_API_BASELINE` must not be set when a gate runs. After a freeze, a public change
also needs an ADR, a version bump and `ROOK_CONTRACT_CHANGE=1`.

## Parallelism and shared output

- Never run `dotnet build` or `dotnet test` in parallel in the same tree. Shared `obj/`/`bin/` and
  MSBuild node reuse make every result untrustworthy.
- Parallel agents get disjoint files. One integration owner per repository reconciles the final
  tree and runs the gate at the join.
- Do not run a full gate mid-edit. Edit first, then the narrow checks, then the gate once.

## Workspace rules that affect a module author

- `main` is a compatible train: every managed repo's `main` builds against every other's `main`.
- A managed repository uses `ref: main`, not a 40-hex pin. A stale pin is rejected.
- The `gate` and `workspace` jobs and the `merge_group` trigger must stay.
- A breaking cross-repo change is additive first, migrate consumers, remove later.
- A workaround or an escaped bug gets a friction entry with a guard.

## Choosing the cheapest check

| Change | Check |
|---|---|
| Rename/move/import/signature, no behavior | The project's build/typecheck; one test file if one exists |
| Behavior change | The tests that exercise it and its callers |
| New contract/capability | Conformance + host journey + approval/lock update |
| Package/signing | `rl module verify` under the intended trust mode |
| Cross-repo contract | `workspace/verify.sh`, then the owning gate |

Do not run the whole suite when a narrower test answers the question. Do not claim a gate you did
not run.

## Reporting

A green claim names:

1. the exact command;
2. the exit code;
3. the scope (one game, one repo, workspace);
4. anything skipped, with the reason.

"The gate is green" without the command and scope is a guess.
