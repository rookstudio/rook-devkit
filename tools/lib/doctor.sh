#!/usr/bin/env bash
# tools/rook doctor [--root ROOK_ROOT] [--json]
set -euo pipefail

root_arg=""; json=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root|--source) root_arg="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook doctor [--root ROOK_ROOT] [--json]

Checks the host toolchain, source contract line, SDK package availability, and
the current launcher release. A source checkout is optional and only needed for
platform work.
EOF
      exit 0 ;;
    *) die "Unknown doctor option '$1'." ;;
  esac
done

if ! rook_root="$(find_rook_root "$root_arg")"; then exit 1; fi
source_contract="$(source_contract_version "$rook_root" 2>/dev/null || true)"
source_package="$(source_package_version "$rook_root" 2>/dev/null || true)"

check_status=(); check_name=(); check_detail=(); check_fix=()
add_check() {
  check_status+=("$1"); check_name+=("$2"); check_detail+=("$3"); check_fix+=("${4:-}")
}
status_rank() { case "$1" in FAIL) echo 4;; WARN) echo 3;; INFO) echo 2;; PASS) echo 1;; *) echo 0;; esac; }

if (( BASH_VERSINFO[0] >= 4 )); then
  add_check PASS "bash" "bash ${BASH_VERSION}" ""
else
  add_check FAIL "bash" "bash ${BASH_VERSION:-unknown}; need Bash 4+"     "Install Bash 4+ or Git Bash for Windows."
fi

add_check PASS "os" "${ROOK_HOST_OS:-unknown}" ""
for tool in git python3; do
  if have "$tool"; then
    add_check PASS "$tool" "$("$tool" --version 2>/dev/null | head -1)" ""
  else
    add_check FAIL "$tool" "not found" "Install $tool."
  fi
done
for tool in jq curl openssl; do
  if have "$tool"; then
    detail="$("$tool" --version 2>/dev/null | head -1)"
    if [[ "$tool" == "openssl" ]]; then detail="$("$tool" version 2>/dev/null | head -1)"; fi
    add_check PASS "$tool" "$detail" ""
  else
    add_check INFO "$tool" "not found"       "Optional: curl enables the NuGet check; openssl is needed only when signing."
  fi
done

dotnet_version=""
if have dotnet; then
  dotnet_version="$(dotnet --version 2>/dev/null || true)"
