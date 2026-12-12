#!/usr/bin/env bash
# tools/rook new-game
set -euo pipefail

name=""; output="$PWD"; id=""; group=""; source_root=""; explicit_rl=""
no_test=0; display_name=""; with_sdk=1; force_release=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) output="${2:-}"; shift 2 ;;
    --id) id="${2:-}"; shift 2 ;;
    --group) group="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --release) force_release=1; shift ;;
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
  --source ROOT       Rook checkout for source mode (contract 3, project references)
  --release           Force the installed rl and its published contract line
  --rl PATH           Launcher binary to use (default: built checkout in source mode,
                      installed rl in release mode)
  --display-name NAME Game name for contributes.games (default: project name)
  --no-test           Do not run the generated conformance test
  --no-sdk            Do not add Re.Module.Sdk (minimal contract-only module)

Source mode asks rl module new for a local contracts project; the generator emits
schema 3, contributes.games, a unique command root and an inferred test host. The
devkit only adds the Re.Module.Sdk reference, a display name and a pasteable run
line. Release mode keeps the installed 1.0.0 shape and the published package line.
Without --source, a sibling Rook checkout is used when found; --release forces the
installed launcher.
EOF
      exit 0 ;;
    -*) die "Unknown new-game option '$1'." ;;
    *) name="$1"; shift ;;
  esac
done

need_arg "$name" "module name"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
mode="release"
rook_root=""
if (( force_release )); then
  mode="release"
elif [[ -n "$source_root" || -n "${ROOK_ROOT:-}" ]]; then
  mode="source"
  rook_root="$(find_rook_root "$source_root")"
else
  rook_root="$(find_rook_root 2>/dev/null || true)"
  if [[ -n "$rook_root" ]]; then
    mode="source"
  fi
fi

core_root="${ROOK_CORE_ROOT:-}"
if [[ -n "$rook_root" && -z "$core_root" ]]; then
  core_root="$(cd "$rook_root/../rook-core" 2>/dev/null && pwd || true)"
fi

if [[ -n "$explicit_rl" ]]; then
  rl="$explicit_rl"
elif [[ "$mode" == "source" ]]; then
  rl="$rook_root/artifacts/rl-publish/rl"
  [[ -x "$rl" ]] || die "Source mode needs a built launcher at $rl. Build it, or pass --rl/--release."
else
  rl="$(command -v rl 2>/dev/null || true)"
fi
[[ -n "$rl" && -x "$rl" ]] || die "No launcher found. Build a checkout (artifacts/rl-publish/rl) or install rl."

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
line="$(RL_MODULES="$clean" timeout 20 "$rl" --version 2>/dev/null | head -1 || true)"
host_contract="$(sed -n 's/.*module contract \([0-9][0-9]*\).*/\1/p' <<<"$line" | head -1)"
host_contract="${host_contract:-1}"
source_contract="$(source_contract_version "$rook_root" 2>/dev/null || true)"
if [[ "$mode" == "source" && -n "$source_contract" && "$host_contract" != "$source_contract" ]]; then
  die "Source mode selected but $rl speaks contract $host_contract, not $source_contract. Build the checkout or pass --release."
fi
if [[ "$mode" == "source" ]]; then
  [[ -n "$core_root" && -f "$core_root/src/Re.Abi/Re.Abi.csproj" ]] \
    || die "Source mode needs a rook-core checkout. Set ROOK_CORE_ROOT or keep ../rook-core beside rook."
fi

info "Scaffolding $name ($mode, host contract $host_contract) with $rl"
scaffold_args=(module new "$name" --output "$output" --id "$id" --group "$group")
if [[ "$mode" == "source" ]]; then
  scaffold_args+=(--contracts-project "$rook_root/src/Re.Module.Contracts")
fi

set +e
RL_MODULES="$clean" timeout 180 "$rl" "${scaffold_args[@]}"
scaffold_status=$?
set -e
(( scaffold_status == 0 )) || die "rl module new failed with exit $scaffold_status."

project_dir="$output/$name"
[[ -d "$project_dir" ]] || die "The generator did not create $project_dir."
manifest="$project_dir/module.json"
module_csproj="$project_dir/$name.csproj"
test_csproj="$project_dir/tests/$name.Tests/$name.Tests.csproj"
[[ -f "$manifest" && -f "$module_csproj" ]] || die "The generated tree is incomplete."

