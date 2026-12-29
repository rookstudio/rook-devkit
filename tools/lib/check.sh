#!/usr/bin/env bash
# tools/rook check
set -euo pipefail

path=""; tests=0; load=0; json=0; explicit_rl=""; source_root=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tests) tests=1; shift ;;
    --load) load=1; shift ;;
    --json) json=1; shift ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook check <module-dir> [options]

Delegates to the module-contract launcher:
  rl module check <module-dir> [--tests] [--load]

  --tests       Build and run the module tests
  --load        Perform the structural entry metadata check; no assembly is loaded
  --json        Machine output
  --rl PATH     Contract-5 launcher (default: built source, then installed rl)

This is the source gate. `tools/rook verify` is the package gate and
`tools/rook package` writes the signed archive.
USAGE
      exit 0 ;;
    -*) die "Unknown check option '$1'." ;;
    *) path="$1"; shift ;;
  esac
done

need_arg "$path" "module directory"
[[ -d "$path" ]] || die "'$path' is not a directory."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, or pass --rl <path>."

args=(module check "$(to_native_path "$path")")
(( tests )) && args+=(--tests)
(( load )) && args+=(--load)
(( json )) && args+=(--json)

clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-check-modules.XXXXXX")"
trap 'rm -rf "$clean"' EXIT
status=0
RL_MODULES="$(to_native_path "$clean")" "$rl" "${args[@]}" || status=$?
exit "$status"
