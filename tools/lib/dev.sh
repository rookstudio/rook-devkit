#!/usr/bin/env bash
# tools/rook dev
set -euo pipefail

dir=""; explicit_rl=""; source_root=""; profile=""
tests=0; keep=0; json=0; install=0; ephemeral=0; no_fixtures=0
args=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --tests) tests=1; shift ;;
    --keep) keep=1; shift ;;
    --json) json=1; shift ;;
    --install) install=1; shift ;;
    --ephemeral) ephemeral=1; shift ;;
    --no-fixtures) no_fixtures=1; shift ;;
    --)
      shift
      args=("$@")
      break
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook dev <module-dir|archive> [options] [-- <rl arguments>]

Delegate to `rl dev run`: pack the module (or accept an archive), stage it beside
the launcher's bundled modules, and run a nested launcher against that isolated
root. The user's installed module root is never touched. Arguments after `--` go
to the nested launcher (default: commands).

  --tests        Run the module test project before packing
  --install      Install the packed module into the isolated profile
  --ephemeral    Use a temporary profile instead of the active product data
  --no-fixtures  Do not copy the installed dev fixture module
  --profile DIR  Isolated profile for the run (default: RL_PROFILE, or a temporary profile)
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher
  --json         Pass --json to the nested launcher
  --keep         Keep the temporary root and print its path
  -- <args>      Nested launcher arguments; default: commands

The optional native `dev` module owns staging and the nested run. Install it with
`rl module registry install dev`, or build and install the `dev` package from a
rook-modules checkout.

Examples:
  tools/rook dev ~/src/Acme.Game -- --json commands
  tools/rook dev ~/src/Acme.Game -- --json acme --help
  tools/rook dev ~/src/Acme.Game --install -- --json status
USAGE
      exit 0 ;;
    -*) die "Unknown dev option '$1'." ;;
    *) dir="$1"; shift ;;
  esac
done

need_arg "$dir" "module directory or package"
[[ -e "$dir" ]] || die "'$dir' does not exist."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
runtime_profile=""
[[ -n "$profile" ]] && runtime_profile="$profile"
if [[ -z "$profile" && -z "${RL_PROFILE:-}" ]]; then
  runtime_profile="$(mktemp -d "${TMPDIR:-/tmp}/rook-dev-profile.XXXXXX")"
fi
if [[ -n "$runtime_profile" ]]; then
  RL_PROFILE="$(to_native_path "$runtime_profile")" require_native_dev "$rl" "rl dev run"
else
  require_native_dev "$rl" "rl dev run"
fi
owned_profile=0
[[ -n "$runtime_profile" && -z "$profile" ]] && owned_profile=1

cleanup() {
  if (( keep == 0 )) && (( owned_profile == 1 )) && [[ -n "$runtime_profile" ]]; then
    rm -rf "$runtime_profile"
  fi
}
trap cleanup EXIT

nested=()
(( json )) && nested+=(--json)
if (( ${#args[@]} )); then
  nested+=("${args[@]}")
else
  nested+=(commands)
fi

native=(dev run "$(to_native_path "$dir")")
(( tests )) && native+=(--tests)
(( keep )) && native+=(--keep)
(( no_fixtures )) && native+=(--no-fixtures)
(( ephemeral )) && native+=(--ephemeral)
(( install )) && native+=(--install)
native+=(-- "${nested[@]}")

global=()
[[ -z "$runtime_profile" ]] || global=(--profile "$(to_native_path "$runtime_profile")")

if (( keep )) && (( owned_profile == 1 )) && [[ -n "$runtime_profile" ]]; then
  printf 'profile %s\n' "$runtime_profile" >&2
fi

status=0
"$rl" --no-color "${global[@]}" "${native[@]}" || status=$?
exit "$status"
