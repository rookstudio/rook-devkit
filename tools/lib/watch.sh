#!/usr/bin/env bash
# tools/rook watch
set -euo pipefail

project=""; explicit_rl=""; source_root=""; profile=""; interval=""; max_runs=""
once=0; command=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --once) once=1; shift ;;
    --command) command="${2:-}"; shift 2 ;;
    --interval) interval="${2:-}"; shift 2 ;;
    --max-runs) max_runs="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook watch <module-dir> [options]

Delegate to the optional native `dev` module:
  rl dev watch <module-dir> [--once] [--command test|check|audit] [--interval N] [--max-runs N]

The native command runs the selected development gate now and reruns it after
source changes. This wrapper maps options and preserves the native exit status;
it carries no watch loop of its own.

  --once            Run one iteration and exit
  --command CMD     Gate to rerun: test (default), check or audit
  --interval N      Poll interval in seconds, 1..60
  --max-runs N      Stop after N runs, 0 = unlimited
  --profile DIR     Profile whose launcher/dev module should run the watch
  --rl PATH         Contract-3 launcher (default: built source, then installed rl)
  --source ROOT     Optional Rook checkout used to find a built launcher

Install the optional `dev` module once:
  rl module registry install dev

Examples:
  tools/rook watch ~/src/Acme.Game --once
  tools/rook watch ~/src/Acme.Game --command check --interval 2 --max-runs 5
USAGE
      exit 0 ;;
    -*) die "Unknown watch option '$1'." ;;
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
if [[ -n "$profile" ]]; then
  RL_PROFILE="$(to_native_path "$profile")" require_native_dev "$rl" "rl dev watch"
else
  require_native_dev "$rl" "rl dev watch"
fi

native=(dev watch "$(to_native_path "$project")")
(( once )) && native+=(--once)
[[ -z "$command" ]] || native+=(--command "$command")
[[ -z "$interval" ]] || native+=(--interval "$interval")
[[ -z "$max_runs" ]] || native+=(--max-runs "$max_runs")

status=0
"$rl" --no-color "${global[@]}" "${native[@]}" || status=$?
exit "$status"