fi
if [[ "$dotnet_version" =~ ^11\.0\.([0-9]+)$ ]] && (( 10#${BASH_REMATCH[1]} >= 101 )); then
  add_check PASS "dotnet" "$dotnet_version" ""
else
  add_check FAIL "dotnet" "${dotnet_version:-not found}" "Install the stable .NET 11 SDK (11.0.101 or later in the 11.0 line)."
fi

for tool in cargo protoc; do
  if have "$tool"; then
    add_check PASS "$tool" "$($tool --version 2>/dev/null | head -1)" ""
  else
    add_check INFO "$tool" "not found" "Optional for module work; needed only for the full launcher/daemon gate."
  fi
done

if have flutter; then
  add_check PASS "flutter" "$(flutter --version 2>/dev/null | head -1)" ""
else
  add_check INFO "flutter" "not found" "Optional for the desktop package step; CLI and modules still build."
fi

if [[ -n "$rook_root" ]]; then
  add_check PASS "rook checkout" "$rook_root" ""
  add_check PASS "source contract" "ModuleContract.Version=$source_contract, package=$source_package" ""
else
  add_check INFO "rook checkout" "not found" \
    "Optional for module work; platform contributors can pass --root or set ROOK_ROOT."
fi

installed_rl=""
installed_line=""
installed_contract=""
if installed_command="$(find_installed_rl)"; then
  installed_rl="$installed_command"
  installed_line="$(run_soft 15 "$installed_command" --version | head -1)"
  installed_contract="$(sed -n 's/.*module contract \([0-9][0-9]*\).*/\1/p' <<<"$installed_line" | head -1)"
  if [[ "$installed_contract" != "5" ]]; then
    add_check WARN "installed rl" "$installed_rl -> ${installed_line:-no version}; module contract ${installed_contract:-unknown} is not the current contract 5" \
      "Install the current Rook launcher release; contract 5 is the module target."
  else
    add_check PASS "installed rl" "$installed_rl -> ${installed_line:-no version}" ""
  fi
else
  add_check INFO "installed rl" "not on PATH" "Not required; source development uses <rook>/artifacts/rl-publish/rl."
fi

built_line=""; built_rl=""
if [[ -n "$rook_root" ]]; then
  built_rl="$(find_built_rl "$rook_root" || true)"
fi
if [[ -n "$built_rl" ]]; then
  built_line="$(run_soft 15 "$built_rl" --version | head -1)"
  add_check PASS "built rl" "$built_rl -> ${built_line:-no version}" ""
elif [[ -n "$rook_root" ]]; then
  add_check WARN "built rl" "no artifacts/rl-publish/rl or rl.exe"     "Build the launcher, e.g. ./gate.sh --app-only."
fi
if [[ -z "$built_rl" && "$installed_contract" != "5" ]]; then
  add_check FAIL "contract-5 launcher" "no built source launcher and no installed contract-5 rl" \
    "Install the current Rook launcher release, or build the checkout's artifacts/rl-publish/rl."
fi

# Contract line comparison.
built_contract="$(sed -n 's/.*module contract \([0-9][0-9]*\).*/\1/p' <<<"$built_line" | head -1)"
if [[ -n "$source_contract" && -n "$installed_contract" && "$source_contract" != "$installed_contract" ]]; then
  add_check WARN "contract lines" "installed=$installed_contract source=$source_contract" \
    "The installed line is not the source line; use the built source binary."
fi
if [[ -n "$source_contract" && -n "$built_contract" && "$source_contract" != "$built_contract" ]]; then
  add_check WARN "built contract" "built=$built_contract source=$source_contract" \
    "Rebuild the launcher before smoke testing."
fi

# NuGet availability of the source package.
if [[ -n "$source_package" ]] && have curl; then
  nuget_versions="$(curl -fsS --max-time 6 \
    "https://api.nuget.org/v3-flatcontainer/re.module.contracts/index.json" 2>/dev/null || true)"
  if [[ -n "$nuget_versions" ]] && python3 -c '
import json,sys
try:
    versions=json.load(sys.stdin).get("versions",[])
except Exception:
    sys.exit(1)
sys.exit(0 if sys.argv[1] in versions else 1)
' "$source_package" <<<"$nuget_versions"
  then
    add_check PASS "nuget sdk" "Re.Module.Contracts $source_package is published" ""
  else
    add_check INFO "nuget sdk" "Re.Module.Contracts $source_package is not on nuget.org" \
      "Use the released SDK package when it is published; the checkout feed is only for source work."
  fi
fi

if [[ -n "$rook_root" && -n "$source_package" ]]; then
  if [[ -f "$rook_root/artifacts/sdk-feed/Re.Module.Contracts.$source_package.nupkg" ]]; then
    add_check PASS "local sdk feed" "$rook_root/artifacts/sdk-feed has $source_package" ""
  else
    add_check WARN "local sdk feed" "no $source_package package" \
      "Run (cd \$ROOK_ROOT && scripts/pack-sdk.sh) for package-shaped source builds."
  fi
fi

# Installed module skew.
mods_root="$(user_module_root 2>/dev/null || true)"
if [[ -z "$mods_root" ]]; then
  add_check INFO "installed modules" "home directory is unavailable" \
    "Set HOME or RL_MODULES to inspect installed modules."
elif [[ -d "$mods_root" ]]; then
  skew_report="$(python3 - "$mods_root" "${source_contract:-}" <<'PY'
import json,os,sys
root=sys.argv[1]; source=sys.argv[2]
total=0; skew=[]; bad=[]
for name in sorted(os.listdir(root)):
    path=os.path.join(root,name,"module.json")
    if not os.path.isfile(path):
        continue
    total+=1
    try:
        data=json.load(open(path,encoding="utf-8"))
    except Exception as exc:
        bad.append(f"{name}: {exc}"); continue
    api=data.get("minHostApi")
    if source and str(api)!=str(source):
        skew.append(f"{data.get('id',name)}@minHostApi={api}")
print(f"{total}\t{len(skew)}\t{','.join(skew)}\t{';'.join(bad)}")
PY
)"
  IFS=$'\t' read -r mod_total mod_skew mod_ids mod_bad <<<"$skew_report"
  if (( mod_skew > 0 )); then
    add_check INFO "installed modules" \
      "$mod_skew of $mod_total are from another host line: $mod_ids" \
      "Use a launcher release that matches the module line, or RL_MODULES with an empty directory for quiet source commands."
  elif [[ -n "$source_contract" ]]; then
    add_check PASS "installed modules" "$mod_total module(s) in $mods_root match the source line" ""
  else
    add_check INFO "installed modules" "$mod_total module(s) in $mods_root; no source checkout to compare" \
      "Pass --root or set ROOK_ROOT to check the installed set against a source line."
  fi
  if [[ -n "$mod_bad" ]]; then
    add_check WARN "module manifests" "unreadable: $mod_bad" "Fix or remove the malformed module directory."
  fi
else
  add_check PASS "installed modules" "no user module root at $mods_root" ""
fi

if [[ -n "${RL_MODULES:-}" ]]; then
  add_check PASS "RL_MODULES" "$RL_MODULES" "Bundled modules are not added when this is set."
fi

failures=0; warnings=0
for s in "${check_status[@]}"; do
  case "$s" in FAIL) failures=$((failures+1));; WARN) warnings=$((warnings+1));; esac
