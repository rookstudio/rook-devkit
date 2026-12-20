#!/usr/bin/env bash
# Devkit gate. Runs the checks a skill/tool change must pass.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DEVKIT_ROOT="$ROOT"
export DEVKIT_ROOT
# Shared helpers include the Windows python/python3 shim and timeout guard.
source tools/lib/common.sh

lint_only=0
[[ "${1:-}" == "--lint-only" ]] && lint_only=1

pass=0; fail=0
okay() { printf 'ok   %s\n' "$*"; pass=$((pass+1)); }
bad()  { printf 'FAIL %s\n' "$*" >&2; fail=$((fail+1)); }

# 1. Skill frontmatter and H1.
if ( source tools/lib/common.sh; validate_skills "$ROOT" ); then
  okay "skill frontmatter"
else
  bad "skill frontmatter"
fi

# 2. Markdown relative links resolve.
if python3 - "$ROOT" <<'PY'
import os,re,sys
root=sys.argv[1]; errors=[]
link=re.compile(r'\[[^\]]*\]\(([^)]+)\)')
for base,dirs,files in os.walk(root):
    dirs[:]=[d for d in dirs if d not in ('.git','bin','obj','artifacts')
             and not os.path.isdir(os.path.join(base,d,'.git'))]
    for name in files:
        if not name.endswith('.md'): continue
        path=os.path.join(base,name)
        text=open(path,encoding='utf-8').read()
        for target in link.findall(text):
            target=target.strip()
            if not target or target.startswith(('#','http://','https://','mailto:','data:')):
                continue
            target=target.split('#',1)[0].split('?',1)[0]
            resolved=os.path.normpath(os.path.join(base,target))
            if not os.path.exists(resolved):
                errors.append(f"{os.path.relpath(path,root)} -> {target}")
if errors:
    print("broken links:", *errors, sep="\n  ", file=sys.stderr)
    sys.exit(1)
PY
then okay "markdown links"; else bad "markdown links"; fi

# 3. Shell syntax, and ShellCheck when installed.
shell_files=()
while IFS= read -r -d '' file; do shell_files+=("$file"); done \
  < <(find tools tests .github -type f \( -name '*.sh' -o -path 'tools/rook' \) -print0)
syntax_ok=1
for file in "${shell_files[@]}"; do
  bash -n "$file" || { bad "bash -n $file"; syntax_ok=0; }
done
(( syntax_ok )) && okay "bash syntax (${#shell_files[@]} files)"

if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -S warning "${shell_files[@]}"; then okay "shellcheck"; else bad "shellcheck"; fi
else
  printf 'skip shellcheck (not installed)\n'
fi

# 4. Doctor JSON is valid and exits without a crash (warnings allowed).
doctor_json="$(mktemp -d)/doctor.json"
doctor_err="$(mktemp -d)/doctor.err"
if ./tools/rook doctor --json > "$doctor_json" 2>"$doctor_err"; then
  doctor_exit=0
else
  doctor_exit=$?
fi
if [[ $doctor_exit -le 1 ]] && python3 -c 'import json,sys;json.load(open(sys.argv[1]))' "$doctor_json"; then
  okay "doctor --json"
else
  bad "doctor --json (exit $doctor_exit)"
  cat "$doctor_err" >&2 || true
fi
rm -rf "$(dirname "$doctor_json")"

# 5. Install-skills into a temporary directory.
tmp_skills="$(mktemp -d)"
if ./tools/rook install-skills --dir "$tmp_skills" >/dev/null 2>&1 \
  && [[ -f "$tmp_skills/rook-orientation/SKILL.md" ]] \
  && [[ -f "$tmp_skills/rook-troubleshooting/SKILL.md" ]]; then
  okay "install-skills"
else
  bad "install-skills"
fi
rm -rf "$tmp_skills"

# 5b. Agent wrappers: help stays local, map reads the real file, capabilities parses the envelope.
tmp_wrappers="$(mktemp -d)"
wrappers_ok=1
for wrapper in watch bench capabilities map grants; do
  if ! ./tools/rook "$wrapper" --help >/dev/null 2>&1; then
    bad "tools/rook $wrapper --help"
    wrappers_ok=0
  fi
done
if ! ./tools/rook schema --grants --help >/dev/null 2>&1; then
  bad "tools/rook schema --grants --help"
  wrappers_ok=0
fi
if ./tools/rook map >"$tmp_wrappers/map.out" 2>/dev/null \
  && grep -q 'docs/CAPABILITY-MAP.md' "$tmp_wrappers/map.out"; then
  :
