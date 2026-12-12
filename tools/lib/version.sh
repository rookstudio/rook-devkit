#!/usr/bin/env bash
# tools/rook version
set -euo pipefail

root="$(find_rook_root)"
installed_version=""
built=""
built_version=""

if have rl; then
  installed_version="$(run_soft 15 rl --version | head -1)"
fi
if [[ -n "$root" && -x "$root/artifacts/rl-publish/rl" ]]; then
  built="$root/artifacts/rl-publish/rl"
  built_version="$(run_soft 15 "$built" --version | head -1)"
fi

printf 'rook-devkit %s\n' "$DEVKIT_VERSION"
printf 'checkout    %s\n' "${root:-not found}"
printf 'source      contract %s, package %s\n' \
  "$(source_contract_version "$root" 2>/dev/null || true)" \
  "$(source_package_version "$root" 2>/dev/null || true)"
printf 'installed   %s\n' "${installed_version:-no rl on PATH}"
printf 'built       %s\n' "${built_version:-no built rl in the checkout}"
