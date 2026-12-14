#!/usr/bin/env bash
# tools/rook schema
set -euo pipefail

output=""; explicit_rl=""; source_root=""; json=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --output) output="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook schema [--output FILE] [--json] [--rl PATH]

Delegate to the native module command:
  rl module schema [--output FILE]

Print the embedded module.json JSON Schema (draft 2020-12) covering manifest
schema versions 1 through 3. The wrapper emits the exact document bytes on
stdout, so redirection and pipes are safe; --output writes the same bytes to a
file. --json returns the typed payload with the schema text, dialect, supported
versions and absolute path when written.

  --output FILE  Write the schema document to FILE
  --json         Machine-readable launcher envelope
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Examples:
  tools/rook schema --output module.schema.json
  tools/rook schema --json
USAGE
      exit 0 ;;
    -*) die "Unknown schema option '$1'." ;;
    *) die "schema takes no positional arguments; got '$1'." ;;
  esac
done

[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."

global=()
(( json )) && global+=(--json)
native=(module schema)
if (( json )); then
  [[ -z "$output" ]] || native+=(--output "$(to_native_path "$output")")
  "$rl" --no-color "${global[@]}" "${native[@]}"
  exit $?
fi

# The human surface adds a route header and wraps long lines. Write the native bytes to a
# temporary file so a pipe or redirect receives exactly the schema document.
temp_output=0
if [[ -z "$output" ]]; then
  work="$(mktemp -d "${TMPDIR:-/tmp}/rook-schema.XXXXXX")"
  trap 'rm -rf "$work"' EXIT
  output="$work/module.schema.json"
  temp_output=1
fi
if (( temp_output == 1 )); then
  "$rl" --no-color module schema --output "$(to_native_path "$output")" >/dev/null
  cat "$output"
  exit 0
fi
"$rl" --no-color module schema --output "$(to_native_path "$output")"
