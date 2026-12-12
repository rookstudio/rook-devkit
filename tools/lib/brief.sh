#!/usr/bin/env bash
# tools/rook brief
set -euo pipefail

kind=""; output=""; name=""; force=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) output="${2:-}"; shift 2 ;;
    --name) name="${2:-}"; shift 2 ;;
    --force) force=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook brief <module|game|review|support> [--output FILE] [--name NAME] [--force]

Writes a task brief from templates/ to stdout or FILE. It refuses to overwrite
an existing file unless --force is given.
EOF
      exit 0 ;;
    -*) die "Unknown brief option '$1'." ;;
    *) kind="$1"; shift ;;
  esac
done

[[ -n "$kind" ]] || die "Choose module, game, review or support."
case "$kind" in
  module) template="$DEVKIT_ROOT/templates/module-brief.md" ;;
  game)   template="$DEVKIT_ROOT/templates/game-brief.md" ;;
  review) template="$DEVKIT_ROOT/templates/review-checklist.md" ;;
  support) template="$DEVKIT_ROOT/templates/support-triage.md" ;;
  *) die "Unknown brief '$kind'." ;;
esac
[[ -f "$template" ]] || die "Missing template $template."
[[ -n "$name" ]] || name="<name>"

content="$(sed -e "s/{{NAME}}/$name/g" \
  -e "s/{{ID}}/$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')/g" \
  -e "s/{{ECOSYSTEM_ID}}/eco:$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')/g" \
  -e "s/{{MODE}}/unknown/g" \
  -e "s/{{HOST_CONTRACT}}/unknown/g" \
  -e "s/{{GROUP}}/unknown/g" \
  -e "s/{{ENTRY}}/unknown/g" \
  -e "s|{{RL}}|rl|g" \
  -e "s/{{DATE}}/$(date -u +%Y-%m-%d)/g" \
  "$template")"

if [[ -n "$output" ]]; then
  if [[ -e "$output" && $force -eq 0 ]]; then
    die "'$output' exists; use --force to replace it."
  fi
  mkdir -p "$(dirname "$output")"
  printf '%s\n' "$content" >"$output"
  ok "Wrote $output"
else
  printf '%s\n' "$content"
fi
