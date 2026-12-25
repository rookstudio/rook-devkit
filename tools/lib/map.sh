#!/usr/bin/env bash
# tools/rook map
set -euo pipefail

section=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook map [section]

Print the capability-map path and its section headings. With a section name
(case-insensitive substring), print only matching headings. This reads
docs/CAPABILITY-MAP.md; it keeps no second copy of the map.

Examples:
  tools/rook map
  tools/rook map desktop
  tools/rook map accounts
  tools/rook map "registry"
USAGE
      exit 0 ;;
    -*) die "Unknown map option '$1'." ;;
    *) section="$1"; shift ;;
  esac
done

map_file="$DEVKIT_ROOT/docs/CAPABILITY-MAP.md"
[[ -f "$map_file" ]] || die "Missing capability map at $map_file."
have grep || die "grep is required to read the capability map headings."

printf '%s\n' "$map_file"
if [[ -z "$section" ]]; then
  printf '\nSections:\n'
  grep -n '^## ' "$map_file" | sed 's/^\([0-9][0-9]*\):## /  line \1  /'
  exit 0
fi

matches="$(grep -n '^## ' "$map_file" | grep -i -F -- "$section" || true)"
if [[ -z "$matches" ]]; then
  fail "No capability-map section matches '$section'."
  printf 'Available sections:\n' >&2
  grep -n '^## ' "$map_file" | sed 's/^\([0-9][0-9]*\):## /  line \1  /' >&2
  exit 1
fi

printf '\nSections matching %s:\n' "$section"
printf '%s\n' "$matches" | sed 's/^\([0-9][0-9]*\):## /  line \1  /'