else
  bad "tools/rook map does not print the capability map path"
  wrappers_ok=0
fi
if (( wrappers_ok )); then
  okay "agent wrapper help and map"
fi

caps_rl="${RL_BINARY:-}"
if [[ -z "$caps_rl" ]]; then
  caps_root="$(find_rook_root "" 2>/dev/null || true)"
  caps_rl="$(resolve_rl "$caps_root" "" 2>/dev/null || true)"
fi
if [[ -n "$caps_rl" ]]; then
  if ./tools/rook capabilities --json --rl "$caps_rl" \
       >"$tmp_wrappers/capabilities.json" 2>"$tmp_wrappers/capabilities.err" \
    && python3 - "$tmp_wrappers/capabilities.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    document = json.load(handle)
roots = document.get("roots")
if not isinstance(roots, list) or not roots:
    raise SystemExit("capabilities JSON has no roots")
routes = [command.get("route") for root in roots for command in root.get("commands") or []]
if document.get("commandCount") != len(routes) or not any(
    route in ("status", "commands") for route in routes
):
    raise SystemExit("capabilities JSON route set is inconsistent")
PY
  then
    okay "capabilities --json"
  else
    bad "capabilities --json"
    cat "$tmp_wrappers/capabilities.err" >&2 || true
  fi
else
  printf 'skip capabilities --json (no module-contract rl)\n'
fi

# 5c. Mock rl proves the grants wrapper and schema delegation without a real launcher.
mock_dir="$tmp_wrappers/mock-module"
mkdir -p "$mock_dir"
mock_schema="$tmp_wrappers/grants.schema.json"
printf '%s' '{"$schema":"https://json-schema.org/draft/2020-12/schema","title":"mock grants","schemaVersion":1}' >"$mock_schema"
mock_envelope="$tmp_wrappers/grants-envelope.json"
cat >"$mock_envelope" <<'JSON'
{"data":{"payload":{"path":"/tmp/mock-module","moduleId":"mock","schemaVersion":1,"grantCount":2,"summary":["state settings (1048576 bytes)","origin api -> https://example.com:443/v1"],"valid":true}}}
JSON
mock_rl="$tmp_wrappers/mock-rl"
mock_log="$tmp_wrappers/mock-rl.log"
cat >"$mock_rl" <<'SH'
#!/usr/bin/env bash
seen_module=0; seen_grants=0; schema=0; json=0; module=""; output=""; raw_args="$*"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-color) shift ;;
    --json) json=1; shift ;;
    --schema) schema=1; shift ;;
    --output) output="${2:-}"; shift 2 ;;
    module) seen_module=1; shift ;;
    grants) seen_grants=1; shift ;;
    *) [[ -n "$module" ]] || module="$1"; shift ;;
  esac
done
printf '%s\n' "$raw_args" >> "$MOCK_LOG"
if (( seen_module && seen_grants && schema )); then
  if [[ -n "$output" ]]; then
    cat "$MOCK_SCHEMA" >"$output"
  else
    cat "$MOCK_SCHEMA"
  fi
  exit 0
fi
if (( seen_module && seen_grants && json )) && [[ -d "$module" ]]; then
  cat "$MOCK_ENVELOPE"
  exit 0
fi
echo "mock rl: unexpected args: $*" >&2
exit 64
SH
chmod +x "$mock_rl"
if MOCK_LOG="$mock_log" MOCK_SCHEMA="$mock_schema" MOCK_ENVELOPE="$mock_envelope" \
     ./tools/rook grants "$mock_dir" --rl "$mock_rl" \
     >"$tmp_wrappers/grants.out" 2>"$tmp_wrappers/grants.err" \
  && grep -q '^Module: mock$' "$tmp_wrappers/grants.out" \
  && grep -q '^Grants: 2 ' "$tmp_wrappers/grants.out" \
  && grep -q '^Summary:$' "$tmp_wrappers/grants.out" \
  && grep -q '^  state settings (1048576 bytes)$' "$tmp_wrappers/grants.out" \
  && grep -q -- '--json module grants' "$mock_log"; then
  if MOCK_LOG="$mock_log" MOCK_SCHEMA="$mock_schema" MOCK_ENVELOPE="$mock_envelope" \
       ./tools/rook grants "$mock_dir" --json --rl "$mock_rl" \
       >"$tmp_wrappers/grants.json" 2>"$tmp_wrappers/grants-json.err" \
    && python3 - "$tmp_wrappers/grants.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    document = json.load(handle)
