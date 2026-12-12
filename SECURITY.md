# Security policy

## Reporting

Do not open a public issue for a vulnerability. Use GitHub's private vulnerability reporting
("Security" -> "Advisories" -> "Report a vulnerability") on this repository.

Include the devkit version (`./tools/rook version`, or `.\tools\rook.ps1 version` on Windows),
the command, the platform line (`./tools/rook doctor`), the observed result and the smallest
reproduction. Never include a private
key, session token, account cookie, Steam ticket or a full module archive that contains one.

## Scope

The devkit is shell, Markdown and templates; it does not ship or run a launcher. A vulnerability in
`rook`, `rook-core`, `rook-games` or `rook-modules` belongs in that repository. A devkit issue is
wrong guidance that makes a user run an unsafe command, a tool that writes outside its target, or a
skill that recommends storing a secret in arguments, environment, facts or logs.

## Supported versions

The latest `VERSION` on `main` and the latest `v*` release. Older guidance is not patched; update
the devkit and reinstall the skills.
