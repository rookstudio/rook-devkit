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

# 3b. Python helpers parse and exercise the cross-platform paths.
if python3 - <<'PY'
import pathlib
for path in (pathlib.Path("tools/lib/manifest_check.py"), pathlib.Path("tools/lib/archive.py")):
    compile(path.read_text(encoding="utf-8"), str(path), "exec")
PY
then
  okay "python helpers"
else
  bad "python helpers"
fi

# 3c. Manifest validator catches host-level errors before a build.
tmp_manifest="$(mktemp -d)"
cat >"$tmp_manifest/module.json" <<'JSON'
{"schemaVersion":3,"kind":"game","id":"acme","version":"0.1.0","assembly":"Acme.dll","entry":"Acme.Module","minHostApi":3,"contributes":{"games":[{"id":"eco:acme","name":"Acme"}]}}
JSON
if python3 tools/lib/manifest_check.py "$tmp_manifest/module.json" >/dev/null; then
  okay "manifest valid"
else
  bad "manifest valid"
fi
python3 - "$tmp_manifest/module.json" <<'PY'
import json,sys
path=sys.argv[1]
data=json.load(open(path,encoding="utf-8"))
data["unknownField"]=True
json.dump(data,open(path,"w",encoding="utf-8"))
PY
if python3 tools/lib/manifest_check.py "$tmp_manifest/module.json" >/dev/null 2>&1; then
  bad "manifest rejects unknown fields"
else
  okay "manifest rejects unknown fields"
fi
cat >"$tmp_manifest/module.json" <<'JSON'
{"schemaVersion":3,"kind":"game","id":"acme","version":"0.1.0","assembly":"Acme.dll","entry":"Acme.Module","minHostApi":3,"contributes":{"games":[{"id":"acme","name":"Acme"}]}}
JSON
if python3 tools/lib/manifest_check.py "$tmp_manifest/module.json" >/dev/null 2>&1; then
  bad "manifest requires eco: game ids"
else
  okay "manifest requires eco: game ids"
fi
rm -rf "$tmp_manifest"

# 3d. Deterministic archive round-trip (replaces GNU tar and sha256sum).
tmp_archive="$(mktemp -d)"
mkdir -p "$tmp_archive/src/acme"
printf 'hello\n' >"$tmp_archive/src/acme/payload.txt"
python3 tools/lib/archive.py create "$tmp_archive/acme.tar.gz" "$tmp_archive/src" acme
python3 tools/lib/archive.py extract "$tmp_archive/acme.tar.gz" "$tmp_archive/out"
if cmp "$tmp_archive/src/acme/payload.txt" "$tmp_archive/out/acme/payload.txt" \
  && [[ "$(python3 tools/lib/archive.py sha256 "$tmp_archive/acme.tar.gz" | wc -c)" -eq 65 ]]; then
  okay "archive round-trip"
else
  bad "archive round-trip"
fi
rm -rf "$tmp_archive"

# 3e. The withdrawn release path must fail before touching the checkout.
if ./tools/rook new-game Refused.Release --release >/dev/null 2>&1; then
  bad "new-game --release refusal"
else
  okay "new-game --release refusal"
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

# 7. Source-mode scaffold build. Needs a checkout plus a contract-3 binary.
if (( lint_only )); then
  printf 'skip scaffold (--lint-only)\n'
else
  rook_root="${ROOK_ROOT:-}"
  if [[ -z "$rook_root" && -f "../rook/src/Re.Module.Contracts/Re.Module.Contracts.csproj" ]]; then
    rook_root="$(cd ../rook && pwd)"
  fi
  rl=""
  if [[ -n "$rook_root" ]]; then
    rl="$(find_built_rl "$rook_root" || true)"
  fi
  if [[ -n "$rook_root" && -n "$rl" ]]; then
    tmp_game="$(mktemp -d)"
    if ./tools/rook new-game Devkit.Check --source "$rook_root" --output "$tmp_game" --no-test >/tmp/rook-devkit-new.log 2>&1 \
      && run_timeout 300 dotnet test "$(to_native_path "$tmp_game/Devkit.Check/tests/Devkit.Check.Tests/Devkit.Check.Tests.csproj")" --nologo >/tmp/rook-devkit-test.log 2>&1 \
      && ./tools/rook verify "$tmp_game/Devkit.Check" >/tmp/rook-devkit-verify.log 2>&1; then
      okay "source-mode scaffold + conformance + verify"
    else
      bad "source-mode scaffold"
      tail -30 /tmp/rook-devkit-new.log /tmp/rook-devkit-test.log /tmp/rook-devkit-verify.log 2>/dev/null >&2 || true
    fi
    rm -rf "$tmp_game"
  else
    printf 'skip scaffold (need ROOK_ROOT and a built artifacts/rl-publish/rl)\n'
  fi
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
(( fail == 0 ))
