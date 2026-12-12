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

if [[ -n "$output" ]]; then
  if [[ -e "$output" && $force -eq 0 ]]; then
    die "'$output' exists; use --force to replace it."
  fi
  mkdir -p "$(dirname "$output")"
fi

python3 - "$template" "$output" "${name:-<name>}" <<'PY'
import datetime,re,sys
template,destination,name=sys.argv[1:]
slug=re.sub(r"[^a-z0-9]+","-",name.lower()).strip("-")
text=open(template,encoding="utf-8").read()
values={
    "{{NAME}}":name,
    "{{ID}}":slug,
    "{{ECOSYSTEM_ID}}":"eco:"+slug,
    "{{MODE}}":"unknown",
    "{{HOST_CONTRACT}}":"unknown",
    "{{GROUP}}":"unknown",
    "{{ENTRY}}":"unknown",
    "{{RL}}":"rl",
    "{{DATE}}":datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"),
}
for key,value in values.items():
    text=text.replace(key,value)
if destination:
    open(destination,"w",encoding="utf-8").write(text)
    print(f"Wrote {destination}", file=sys.stderr)
else:
    sys.stdout.write(text)
PY
