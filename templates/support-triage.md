# Support triage

Use one report per issue. Do not bundle unrelated failures.

## Report

- Date: `{{DATE}}`
- Reporter environment: OS, built `rl --version`, source commit, module id/version
- Command(s) run:
- Expected:
- Actual:
- Reproducible: always / sometimes / once

## Evidence

```text
<exact command and relevant output, with secrets removed>
```

- `rl module list --health`:
- `rl module audit`:
- `rl doctor`:
- `--json` error code and `next`:
- Module root (`RL_MODULES` or default):
- Contract/package line:

## Classification

- [ ] Module author error
- [ ] Platform defect
- [ ] Documentation gap
- [ ] Environment/contract skew
- [ ] External store/client failure
- [ ] Unknown

Cause (one sentence): ...

## Narrow reproduction

- Minimal module set:
- Minimal command:
- Test or fixture that reproduces it:

## Fix / workaround

- Fix:
- Workaround and removal condition:
- Guard (test/check/gate/platform ledger entry):
- Local friction entry (`ROOK-FRICTION.md`) attached: yes/no
- Upstream finding added: yes/no
