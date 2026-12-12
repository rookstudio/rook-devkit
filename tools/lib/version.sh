#!/usr/bin/env bash
# tools/rook version
set -euo pipefail

if ! root="$(find_rook_root)"; then root=""; fi
installed_version=""
built=""
built_version=""

if installed_command="$(find_installed_rl)"; then
  installed_version="$(run_soft 15 "$installed_command" --version | head -1)"
  if [[ "$installed_version" == *"module contract 2"* ]]; then
    installed_version+=" (withdrawn; do not target)"
  fi
fi
if [[ -n "$root" && -x "$root/artifacts/rl-publish/rl" ]]; then
  built="$root/artifacts/rl-publish/rl"
  built_version="$(run_soft 15 "$built" --version | head -1)"
fi

printf 'rook-devkit %s\n' "$DEVKIT_VERSION"
printf 'checkout    %s\n' "${root:-not found}"
if [[ -n "$root" ]]; then
  printf 'source      contract %s, package %s\n' \
    "$(source_contract_version "$root" 2>/dev/null || true)" \
    "$(source_package_version "$root" 2>/dev/null || true)"
else
  printf 'source      not checked out (source checkout is required; no supported release)\n'
fi
printf 'installed   %s\n' "${installed_version:-no rl on PATH}"
if [[ -n "$root" ]]; then
  printf 'built       %s\n' "${built_version:-no built rl in the checkout}"
else
  printf 'built       no checkout\n'
fi
