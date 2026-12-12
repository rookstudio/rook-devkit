#!/usr/bin/env bash
# tools/rook version
set -euo pipefail

if ! root="$(find_rook_root)"; then root=""; fi
installed_version=""
built=""
built_version=""

if [[ -n "$root" ]] && built="$(find_built_rl "$root" 2>/dev/null)"; then
  built_version="$(run_soft 15 "$built" --version | head -1)"
fi
if installed_command="$(find_installed_rl)"; then
  installed_version="$(run_soft 15 "$installed_command" --version | head -1)"
  if [[ "$installed_version" == *"module contract 2"* ]]; then
    installed_version+=" (unsupported contract 2"
    [[ -n "$built_version" ]] && installed_version+="; ignored, built launcher selected"
    installed_version+=")"
  fi
fi

printf 'rook-devkit %s\n' "$DEVKIT_VERSION"
printf 'launcher    %s\n' "${installed_version:-not found; install the current Rook release}"
if [[ -n "$root" ]]; then
  printf 'checkout    %s\n' "$root"
  printf 'source      contract %s, package %s\n' \
    "$(source_contract_version "$root" 2>/dev/null || true)" \
    "$(source_package_version "$root" 2>/dev/null || true)"
  printf 'built       %s\n' "${built_version:-no built rl in the checkout}"
else
  printf 'checkout    not found (only needed for platform work)\n'
fi