generated_id="$(manifest_field "$manifest" id)"
[[ -n "$id" ]] || id="$generated_id"
[[ -n "$display_name" ]] || display_name="$name"

# Patch the manifest: source mode uses schema 3 and the game catalog.
python3 - "$manifest" "$id" "$display_name" "$host_contract" <<'PY'
import json,sys
path,module_id,display_name,host_contract=sys.argv[1],sys.argv[2],sys.argv[3],int(sys.argv[4])
data=json.load(open(path,encoding="utf-8"))
data["kind"]="game"
data["distribution"]="registry"
if host_contract >= 3:
    data["schemaVersion"]=3
    data["contributes"]={"games":[{"id":"eco:"+module_id,"name":display_name}]}
data.setdefault("permissions",[])
data.setdefault("settings",[])
data.setdefault("capabilities",["example:hello"])
json.dump(data,open(path,"w",encoding="utf-8"),indent=2)
open(path,"a",encoding="utf-8").write("\n")
PY

if [[ "$mode" == "source" ]]; then
  jq -e '.schemaVersion == 3
      and (.contributes.games | length) == 1
      and .contributes.games[0].id == ("eco:" + .id)' "$manifest" >/dev/null \
    || die "The source generator did not emit a schema-3 game catalog; rebuild the checkout."
fi

# The platform generator now emits the local contracts/ABI references and, for a
# local contracts project, the inferred test host. Add only Re.Module.Sdk here for
# the full module API; do not rebuild the generator's reference graph.
python3 - "$module_csproj" "$mode" "$rook_root" "$with_sdk" <<'PY'
import re,sys
module_csproj,mode,rook,with_sdk=sys.argv[1:]
with_sdk=with_sdk=="1"
text=open(module_csproj,encoding="utf-8").read()

if with_sdk and mode=="source":
    if "Re.Module.Sdk.csproj" not in text:
        ref=f'    <ProjectReference Include="{rook}/src/Re.Module.Sdk/Re.Module.Sdk.csproj" />'
        block="\n  <ItemGroup>\n"+ref+"\n  </ItemGroup>\n"
        text=text.replace("</Project>",block+"</Project>")
elif with_sdk:
    if 'Include="Re.Module.Sdk"' not in text:
        match=re.search(r'<PackageReference Include="Re\.Module\.Contracts" Version="([^"]+)"',text)
        version=match.group(1) if match else "1.0.0"
        block=f'\n  <ItemGroup>\n    <PackageReference Include="Re.Module.Sdk" Version="{version}" />\n  </ItemGroup>\n'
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
  sed -e "s/{{NAME}}/$name/g" \
      -e "s/{{ID}}/$id/g" \
      -e "s/{{ECOSYSTEM_ID}}/eco:$id/g" \
      -e "s/{{MODE}}/$mode/g" \
      -e "s/{{HOST_CONTRACT}}/$host_contract/g" \
      -e "s/{{GROUP}}/$group/g" \
      -e "s/{{ENTRY}}/$(manifest_field "$manifest" entry)/g" \
      -e "s|{{RL}}|$rl|g" \
      -e "s/{{DATE}}/$(date -u +%Y-%m-%d)/g" \
      "$template" >"$brief"
fi

ok "Scaffolded $project_dir"
printf '  mode      %s\n' "$mode"
printf '  host      contract %s\n' "$host_contract"
printf '  manifest  %s\n' "$manifest"
printf '  brief     %s\n' "$brief"
printf '  run       RL_MODULES=%s %s %s hello world\n' \
  "$project_dir/bin/Debug/net10.0" "$rl" "$group"
printf '  next      %s\n' "$project_dir/GAME-BRIEF.md"

if (( no_test )); then
  exit 0
fi

if [[ -f "$test_csproj" ]]; then
  info "Running the generated conformance test"
  set +e
  timeout 300 dotnet test "$test_csproj" --nologo
  test_status=$?
  set -e
  if (( test_status != 0 )); then
    fail "The generated test failed (exit $test_status)."
    if [[ "$mode" == "release" ]]; then
      fail "If restore cannot find the SDK package, this host line's package may not be published; see docs/COMPATIBILITY.md."
    fi
    fail "Fix the project, or use --no-test to scaffold only."
    exit "$test_status"
  fi
  ok "Generated test passed"
else
  warn "No test project found; add one before shipping."
fi
