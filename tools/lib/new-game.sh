#!/usr/bin/env bash
# tools/rook new-game
set -euo pipefail

name=""; output="$PWD"; id=""; group=""; template="game"; explicit_rl=""; source_root=""; no_test=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) output="${2:-}"; shift 2 ;;
    --id) id="${2:-}"; shift 2 ;;
    --group) group="${2:-}"; shift 2 ;;
    --template|--kind) template="${2:-}"; shift 2 ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --no-test) no_test=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook new-game <Name> [options]
       tools/rook new-module <Name> [options]

  --output DIR   Parent directory (default: cwd)
  --id ID        Module id (default: derived by rl)
  --group GROUP  Command root (default: module id)
  --template T   game (default) or extension
  --rl PATH      Contract-3 launcher (default: installed rl on PATH, then a source build)
  --source ROOT  Optional Rook checkout for platform contributors (project references)
  --no-test      Do not run the generated test project

The scaffold is rl module new. The devkit adds a filled brief and ROOK-FRICTION.md
and runs the generated tests. A game gets GAME-BRIEF.md; an extension gets
MODULE-BRIEF.md. No Rook source checkout is required.
EOF
      exit 0 ;;
    -*) die "Unknown new-game option '$1'." ;;
    *) name="$1"; shift ;;
  esac
done

need_arg "$name" "module name"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the Rook launcher release, or pass --rl <path>."

case "$template" in game|extension) ;; *) die "--template must be game or extension." ;; esac

args=(module new "$name" --output "$(to_native_path "$output")" --template "$template")
[[ -z "$id" ]] || args+=(--id "$id")
[[ -z "$group" ]] || args+=(--group "$group")
[[ -z "$source_root" ]] || args+=(--contracts-project "$(to_native_path "$source_root/src/Re.Module.Contracts")")

info "Scaffolding $name with $rl"
run_timeout 180 "$rl" "${args[@]}"

project="$output/$name"
manifest="$project/module.json"
test_csproj="$(find "$project/tests" -name '*.Tests.csproj' -print -quit 2>/dev/null || true)"
[[ -f "$manifest" ]] || die "The generator did not create $project."

"$DEVKIT_ROOT/tools/rook" friction init --project "$project" >/dev/null
brief_kind=game; brief_name=GAME-BRIEF.md
if [[ "$template" == "extension" ]]; then brief_kind=module; brief_name=MODULE-BRIEF.md; fi
"$DEVKIT_ROOT/tools/rook" brief "$brief_kind" --name "$name" --output "$project/$brief_name" --force >/dev/null

ok "Scaffolded $project"
printf '  manifest  %s\n' "$manifest"
printf '  brief     %s\n' "$project/$brief_name"
printf '  friction  %s\n' "$project/ROOK-FRICTION.md"
printf '  template  %s\n' "$template"
printf '  check     %s module check %s --tests\n' "$rl" "$project"
printf '  dev       tools/rook dev %s -- --json commands\n' "$project"
printf '  audit     tools/rook audit %s\n' "$project"
printf '  pack      %s module pack %s\n' "$rl" "$project"
printf '  next      %s\n' "$project/$brief_name"

if (( no_test )); then
  exit 0
fi
if [[ -n "$test_csproj" ]]; then
  info "Running the generated tests"
  set +e
  run_timeout 300 dotnet test "$(to_native_path "$test_csproj")" --nologo
  status=$?
  set -e
  (( status == 0 )) || die "The generated tests failed with exit $status."
  ok "Generated tests passed"
else
  warn "No test project found; add one before shipping."
fi
