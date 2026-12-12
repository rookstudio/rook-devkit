#!/usr/bin/env bash
# Devkit gate. Runs the checks a skill/tool change must pass.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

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
if ./tools/rook doctor --json > /tmp/rook-devkit-doctor.json 2>/tmp/rook-devkit-doctor.err; then
  doctor_exit=0
else
  doctor_exit=$?
fi
if [[ $doctor_exit -le 1 ]] && python3 -c 'import json,sys;json.load(open("/tmp/rook-devkit-doctor.json"))'; then
  okay "doctor --json"
else
  bad "doctor --json (exit $doctor_exit)"
  cat /tmp/rook-devkit-doctor.err >&2 || true
fi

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
  if [[ -n "$rook_root" && -x "$rook_root/artifacts/rl-publish/rl" ]]; then
    rl="$rook_root/artifacts/rl-publish/rl"
  fi
  if [[ -n "$rook_root" && -n "$rl" ]]; then
    tmp_game="$(mktemp -d)"
    if ./tools/rook new-game Devkit.Check --source "$rook_root" --output "$tmp_game" --no-test >/tmp/rook-devkit-new.log 2>&1 \
      && dotnet test "$tmp_game/Devkit.Check/tests/Devkit.Check.Tests/Devkit.Check.Tests.csproj" --nologo >/tmp/rook-devkit-test.log 2>&1 \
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
