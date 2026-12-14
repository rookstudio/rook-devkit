#!/usr/bin/env bash
# tools/rook compat
set -euo pipefail

project=""; explicit_rl=""; source_root=""; profile=""; json=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook compat <module-dir|archive> [options]

Delegate to the optional native `dev` module:
  rl dev compat <path>

The check is static: it compares the manifest with the running host's module
contract, schema range, minHostApi, execution mode and current platform. It
never loads the assembly. A manifest contractVersion mismatch is a warning;
an unsupported host API, schema, execution mode or platform exits non-zero.

  --profile DIR  Profile whose launcher/dev module should run the check
  --json         Machine-readable launcher envelope
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Install the optional `dev` module once:
  rl module registry install dev

Examples:
  tools/rook compat ~/src/Acme.Game
  tools/rook compat ./artifacts/modules/acme-game-1.0.0.tar.gz --json
USAGE
      exit 0 ;;
    -*) die "Unknown compat option '$1'." ;;
    *) project="$1"; shift ;;
  esac
done

need_arg "$project" "module directory or package"
[[ -e "$project" ]] || die "'$project' does not exist."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
if [[ -n "$profile" ]]; then
  RL_PROFILE="$(to_native_path "$profile")" require_native_dev "$rl" "rl dev compat"
else
  require_native_dev "$rl" "rl dev compat"
fi

global=()
[[ -z "$profile" ]] || global+=(--profile "$(to_native_path "$profile")")
(( json )) && global+=(--json)
"$rl" --no-color "${global[@]}" dev compat "$(to_native_path "$project")"
