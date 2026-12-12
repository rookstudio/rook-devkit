#!/usr/bin/env bash
# tools/rook new-game
set -euo pipefail

name=""; output="$PWD"; id=""; group=""; source_root=""; explicit_rl=""
no_test=0; display_name=""; with_sdk=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) output="${2:-}"; shift 2 ;;
    --id) id="${2:-}"; shift 2 ;;
    --group) group="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --release)
      die "Rook has no supported public release. Use --source <rook-checkout> with a built artifacts/rl-publish/rl." ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --display-name) display_name="${2:-}"; shift 2 ;;
    --no-test) no_test=1; shift ;;
    --no-sdk) with_sdk=0; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook new-game <Name> [options]

  --output DIR        Parent directory (default: cwd)
  --id ID             Module id (default: derived from the name, lowercase-hyphenated)
  --group GROUP       Command root (default: module id)
  --source ROOT       Rook checkout (contract 3, project references)
  --rl PATH           Built launcher binary (default: <source>/artifacts/rl-publish/rl)
  --display-name NAME Game name for contributes.games (default: project name)
  --no-test           Do not run the generated conformance test
  --no-sdk            Do not add Re.Module.Sdk (minimal contract-only module)

Rook has no supported public release. The scaffolder always uses the source line:
it asks rl module new for a local contracts project, and the generator emits schema 3,
contributes.games, a unique command root and an inferred test host. The devkit adds
the Re.Module.Sdk reference, a display name and a pasteable run line.

Set --source or ROOK_ROOT, or keep rook/ as a sibling. Release mode is withdrawn.
EOF
      exit 0 ;;
    -*) die "Unknown new-game option '$1'." ;;
    *) name="$1"; shift ;;
  esac
done

need_arg "$name" "module name"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
if ! rook_root="$(find_rook_root "$source_root")"; then rook_root=""; fi
[[ -n "$rook_root" ]] || die "No Rook checkout found. Rook has no supported public release; clone rook and rook-core, build artifacts/rl-publish/rl, then pass --source or set ROOK_ROOT."
core_root="${ROOK_CORE_ROOT:-}"
if [[ -z "$core_root" ]]; then
  core_root="$(cd "$rook_root/../rook-core" 2>/dev/null && pwd || true)"
fi

if [[ -n "$explicit_rl" ]]; then
  rl="$explicit_rl"
else
  rl="$(find_built_rl "$rook_root" || true)"
fi
[[ -n "$rl" ]] || die "Source mode needs a built launcher at $rook_root/artifacts/rl-publish/rl (or rl.exe). Build the checkout; no public release exists to fall back to."
[[ -f "$rl" ]] || die "Source mode launcher '$rl' does not exist."

# The generator derives the command group from the last namespace segment, which
# collides for every "<Vendor>.Game" module. Use the module id as the root instead.
if [[ -z "$id" ]]; then
  id="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"
fi
[[ -n "$id" ]] || die "Could not derive a module id from '$name'; pass --id."
if [[ -z "$group" ]]; then group="$id"; fi

# Read the host contract without touching the user's module root.
clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-empty-modules.XXXXXX")"
trap 'rm -rf "$clean"' EXIT
line="$(RL_MODULES="$(to_native_path "$clean")" run_timeout 20 "$rl" --version 2>/dev/null | head -1 || true)"
host_contract="$(sed -n 's/.*module contract \([0-9][0-9]*\).*/\1/p' <<<"$line" | head -1)"
host_contract="${host_contract:-1}"
source_contract="$(source_contract_version "$rook_root" 2>/dev/null || true)"
if [[ -n "$source_contract" && "$host_contract" != "$source_contract" ]]; then
  die "The launcher at $rl speaks contract $host_contract, not the checkout's $source_contract. Build artifacts/rl-publish/rl from this checkout."
fi
[[ -n "$core_root" && -f "$core_root/src/Re.Abi/Re.Abi.csproj" ]] \
  || die "Source mode needs a rook-core checkout. Set ROOK_CORE_ROOT or keep ../rook-core beside rook."

info "Scaffolding $name (source, host contract $host_contract) with $rl"
scaffold_args=(module new "$name" --output "$(to_native_path "$output")" --id "$id" --group "$group"
  --contracts-project "$(to_native_path "$rook_root/src/Re.Module.Contracts")")

set +e
RL_MODULES="$(to_native_path "$clean")" run_timeout 180 "$rl" "${scaffold_args[@]}"
scaffold_status=$?
set -e
(( scaffold_status == 0 )) || die "rl module new failed with exit $scaffold_status."

project_dir="$output/$name"
[[ -d "$project_dir" ]] || die "The generator did not create $project_dir."
manifest="$project_dir/module.json"
module_csproj="$project_dir/$name.csproj"
test_csproj="$project_dir/tests/$name.Tests/$name.Tests.csproj"
[[ -f "$manifest" && -f "$module_csproj" ]] || die "The generated tree is incomplete."

