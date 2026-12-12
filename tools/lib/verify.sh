#!/usr/bin/env bash
# tools/rook verify
set -euo pipefail

path=""; run_tests=0; json=0; load=0; explicit_rl=""; source_root=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tests) run_tests=1; shift ;;
    --json) json=1; shift ;;
    --load) load=1; shift ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook verify <dir|archive> [--tests] [--load] [--json] [--rl PATH] [--source ROOT]

Validates module.json, runs the module test project when requested, and calls
`rl module verify` when a launcher and a built assembly are available. --load asks
that command to stage the package in a temporary root and prove entry/registration;
that executes module code.
EOF
      exit 0 ;;
    -*) die "Unknown verify option '$1'." ;;
    *) path="$1"; shift ;;
  esac
done

need_arg "$path" "module directory or archive"
[[ -e "$path" ]] || die "'$path' does not exist."

tmp=""; cleanup() { if [[ -n "$tmp" ]]; then rm -rf "$tmp"; fi; return 0; }
trap cleanup EXIT

work="$path"
if [[ -f "$path" ]]; then
  case "$path" in
    *.tar.gz|*.tgz|*.tar) tmp="$(mktemp -d)"; tar -xzf "$path" -C "$tmp" 2>/dev/null || tar -xf "$path" -C "$tmp" ;;
    *.zip) tmp="$(mktemp -d)"; unzip -q "$path" -d "$tmp" ;;
    *) die "Unsupported archive '$path' (expected .tar.gz/.tgz/.tar/.zip)." ;;
  esac
  work="$tmp"
fi

# A package archive may contain one top-level directory.
if [[ ! -f "$work/module.json" ]]; then
  candidate="$(find "$work" -maxdepth 2 -name module.json -print -quit 2>/dev/null || true)"
  [[ -n "$candidate" ]] || die "No module.json found in '$path'."
  work="$(dirname "$candidate")"
fi

manifest="$work/module.json"
project_dir="$work"
# If the manifest is inside a project, find its test project.
test_csproj="$(find "$project_dir/tests" -name '*.Tests.csproj' -print -quit 2>/dev/null || true)"
if [[ -z "$test_csproj" ]]; then
  test_csproj="$(find "$project_dir" -maxdepth 3 -name '*.Tests.csproj' -print -quit 2>/dev/null || true)"
fi

manifest_report="$(python3 - "$manifest" <<'PY'
import json,sys
path=sys.argv[1]
try:
    data=json.load(open(path,encoding="utf-8"))
except Exception as exc:
    print(json.dumps({"valid":False,"errors":[f"manifest JSON: {exc}"],"fields":{}}))
    sys.exit(0)
allowed={
 "id","assembly","entry","schemaVersion","version","kind","distribution","execution",
 "after","afterOptional","minHostApi","contractVersion","permissions","settings",
 "capabilities","contributes","sha256","signature","signatureAlgorithm","signatureVersion","files"
}
errors=[]
warnings=[]
unknown=sorted(set(data)-allowed)
if unknown: errors.append("unknown fields: "+", ".join(unknown))
for field in ("id","assembly","entry"):
    if not isinstance(data.get(field),str) or not data.get(field):
        errors.append(f"missing or non-string {field}")
schema=data.get("schemaVersion",1)
if schema not in (1,2,3): errors.append(f"schemaVersion {schema} is not 1..3")
kind=data.get("kind")
if kind not in (None,"game","extension"): errors.append(f"unknown kind {kind!r}")
min_api=data.get("minHostApi",1)
if not isinstance(min_api,int) or min_api<1: errors.append("minHostApi must be >=1")
if schema==3 and kind=="game":
    games=(data.get("contributes") or {}).get("games")
    if not games: errors.append("schema 3 game needs contributes.games")
    else:
        for game in games:
            if not isinstance(game,dict) or not str(game.get("id","")).startswith("eco:"):
                errors.append("contributes.games id must start with eco:")
            if not game.get("name"): errors.append("contributes.games needs name")
sigver=data.get("signatureVersion",1)
files=data.get("files")
if sigver in (2,3):
    if not files: errors.append(f"signatureVersion {sigver} needs files[]")
    elif data.get("assembly") not in [f.get("path") for f in files if isinstance(f,dict)]:
        errors.append("files[] must include the entry assembly")
elif sigver==1 and files:
    errors.append("signatureVersion 1 must not declare files[]")
if data.get("sha256") and len(str(data["sha256"]))!=64:
    errors.append("sha256 must be 64 hex chars")
print(json.dumps({
    "valid":not errors,
    "errors":errors,
    "warnings":warnings,
    "fields":{
        "id":data.get("id"),"version":data.get("version"),
        "kind":kind,"schemaVersion":schema,"minHostApi":min_api,
        "assembly":data.get("assembly"),"entry":data.get("entry"),
    },
}))
PY
)"

manifest_valid="$(python3 -c 'import json,sys;print("1" if json.load(sys.stdin)["valid"] else "0")' <<<"$manifest_report")"
manifest_id="$(python3 -c 'import json,sys;print(json.load(sys.stdin)["fields"].get("id") or "")' <<<"$manifest_report")"

