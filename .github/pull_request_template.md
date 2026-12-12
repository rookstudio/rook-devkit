## Change

What fact or path changed, and why.

## Verification

- [ ] `./tests/check.sh` passes, or the PR names the missing checkout and the skip reason.
- [ ] `ROOK_ROOT=<checkout> ./tests/platform.sh` passes when tools or scaffold guidance changed.
- [ ] Windows path changed: `./tests/windows.ps1` passes under PowerShell with Git for Windows.
- [ ] Skill paths and commands were checked against a checkout, not guessed.
- [ ] `docs/COMPATIBILITY.md` and the affected skill changed together when a contract moved.
- [ ] New authoring behavior is proved by `rl module check` / `rl module pack` and the platform smoke.

## Risks

What can drift, and which test catches it?