[[ -n "$display_name" ]] || display_name="$name"

# Patch the manifest: source mode uses schema 3 and the game catalog.
python3 - "$manifest" "$id" "$display_name" <<'PY'
import json,sys
path,module_id,display_name=sys.argv[1],sys.argv[2],sys.argv[3]
data=json.load(open(path,encoding="utf-8"))
data["kind"]="game"
data["distribution"]="registry"
data["schemaVersion"]=3
data["contributes"]={"games":[{"id":"eco:"+module_id,"name":display_name}]}
data.setdefault("permissions",[])
data.setdefault("settings",[])
data.setdefault("capabilities",["example:hello"])
json.dump(data,open(path,"w",encoding="utf-8"),indent=2)
open(path,"a",encoding="utf-8").write("\n")
PY

python3 "$DEVKIT_ROOT/tools/lib/manifest_check.py" "$manifest" >/dev/null \
  || die "The generated manifest is invalid; run 'tools/rook verify --help' or rebuild the checkout."

# The platform generator now emits the local contracts/ABI references and, for a
# local contracts project, the inferred test host. Add only Re.Module.Sdk here for
# the full module API; do not rebuild the generator's reference graph.
python3 - "$module_csproj" "$(to_native_path "$rook_root/src/Re.Module.Sdk/Re.Module.Sdk.csproj")" "$with_sdk" <<'PY'
import sys
module_csproj,sdk_project,with_sdk=sys.argv[1:]
with_sdk=with_sdk=="1"
text=open(module_csproj,encoding="utf-8").read()

if with_sdk and "Re.Module.Sdk.csproj" not in text:
    escaped=sdk_project.replace("&","&amp;").replace('"',"&quot;")
    ref=f'    <ProjectReference Include="{escaped}" />'
    block="\n  <ItemGroup>\n"+ref+"\n  </ItemGroup>\n"
    text=text.replace("</Project>",block+"</Project>")

open(module_csproj,"w",encoding="utf-8").write(text)
PY

# Make the scaffold's first status point at its own example command.
module_file="$(find "$project_dir" -maxdepth 1 -name '*Module.cs' -print -quit 2>/dev/null || true)"
if [[ -n "$module_file" && -f "$module_file" ]]; then
  python3 - "$module_file" "$group" <<'PY'
import sys
path,group=sys.argv[1],sys.argv[2]
text=open(path,encoding="utf-8").read()
needle='[new ReadinessStep("Module loaded", true, null)]));'
replacement=f'[new ReadinessStep("Module loaded", true, null)], Next: "rl {group} hello world"));'
if needle in text:
    text=text.replace(needle,replacement)
    open(path,"w",encoding="utf-8").write(text)
PY
fi

# Fill the game brief.
brief="$project_dir/GAME-BRIEF.md"
template="$DEVKIT_ROOT/templates/game-brief.md"
if [[ -f "$template" ]]; then
  python3 - "$template" "$brief" "$name" "$id" "$host_contract" "$group" \
    "$(manifest_field "$manifest" entry)" "$rl" <<'PY'
import datetime,sys
(template,destination,name,module_id,host_contract,group,entry,launcher)=sys.argv[1:]
text=open(template,encoding="utf-8").read()
values={
    "{{NAME}}":name,"{{ID}}":module_id,"{{ECOSYSTEM_ID}}":"eco:"+module_id,
    "{{MODE}}":"source","{{HOST_CONTRACT}}":host_contract,"{{GROUP}}":group,
    "{{ENTRY}}":entry,"{{RL}}":launcher,
    "{{DATE}}":datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"),
}
for key,value in values.items(): text=text.replace(key,value)
open(destination,"w",encoding="utf-8").write(text)
PY
fi

# Every module gets a local place to record missing shared seams. This is not
# telemetry; the file is only written by the developer/agent and read locally.
"$DEVKIT_ROOT/tools/rook" friction init --project "$project_dir" >/dev/null

ok "Scaffolded $project_dir"
printf '  mode      source\n'
printf '  host      contract %s\n' "$host_contract"
printf '  manifest  %s\n' "$manifest"
printf '  brief     %s\n' "$brief"
printf '  run       RL_MODULES=%s %s %s hello world\n' \
  "$project_dir/bin/Debug" "$rl" "$group"
printf '  friction  %s\n' "$project_dir/ROOK-FRICTION.md"
printf '  next      %s\n' "$project_dir/GAME-BRIEF.md"

if (( no_test )); then
  exit 0
fi

if [[ -f "$test_csproj" ]]; then
  info "Running the generated conformance test"
  set +e
  run_timeout 300 dotnet test "$(to_native_path "$test_csproj")" --nologo
  test_status=$?
  set -e
  if (( test_status != 0 )); then
    fail "The generated test failed (exit $test_status)."
    fail "Fix the project, or use --no-test to scaffold only."
    exit "$test_status"
  fi
  ok "Generated test passed"
else
  warn "No test project found; add one before shipping."
fi
