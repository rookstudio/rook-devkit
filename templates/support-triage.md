# Support triage

Use one report per issue. Do not bundle unrelated failures.

## Report

- Date: `{{DATE}}`
- Reporter environment: OS, `rl --version`, module id/version, source or release line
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
- Guard (test/check/gate/friction entry):
- Upstream finding added: yes/no