# Build/test checks.
test_status=0
if (( run_tests )); then
  if [[ -n "$test_csproj" ]]; then
    info "Running $test_csproj"
    set +e
    timeout 300 dotnet test "$test_csproj" --nologo
    test_status=$?
    set -e
  else
    warn "No test project found; conformance was not run."
  fi
fi

if ! rook_root="$(find_rook_root "$source_root" 2>/dev/null)"; then rook_root=""; fi
if [[ -n "$explicit_rl" ]]; then
  rl="$explicit_rl"
else
  rl="$(resolve_rl "$rook_root" "" 2>/dev/null || true)"
fi
verify_status=0; verify_out=""; verify_ran=0; verify_dir=""
assembly_name="$(manifest_field "$manifest" assembly)"
if [[ -n "$assembly_name" ]]; then
  for candidate in \
    "$work" \
    "$work/publish" \
    "$work/bin/Release/net10.0" \
    "$work/bin/Debug/net10.0"
  do
    if [[ -f "$candidate/$assembly_name" ]]; then verify_dir="$candidate"; break; fi
  done
  if [[ -z "$verify_dir" ]]; then
    found="$(find "$work/bin" -type f -name "$assembly_name" 2>/dev/null | head -1 || true)"
    if [[ -n "$found" ]]; then verify_dir="$(dirname "$found")"; fi
  fi
fi

if (( load )) && [[ -z "$rl" ]]; then
  verify_out="--load needs the built contract-3 launcher. Rook has no supported public release; build <rook>/artifacts/rl-publish/rl and pass --source/--rl."
  verify_status=2
fi

if (( verify_status == 0 )) && [[ -n "$rl" && -n "$verify_dir" ]]; then
  rl_line="$(timeout 15 "$rl" --version 2>/dev/null | head -1 || true)"
  if (( load )) && ! grep -q -- '--load' < <(timeout 15 "$rl" module verify --help 2>&1); then
    verify_out="The launcher at $rl (${rl_line:-no version}) does not support 'rl module verify --load'. That probe exists in contract-3 source builds. Rerun without --load, or pass --rl <built contract-3 binary>."
    verify_status=2
  else
    # A mixed-contract installed module root can stall the launcher; verify in a
    # clean module root. The package being verified is passed by path, not loaded
    # from the root.
    clean_root="$(mktemp -d "${TMPDIR:-/tmp}/rook-verify-modules.XXXXXX")"
    set +e
    verify_args=(module verify "$verify_dir")
    if (( load )); then verify_args+=(--load); fi
    verify_out="$(RL_MODULES="$clean_root" timeout 60 "$rl" "${verify_args[@]}" 2>&1)"
    verify_status=$?
    set -e
    rm -rf "$clean_root"
    verify_ran=1
  fi
elif (( verify_status == 0 )) && [[ -n "$rl" ]]; then
  if (( load )); then
    verify_out="--load needs a built assembly for '$assembly_name'. Publish the module first (publish/ or bin/)."
    verify_status=2
  else
    warn "No built assembly for '$assembly_name' (checked the module dir, publish/, bin/). Skipping 'rl module verify'; publish the module first."
  fi
elif (( verify_status == 0 )); then
  warn "No source launcher available. Rook has no supported public release; build <rook>/artifacts/rl-publish/rl and pass --source/--rl."
fi

if (( json )); then
  python3 - "$manifest" "$manifest_report" "$manifest_valid" "$manifest_id" \
    "$test_status" "$verify_status" "$verify_ran" "$load" "${test_csproj:-}" <<'PY'
import json,sys
manifest,report,valid,module_id,test_status,verify_status,verify_ran,load,test_project=sys.argv[1:]
data=json.loads(report)
payload={
  "manifest":manifest,
  "module":module_id or None,
  "valid":data.get("valid",False),
  "errors":data.get("errors",[]),
  "warnings":data.get("warnings",[]),
  "fields":data.get("fields",{}),
  "tests":{"ran":bool(test_project),"project":test_project or None,"exitCode":int(test_status)},
  "rlVerify":{"ran":verify_ran=="1","load":load=="1","exitCode":int(verify_status)},
}
json.dump(payload,sys.stdout,indent=2); print()
PY
else
  printf '%sModule%s %s\n' "$C_BOLD" "$C_RESET" "${manifest_id:-<unknown>}"
  python3 - "$manifest_report" <<'PY'
import json,sys
data=json.loads(sys.argv[1])
for key,value in data.get("fields",{}).items():
    print(f"  {key:<13} {value}")
for message in data.get("errors",[]):
    print(f"  error         {message}")
for message in data.get("warnings",[]):
    print(f"  warning       {message}")
PY
  if [[ -n "$verify_out" && $verify_status -ne 0 ]]; then
    printf '%srl module verify failed:%s\n' "$C_RED" "$C_RESET"
    printf '%s\n' "$verify_out"
  elif [[ $verify_status -eq 0 && -n "$verify_out" ]]; then
    printf '  rl verify     passed\n'
  fi

  if (( manifest_valid == 0 || test_status != 0 || verify_status != 0 )); then
    fail "Verification failed (manifest=$manifest_valid tests=$test_status rl=$verify_status)."
    exit 1
  fi
  ok "Verification passed"
fi

if (( manifest_valid == 0 || test_status != 0 || verify_status != 0 )); then
  exit 1
fi
exit 0
