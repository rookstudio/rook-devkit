#!/usr/bin/env bash
# tools/rook bench
set -euo pipefail

project=""; explicit_rl=""; source_root=""; profile=""; runs=""
json=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --runs) runs="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook bench <module-dir> [options]

Delegate to the optional native `dev` module:
  rl dev bench <module-dir> [--runs N] [--json]

The native command repeats the isolated launcher run and reports the observed
timings for the module. This wrapper maps options and preserves the native exit
status; it does not implement a second benchmark loop.

  --runs N       Number of runs
  --json         Machine-readable launcher envelope
  --profile DIR  Profile whose launcher/dev module should run the benchmark
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Install the optional `dev` module once:
  rl module registry install dev

Examples:
  tools/rook bench ~/src/Acme.Game --runs 3
  tools/rook bench ~/src/Acme.Game --runs 5 --json
USAGE
      exit 0 ;;
    -*) die "Unknown bench option '$1'." ;;
    *) project="$1"; shift ;;
  esac
done

need_arg "$project" "module directory"
[[ -d "$project" ]] || die "'$project' is not a directory."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."

global=()
[[ -z "$profile" ]] || global=(--profile "$(to_native_path "$profile")")
(( json )) && global+=(--json)
if [[ -n "$profile" ]]; then
  RL_PROFILE="$(to_native_path "$profile")" require_native_dev "$rl" "rl dev bench"
else
  require_native_dev "$rl" "rl dev bench"
fi

native=(dev bench "$(to_native_path "$project")")
[[ -z "$runs" ]] || native+=(--runs "$runs")

status=0
"$rl" --no-color "${global[@]}" "${native[@]}" || status=$?
exit "$status"
