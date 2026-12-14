#!/usr/bin/env bash
# tools/rook verify
set -euo pipefail

path=""; tests=0; load=0; json=0; keep=0; explicit_rl=""; source_root=""
trust_key=""; trust_mode=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tests) tests=1; shift ;;
    --load) load=1; shift ;;
    --json) json=1; shift ;;
    --keep) keep=1; shift ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --trust-key) trust_key="${2:-}"; shift 2 ;;
    --trust-mode) trust_mode="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook verify <dir|archive> [options]

Delegate to the optional native `dev` module:
  rl dev verify <path> [--load] [--trust-key PEM] [--keep]

`--tests` and `--trust-mode` are not expressible through `rl dev verify`, so
those fall back to the native consumer gate:
  rl module verify <path> [--tests] [--load] [--trust-key PEM] [--trust-mode MODE]

  --tests          Run the module test project before trust/load checks
  --load           Load the package in a temporary module root (executes module code)
  --trust-key PEM  Verify a signed package with this publisher key
  --trust-mode M   permissive (default) or pinned (native module verify only)
  --keep           Keep the temporary verification root (rl dev verify only)
  --json           Machine-readable launcher envelope
  --rl PATH        Contract-3 launcher (default: built source, then installed rl)

The launcher's manifest reader, trust audit and loader are the authority. The
`rl dev verify` path owns its temporary root; the `rl module verify` fallback
uses an empty RL_MODULES so dependency checks match the isolated dev path. The
devkit sets no trust environment variables.
EOF
      exit 0 ;;
    -*) die "Unknown verify option '$1'." ;;
    *) path="$1"; shift ;;
  esac
done

need_arg "$path" "module directory or archive"
[[ -e "$path" ]] || die "'$path' does not exist."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, or pass --rl <path>."
if [[ -n "$trust_key" && ! -f "$trust_key" ]]; then
  die "--trust-key '$trust_key' does not exist."
fi
case "$trust_mode" in ""|permissive|pinned) ;; *) die "--trust-mode must be permissive or pinned." ;; esac
if (( keep )) && (( tests )) ; then
  die "--keep is only available through rl dev verify; drop --tests or drop --keep."
fi
if (( keep )) && [[ -n "$trust_mode" ]]; then
  die "--keep is only available through rl dev verify; drop --trust-mode or drop --keep."
fi

global=()
(( json )) && global+=(--json)

if (( tests )) || [[ -n "$trust_mode" ]]; then
  native=(module verify "$(to_native_path "$path")")
  (( tests )) && native+=(--tests)
  (( load )) && native+=(--load)
  [[ -z "$trust_key" ]] || native+=(--trust-key "$(to_native_path "$trust_key")")
  [[ -z "$trust_mode" ]] || native+=(--trust-mode "$trust_mode")

  clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-verify-modules.XXXXXX")"
  trap 'rm -rf "$clean"' EXIT
  RL_MODULES="$(to_native_path "$clean")" "$rl" --no-color "${global[@]}" "${native[@]}"
else
  require_native_dev "$rl" "rl dev verify"
  native=(dev verify "$(to_native_path "$path")")
  (( load )) && native+=(--load)
  [[ -z "$trust_key" ]] || native+=(--trust-key "$(to_native_path "$trust_key")")
  (( keep )) && native+=(--keep)
  "$rl" --no-color "${global[@]}" "${native[@]}"
fi
