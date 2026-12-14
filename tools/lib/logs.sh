#!/usr/bin/env bash
# tools/rook logs
set -euo pipefail

explicit_rl=""; source_root=""; profile=""; tail=""; daemon=0; sessions=0; json=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --tail) tail="${2:-}"; shift 2 ;;
    --daemon) daemon=1; shift ;;
    --sessions) sessions=1; shift ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook logs [options]

Delegate to the optional native `dev` module:
  rl dev logs [--tail N] [--daemon] [--sessions]

Read-only profile logs. The default shows the last 100 lines of daemon.log.
A missing log is a successful, explicit "no log" result. Paths outside the
profile runtime root are never read.

  --profile DIR  Profile whose runtime logs should be read
  --tail N       Daemon lines, 1..2000 (default 100)
  --daemon       Select the daemon log
  --sessions     List process session logs (id, size, last write)
  --json         Machine-readable launcher envelope
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Install the optional `dev` module once:
  rl module registry install dev

Examples:
  tools/rook logs --profile /tmp/rook-dev
  tools/rook logs --profile /tmp/rook-dev --tail 200
  tools/rook logs --profile /tmp/rook-dev --sessions
USAGE
      exit 0 ;;
    -*) die "Unknown logs option '$1'." ;;
    *) die "logs takes no positional arguments; got '$1'." ;;
  esac
done

if [[ -n "$tail" && ! "$tail" =~ ^[0-9]+$ ]]; then
  die "--tail must be an integer."
fi
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
if [[ -n "$profile" ]]; then
  RL_PROFILE="$(to_native_path "$profile")" require_native_dev "$rl" "rl dev logs"
else
  require_native_dev "$rl" "rl dev logs"
fi

global=()
[[ -z "$profile" ]] || global+=(--profile "$(to_native_path "$profile")")
(( json )) && global+=(--json)
native=(dev logs)
[[ -z "$tail" ]] || native+=(--tail "$tail")
(( daemon )) && native+=(--daemon)
(( sessions )) && native+=(--sessions)
"$rl" --no-color "${global[@]}" "${native[@]}"