done

if (( json )); then
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  {
    for i in "${!check_status[@]}"; do
      printf '%s\t%s\t%s\t%s\n' \
        "${check_status[$i]}" "${check_name[$i]}" \
        "${check_detail[$i]}" "${check_fix[$i]}"
    done
  } >"$tmp"
  python3 - "$tmp" "$DEVKIT_VERSION" "$rook_root" "$source_contract" "$source_package" \
    "$installed_line" "$built_line" "$warnings" "$failures" <<'PY'
import json,sys
rows=[]
for line in open(sys.argv[1],encoding="utf-8"):
    status,name,detail,fix=line.rstrip("\n").split("\t")
    rows.append({"status":status,"name":name,"detail":detail,"fix":fix})
payload={
    "devkit":sys.argv[2],
    "rookRoot":sys.argv[3],
    "source":{"contract":sys.argv[4] or None,"package":sys.argv[5] or None},
    "installed":{"version":sys.argv[6] or None},
    "built":{"version":sys.argv[7] or None},
    "checks":rows,
    "warnings":int(sys.argv[8]),
    "failures":int(sys.argv[9]),
}
json.dump(payload,sys.stdout,indent=2); print()
PY
  rm -f "$tmp"
else
  printf '%sRook Devkit doctor %s%s\n' "$C_BOLD" "$DEVKIT_VERSION" "$C_RESET"
  for i in "${!check_status[@]}"; do
    s="${check_status[$i]}"
    case "$s" in
      PASS) color="$C_GREEN";;
      INFO) color="$C_BLUE";;
      WARN) color="$C_YELLOW";;
      FAIL) color="$C_RED";;
      *) color="";;
    esac
    printf '%s%-4s%s %-18s %s\n' "$color" "$s" "$C_RESET" "${check_name[$i]}" "${check_detail[$i]}"
    if [[ -n "${check_fix[$i]}" && "$s" != PASS ]]; then
      printf '      fix: %s\n' "${check_fix[$i]}"
    fi
  done
  printf '\n%d warning(s), %d failure(s)\n' "$warnings" "$failures"
  if [[ -n "$source_contract" && -n "${installed_contract:-}" && "$source_contract" != "$installed_contract" ]]; then
    printf 'platform work: use %s for source commands.\n' \
      "${built_rl:-<rook>/artifacts/rl-publish/rl}"
  fi
fi

if (( failures > 0 )); then exit 1; fi
exit 0
