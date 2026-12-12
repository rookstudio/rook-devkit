#!/usr/bin/env bash
# tools/rook dev
set -euo pipefail

dir=""; explicit_rl=""; source_root=""; tests=0; keep=0; json=0
args=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --tests) tests=1; shift ;;
    --keep) keep=1; shift ;;
    --json) json=1; shift ;;
    --)
      shift
      args=("$@")
      break
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook dev <module-dir> [options] [-- <rl arguments>]

Build the exact unsigned package with `rl module pack`, stage it in an isolated
module root together with the launcher's bundled modules, and run a nested `rl`
against that root. The user's installed modules are never touched.

  --tests        Run the module test project before staging
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout
  --json         Pass --json to the nested launcher
  --keep         Keep the temporary root and print its path
  -- <args>      Nested launcher arguments; default: --no-color commands

Examples:
  tools/rook dev ~/src/Acme.Game -- --json commands
  tools/rook dev ~/src/Acme.Game -- --json acme --help
  tools/rook dev ~/src/Acme.Game -- --json status
USAGE
      exit 0 ;;
    -*) die "Unknown dev option '$1'." ;;
    *) dir="$1"; shift ;;
  esac
done

need_arg "$dir" "module directory"
[[ -d "$dir" ]] || die "'$dir' is not a directory."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No contract-3 rl found. Install the launcher release, build a checkout, or pass --rl."

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-dev.XXXXXX")"
cleanup() { if (( keep == 0 )); then rm -rf "$work"; fi; }
trap cleanup EXIT
mkdir -p "$work/packages" "$work/modules" "$work/empty"

if (( tests )); then
  info "Building and testing $dir"
  RL_MODULES="$work/empty" "$rl" --no-color module check "$dir" --tests >/dev/null
fi

info "Packing $dir for the dev root"
RL_MODULES="$work/empty" "$rl" --no-color module pack "$dir" --output "$work/packages" >/dev/null
archive="$(find "$work/packages" -maxdepth 1 -name '*.tar.gz' -print -quit)"
[[ -n "$archive" ]] || die "rl module pack produced no archive."

tar -xzf "$archive" -C "$work/modules"
module_root="$(find "$work/modules" -mindepth 1 -maxdepth 1 -type d -print -quit)"
[[ -n "$module_root" ]] || die "The packed archive has no module directory."
id="$(basename "$module_root")"

# RL_MODULES replaces the bundled root in the launcher. Copy the launcher's own modules beside the
# dev module so a game can still use shared providers and the base plugin set.
rl_real="$(readlink -f "$rl" 2>/dev/null || printf '%s' "$rl")"
rl_dir="$(cd "$(dirname "$rl_real")" && pwd)"
if [[ -d "$rl_dir/modules" ]]; then
  for bundled in "$rl_dir"/modules/*/; do
    [[ -d "$bundled" ]] || continue
    name="$(basename "$bundled")"
    [[ "$name" == "$id" ]] && continue
    cp -a "$bundled" "$work/modules/"
  done
else
  warn "No bundled modules found beside $rl; a game that needs shared providers may fail."
fi

info "Dev root: $work/modules"
info "Module:   $id"
[[ "$keep" -eq 1 ]] && printf 'kept %s\n' "$work/modules" >&2

nested=(--no-color)
(( json )) && nested+=(--json)
if (( ${#args[@]} )); then
  nested+=("${args[@]}")
else
  nested+=(commands)
fi

RL_MODULES="$work/modules" exec "$rl" "${nested[@]}"
