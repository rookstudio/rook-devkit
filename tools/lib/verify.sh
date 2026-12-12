#!/usr/bin/env bash
# tools/rook verify
set -euo pipefail

path=""; run_tests=0; json=0; load=0; explicit_rl=""; source_root=""
trust_key=""; trust_mode=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tests) run_tests=1; shift ;;
    --json) json=1; shift ;;
    --load) load=1; shift ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --trust-key) trust_key="${2:-}"; shift 2 ;;
    --trust-mode) trust_mode="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook verify <dir|archive> [--tests] [--load] [--json] [--rl PATH]
                         [--source ROOT] [--trust-key PEM] [--trust-mode permissive|pinned]

Validates module.json against the source host rules, runs the module test
project when requested, and calls `rl module verify` when a launcher and a
built assembly are available. --load asks that command to stage the package in
a temporary root and prove entry/registration; that executes module code.
--trust-key verifies a signed package; --trust-mode pinned requires a signature.
The same values can come from RL_MODULE_TRUST_KEY and RL_MODULE_TRUST_MODE.

Rook has no supported public release. A source launcher is required for
--load; an installed contract-2 `rl` is not a supported host.
EOF
      exit 0 ;;
    -*) die "Unknown verify option '$1'." ;;
    *) path="$1"; shift ;;
  esac
done

need_arg "$path" "module directory or archive"
[[ -e "$path" ]] || die "'$path' does not exist."
if [[ -n "$trust_key" && ! -f "$trust_key" ]]; then
  die "--trust-key '$trust_key' does not exist."
fi
if [[ -n "$trust_mode" && "$trust_mode" != "permissive" && "$trust_mode" != "pinned" ]]; then
  die "--trust-mode must be permissive or pinned."
fi

tmp=""; cleanup() { if [[ -n "$tmp" ]]; then rm -rf "$tmp"; fi; return 0; }
trap cleanup EXIT

work="$path"
if [[ -f "$path" ]]; then
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/rook-verify.XXXXXX")"
  python3 "$DEVKIT_ROOT/tools/lib/archive.py" extract "$path" "$tmp" \
    || die "Could not extract '$path'."
  work="$tmp"
fi

if [[ ! -f "$work/module.json" ]]; then
  candidate="$(find "$work" -maxdepth 2 -name module.json -print -quit 2>/dev/null || true)"
  [[ -n "$candidate" ]] || die "No module.json found in '$path'."
  work="$(dirname "$candidate")"
fi

manifest="$work/module.json"
project_dir="$work"
test_csproj="$(find "$project_dir/tests" -name '*.Tests.csproj' -print -quit 2>/dev/null || true)"
if [[ -z "$test_csproj" ]]; then
  test_csproj="$(find "$project_dir" -maxdepth 3 -name '*.Tests.csproj' -print -quit 2>/dev/null || true)"
fi

# The Python checker mirrors ModuleManifestReader in the source host. It is
# deliberately one implementation shared by verify, new-game and the tests.
manifest_report="$(python3 "$DEVKIT_ROOT/tools/lib/manifest_check.py" "$manifest" 2>/dev/null || true)"
if [[ -z "$manifest_report" ]]; then
  die "Could not parse '$manifest' as JSON."
fi
manifest_valid="$(python3 -c 'import json,sys; print(1 if json.load(sys.stdin).get("valid") else 0)' <<<"$manifest_report")"
manifest_id="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("fields",{}).get("id") or "")' <<<"$manifest_report")"
signed="$(python3 -c 'import json,sys; print(1 if json.load(sys.stdin).get("signed") else 0)' <<<"$manifest_report" 2>/dev/null || printf 0)"
if (( signed )) && [[ -z "$trust_key" && -z "${RL_MODULE_TRUST_KEY:-}" ]]; then
  warn "This package is signed. Pass --trust-key <publisher.pem> (or set RL_MODULE_TRUST_KEY) or the launcher will reject the signature."
fi
assembly_name="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("fields",{}).get("assembly") or "")' <<<"$manifest_report")"

