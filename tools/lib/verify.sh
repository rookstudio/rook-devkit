#!/usr/bin/env bash
# tools/rook verify
set -euo pipefail

path=""; tests=0; load=0; json=0; explicit_rl=""; source_root=""
trust_key=""; trust_mode=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tests) tests=1; shift ;;
    --load) load=1; shift ;;
    --json) json=1; shift ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --trust-key) trust_key="${2:-}"; shift 2 ;;
    --trust-mode) trust_mode="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook verify <dir|archive> [options]

Delegates to the contract-3 launcher:
  rl module verify <path> [--tests] [--load] [--json]

  --tests          Run the module test project before trust/load checks
  --load           Load the package in a temporary module root (executes module code)
  --trust-key PEM  Verify a signed package with this publisher key
  --trust-mode M   permissive (default) or pinned
  --rl PATH        Contract-3 launcher (default: built source, then installed rl)

The devkit no longer implements a second manifest validator. The launcher's
manifest reader, trust audit and loader are the authority.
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
[[ -n "$rl" ]] || die "No contract-3 rl found. Install the launcher release, or pass --rl <path>."
if [[ -n "$trust_key" && ! -f "$trust_key" ]]; then
  die "--trust-key '$trust_key' does not exist."
fi
case "$trust_mode" in ""|permissive|pinned) ;; *) die "--trust-mode must be permissive or pinned." ;; esac

args=(module verify "$path")
(( tests )) && args+=(--tests)
(( load )) && args+=(--load)
(( json )) && args+=(--json)
key_env=""
[[ -z "$trust_key" ]] || key_env="$(to_native_path "$trust_key")"

clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-verify-modules.XXXXXX")"
trap 'rm -rf "$clean"' EXIT
(
  RL_MODULES="$(to_native_path "$clean")"
  export RL_MODULES
  [[ -z "$key_env" ]] || export RL_MODULE_TRUST_KEY="$key_env"
  [[ -z "$trust_mode" ]] || export RL_MODULE_TRUST_MODE="$trust_mode"
  exec "$rl" "${args[@]}"
)
