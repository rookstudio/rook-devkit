#!/usr/bin/env bash
# tools/rook schema
set -euo pipefail

output=""; explicit_rl=""; source_root=""; json=0; grants=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --output) output="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    --grants) grants=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook schema [--output FILE] [--json] [--grants] [--rl PATH]

Delegate to the native module command:
  rl module schema [--output FILE]
  rl module grants --schema

Print the embedded module.json JSON Schema (draft 2020-12) covering manifest
schema versions 1 through 3. With --grants, print the protocol/module-grants.schema.json
document bytes instead. The wrapper emits the exact document bytes on stdout, so
redirection and pipes are safe; --output writes the same bytes to a file. --json
returns the typed manifest payload with the schema text, dialect, supported
versions and absolute path when written.

  --output FILE  Write the schema document to FILE
  --json         Machine-readable launcher envelope (manifest schema only)
  --grants       Print the sandbox grants schema instead of the manifest schema
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Examples:
  tools/rook schema --output module.schema.json
  tools/rook schema --grants --output module-grants.schema.json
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

if (( grants )); then
  (( ! json )) || die "--json cannot be combined with --grants; use --output FILE or redirect stdout."
  if [[ -n "$output" ]]; then
    "$rl" --no-color module grants --schema --output "$(to_native_path "$output")" >/dev/null
  else
    work="$(mktemp -d "${TMPDIR:-/tmp}/rook-schema-grants.XXXXXX")"
    trap 'rm -rf "$work"' EXIT
    "$rl" --no-color module grants --schema --output "$(to_native_path "$work/grants.schema.json")" >/dev/null
    cat "$work/grants.schema.json"
  fi
  exit 0
fi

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