payload = ((document.get("data") or {}).get("payload")) or {}
if payload.get("moduleId") != "mock" or payload.get("grantCount") != 2:
    raise SystemExit("grants --json payload is inconsistent")
PY
  then
    okay "grants wrapper mock"
  else
    bad "grants --json wrapper mock"
    cat "$tmp_wrappers/grants-json.err" >&2 || true
  fi
else
  bad "grants wrapper mock"
  cat "$tmp_wrappers/grants.err" >&2 || true
fi

if MOCK_LOG="$mock_log" MOCK_SCHEMA="$mock_schema" MOCK_ENVELOPE="$mock_envelope" \
     ./tools/rook grants --schema --rl "$mock_rl" >"$tmp_wrappers/grants-schema.out" 2>"$tmp_wrappers/grants-schema.err" \
  && cmp -s "$tmp_wrappers/grants-schema.out" "$mock_schema" \
  && MOCK_LOG="$mock_log" MOCK_SCHEMA="$mock_schema" MOCK_ENVELOPE="$mock_envelope" \
     ./tools/rook schema --grants --rl "$mock_rl" >"$tmp_wrappers/schema-grants.out" 2>"$tmp_wrappers/schema-grants.err" \
  && cmp -s "$tmp_wrappers/schema-grants.out" "$mock_schema" \
  && MOCK_LOG="$mock_log" MOCK_SCHEMA="$mock_schema" MOCK_ENVELOPE="$mock_envelope" \
     ./tools/rook schema --grants --output "$tmp_wrappers/schema-grants-file.json" --rl "$mock_rl" \
     >"$tmp_wrappers/schema-grants-output.out" 2>"$tmp_wrappers/schema-grants-output.err" \
  && cmp -s "$tmp_wrappers/schema-grants-file.json" "$mock_schema"; then
  okay "schema --grants exact bytes"
else
  bad "schema --grants exact bytes"
  cat "$tmp_wrappers/grants-schema.err" "$tmp_wrappers/schema-grants.err" \
    "$tmp_wrappers/schema-grants-output.err" 2>/dev/null >&2 || true
fi
rm -rf "$tmp_wrappers"

# 6. Friction log is local, structured and refuses a secret.
tmp_friction="$(mktemp -d)"
if ./tools/rook friction init --project "$tmp_friction" >/dev/null 2>&1 \
  && ./tools/rook friction add "Check friction" --project "$tmp_friction" \
       --area tooling --observed "a missing seam" --seam "a shared seam" >/dev/null 2>&1 \
  && grep -q 'Check friction' "$tmp_friction/ROOK-FRICTION.md"; then
  if ./tools/rook friction add "Leak" --project "$tmp_friction" --area test \
       --observed "token=abcdef1234567890" >/dev/null 2>&1; then
    bad "friction secret guard"
  else
    okay "friction log"
  fi
else
  bad "friction log"
fi
rm -rf "$tmp_friction"

# 7. No second audit policy and no second registry add writer.
policy_refs=""
if command -v rg >/dev/null 2>&1; then
  policy_refs="$(rg -n 'audit_policy' tools skills 2>/dev/null || true)"
else
  policy_refs="$(grep -Rn 'audit_policy' tools skills 2>/dev/null || true)"
fi
if [[ -z "$policy_refs" ]]; then
  okay "no audit_policy references"
else
  bad "audit_policy is still referenced"
  printf '%s\n' "$policy_refs" >&2
fi
if grep -Eq 'tarfile|json\.dump|tar -[tx]' tools/lib/registry.sh; then
  bad "registry add contains a tar/manifest writer"
else
  okay "registry add delegates to the native writer"
fi

# 8. A missing native dev module fails actionably; there is no silent fallback.
tmp_missing="$(mktemp -d)"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp_missing/rl"
chmod +x "$tmp_missing/rl"
if ./tools/rook audit "$tmp_missing" --rl "$tmp_missing/rl" >/dev/null 2>"$tmp_missing/err"; then
  bad "audit without the native dev module did not fail"
elif grep -q "optional native 'dev' module" "$tmp_missing/err"; then
  okay "missing native dev module is actionable"
else
  bad "missing native dev module message"
  cat "$tmp_missing/err" >&2
fi
rm -rf "$tmp_missing"

# 9. Scaffold and prove a module through the installed/built launcher.
if (( lint_only )); then
  printf 'skip scaffold (--lint-only)\n'
