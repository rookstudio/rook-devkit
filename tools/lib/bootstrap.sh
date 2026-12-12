#!/usr/bin/env bash
# tools/rook bootstrap
set -euo pipefail

harness="claude"; scope="user"; project_dir="$PWD"; explicit_dir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --harness) harness="${2:-}"; shift 2 ;;
    --scope) scope="${2:-}"; shift 2 ;;
    --project-dir) project_dir="${2:-}"; shift 2 ;;
    --dir) explicit_dir="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook bootstrap [--harness claude|omp|codex|all] [--scope user|project]
                            [--project-dir DIR] [--dir DIR]

Runs the doctor, installs the skills, and prints the next three commands.
EOF
      exit 0 ;;
    *) die "Unknown bootstrap option '$1'." ;;
  esac
done

printf '%sRook Devkit bootstrap %s%s\n\n' "$C_BOLD" "$DEVKIT_VERSION" "$C_RESET"
set +e
"$DEVKIT_ROOT/tools/rook" doctor
doctor_status=$?
set -e
if (( doctor_status != 0 )); then
  warn "Doctor reported a failure. Fix it before scaffolding; installing skills anyway."
fi

if [[ -n "$explicit_dir" ]]; then
  "$DEVKIT_ROOT/tools/rook" install-skills --dir "$explicit_dir"
else
  "$DEVKIT_ROOT/tools/rook" install-skills --harness "$harness" --scope "$scope" \
    --project-dir "$project_dir"
fi

cat <<EOF

Next:
  1. Read ${DEVKIT_ROOT}/skills/rook-orientation/SKILL.md
  2. Install the current Rook launcher release; no source checkout is needed for
     module work:
       https://github.com/rookstudio/rook-devkit/blob/main/docs/ONBOARDING.md
  3. Scaffold a game or extension:
       ${DEVKIT_ROOT}/tools/rook new-module Acme.Game --output ~/src
       ${DEVKIT_ROOT}/tools/rook new-module Acme.Plugin --template extension --output ~/src
  4. Fill the generated GAME-BRIEF.md, implement, then:
       ${DEVKIT_ROOT}/tools/rook verify ~/src/Acme.Game --tests --load
  5. Record missing seams in ROOK-FRICTION.md:
       ${DEVKIT_ROOT}/tools/rook friction add "Short title" --area <area> --observed "..."
EOF