test_status=0
if (( run_tests )) && (( manifest_valid == 0 )); then
  warn "Manifest is invalid; skipping the test project and the launcher probe."
elif (( run_tests )); then
  if [[ -n "$test_csproj" ]]; then
    info "Running $test_csproj"
    set +e
    run_timeout 300 dotnet test "$(to_native_path "$test_csproj")" --nologo
    test_status=$?
    set -e
  else
    warn "No test project found; conformance was not run."
  fi
fi

verify_status=0; verify_out=""; verify_ran=0; verify_dir=""
if (( manifest_valid != 0 )) && [[ -n "$assembly_name" ]]; then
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

if (( manifest_valid != 0 )); then
  if ! rook_root="$(find_rook_root "$source_root")"; then rook_root=""; fi
  if [[ -n "$explicit_rl" ]]; then
    rl="$explicit_rl"
  else
    rl="$(resolve_rl "$rook_root" "" 2>/dev/null || true)"
  fi

  if (( load )) && [[ -z "$rl" ]]; then
    verify_out="--load needs the built contract-3 launcher. Rook has no supported public release; build <rook>/artifacts/rl-publish/rl (or rl.exe) and pass --source/--rl."
    verify_status=2
  fi

  if (( verify_status == 0 )) && [[ -n "$rl" && -n "$verify_dir" ]]; then
    rl_line="$(run_soft 15 "$rl" --version | head -1)"
    help_text="$(run_soft 15 "$rl" module verify --help 2>&1)"
    if (( load )) && ! grep -q -- '--load' <<<"$help_text"; then
      verify_out="The launcher at $rl (${rl_line:-no version}) does not support 'rl module verify --load'. That probe exists in contract-3 source builds. Rerun without --load, or pass --rl <built contract-3 binary>."
      verify_status=2
    else
      # A mixed-contract installed module root can stall the launcher; verify in a
      # clean module root. The package being verified is passed by path, not loaded
      # from the root.
      clean_root="$(mktemp -d "${TMPDIR:-/tmp}/rook-verify-modules.XXXXXX")"
      key_env=""
      [[ -n "$trust_key" ]] && key_env="$(to_native_path "$trust_key")"
      set +e
      if (( load )); then
        verify_out="$(
          RL_MODULES="$(to_native_path "$clean_root")"
          export RL_MODULES
          [[ -z "$key_env" ]] || export RL_MODULE_TRUST_KEY="$key_env"
          [[ -z "$trust_mode" ]] || export RL_MODULE_TRUST_MODE="$trust_mode"
          run_timeout 60 "$rl" module verify "$(to_native_path "$verify_dir")" --load 2>&1
        )"
      else
        verify_out="$(
          RL_MODULES="$(to_native_path "$clean_root")"
          export RL_MODULES
          [[ -z "$key_env" ]] || export RL_MODULE_TRUST_KEY="$key_env"
          [[ -z "$trust_mode" ]] || export RL_MODULE_TRUST_MODE="$trust_mode"
          run_timeout 60 "$rl" module verify "$(to_native_path "$verify_dir")" 2>&1
        )"
      fi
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
    warn "No source launcher available. Rook has no supported public release; build <rook>/artifacts/rl-publish/rl (or rl.exe) and pass --source/--rl."
  fi
else
  warn "Manifest is invalid; skipping the launcher probe."
fi

if (( json )); then
  python3 - "$manifest" "$manifest_report" "$test_status" "$verify_status" \
    "$verify_ran" "$load" "${test_csproj:-}" "$run_tests" <<'PY'
import json,sys
manifest,report,test_status,verify_status,verify_ran,load,test_project,run_tests=sys.argv[1:]
data=json.loads(report)
payload={
  "manifest":manifest,
  "module":data.get("fields",{}).get("id") or None,
  "valid":data.get("valid",False),
  "signed":data.get("signed",False),
  "errors":data.get("errors",[]),
  "warnings":data.get("warnings",[]),
  "fields":data.get("fields",{}),
  "tests":{"ran":run_tests=="1" and bool(test_project) and data.get("valid",False),
           "project":test_project or None,"exitCode":int(test_status)},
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
