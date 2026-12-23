# Support triage

One report per issue; do not bundle unrelated failures.

## Report
- Date: `{{DATE}}` · Reporter environment: OS, built `rl --version`, source commit, module id/version
- Command(s) run: · Expected: · Actual: · Reproducible: always / sometimes / once

## Evidence
```text
<exact command and relevant output, secrets removed>
```
- `rl module list --health`: · `rl module audit`: · `rl doctor`: · `--json` error code and `next`:
- Module root (`RL_MODULES` or default): · Contract/package line:

## Classification
- [ ] Module author error · [ ] Platform defect · [ ] Documentation gap · [ ] Environment/contract skew · [ ] External store/client failure · [ ] Unknown
- Cause (one sentence): ...

## Narrow reproduction
Minimal module set; minimal command; test/fixture reproducing it.

## Fix / workaround
Fix; workaround and removal condition; guard (test/check/gate/platform ledger entry); local friction entry (`ROOK-FRICTION.md`) attached yes/no; upstream finding added yes/no.