else
  rook_root="${ROOK_ROOT:-}"
  [[ -n "$rook_root" ]] || rook_root="$(find_rook_root "" 2>/dev/null || true)"
  rl="${RL_BINARY:-}"
  [[ -n "$rl" ]] || rl="$(resolve_rl "$rook_root" "" 2>/dev/null || true)"
  if [[ -n "$rl" ]]; then
    native_dev=0
    dev_help="$("$rl" --no-color dev --help 2>/dev/null || true)"
    case "$dev_help" in *"rl dev audit"*) native_dev=1 ;; esac

    tmp_game="$(mktemp -d)"
    if ./tools/rook new-game Devkit.Check --output "$tmp_game" --rl "$rl" --no-test >/tmp/rook-devkit-new.log 2>&1; then
      if ./tools/rook check "$tmp_game/Devkit.Check" --tests --load --rl "$rl" >/tmp/rook-devkit-check.log 2>&1; then
        okay "game scaffold + native check"
      else
        bad "game scaffold + native check"
        tail -30 /tmp/rook-devkit-check.log 2>/dev/null >&2 || true
      fi

      if (( native_dev )); then
        if ./tools/rook dev "$tmp_game/Devkit.Check" --rl "$rl" -- --json commands >/tmp/rook-devkit-dev.log 2>&1; then
          okay "native dev run"
        else
          bad "native dev run"
          tail -30 /tmp/rook-devkit-dev.log 2>/dev/null >&2 || true
        fi

        drift_dir="$tmp_game/Devkit.Check"
        if ./tools/rook audit "$drift_dir" --no-tests --json --rl "$rl" \
             >"$tmp_game/wrapper.json" 2>"$tmp_game/wrapper.err" \
          && "$rl" --no-color --json dev audit "$drift_dir" --no-tests \
             --report "$tmp_game/native.json" >"$tmp_game/native-envelope.json" 2>"$tmp_game/native.err"; then
          if python3 - "$tmp_game/wrapper.json" "$tmp_game/native.json" <<'PY'
import json
import sys

def load(path):
    with open(path, encoding="utf-8") as handle:
        document = json.load(handle)
    data = document.get("data") if isinstance(document.get("data"), dict) else document
    return data.get("payload") or data

wrapper = load(sys.argv[1])
native = load(sys.argv[2])

def checks(value):
    return [(check.get("name"), check.get("status")) for check in value.get("checks") or []]

problems = []
for key in ("tier", "succeeded", "hard", "warnings"):
    if wrapper.get(key) != native.get(key):
        problems.append(f"{key}: wrapper={wrapper.get(key)!r} native={native.get(key)!r}")
if checks(wrapper) != checks(native):
    problems.append(f"checks: wrapper={checks(wrapper)!r} native={checks(native)!r}")
if problems:
    print("native audit drift:", *problems, sep="\n  ", file=sys.stderr)
    raise SystemExit(1)
PY
          then
            okay "tools/rook audit matches rl dev audit"
          else
            bad "tools/rook audit matches rl dev audit"
          fi
        else
          bad "native audit drift (a native audit did not complete)"
          tail -30 "$tmp_game/wrapper.err" "$tmp_game/native.err" 2>/dev/null >&2 || true
        fi
      else
        printf 'skip native dev/audit/drift (optional dev module not installed for %s)\n' "$rl"
      fi

      if ./tools/rook verify "$tmp_game/Devkit.Check" --tests --load --rl "$rl" >/tmp/rook-devkit-verify.log 2>&1; then
        okay "game scaffold + native verify"
      else
        bad "game scaffold + native verify"
        tail -30 /tmp/rook-devkit-verify.log 2>/dev/null >&2 || true
      fi
    else
      bad "game scaffold"
      tail -30 /tmp/rook-devkit-new.log 2>/dev/null >&2 || true
    fi

    if "$rl" module new --help 2>&1 | grep -q -- '--template'; then
      if ./tools/rook new-game Devkit.Extension --template extension --output "$tmp_game" --rl "$rl" --no-test >/tmp/rook-devkit-ext-new.log 2>&1 \
        && ./tools/rook verify "$tmp_game/Devkit.Extension" --tests --load --rl "$rl" >/tmp/rook-devkit-ext-verify.log 2>&1; then
        okay "extension scaffold + native check/verify"
      else
        bad "extension scaffold + native check/verify"
        tail -30 /tmp/rook-devkit-ext-new.log /tmp/rook-devkit-ext-verify.log 2>/dev/null >&2 || true
      fi
    else
      printf 'skip extension scaffold (launcher has no --template)\n'
    fi
    rm -rf "$tmp_game"
  else
    printf 'skip scaffold (no module-contract rl; install a launcher release or set ROOK_ROOT)\n'
  fi
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
(( fail == 0 ))
