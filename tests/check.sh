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

# 7. Scaffold and prove a module through the installed/built launcher.
if (( lint_only )); then
  printf 'skip scaffold (--lint-only)\n'
else
  rook_root="${ROOK_ROOT:-}"
  [[ -n "$rook_root" ]] || rook_root="$(find_rook_root "" 2>/dev/null || true)"
  rl="${RL_BINARY:-}"
  [[ -n "$rl" ]] || rl="$(resolve_rl "$rook_root" "" 2>/dev/null || true)"
  if [[ -n "$rl" ]]; then
    tmp_game="$(mktemp -d)"
    if ./tools/rook new-game Devkit.Check --output "$tmp_game" --rl "$rl" --no-test >/tmp/rook-devkit-new.log 2>&1 \
      && ./tools/rook check "$tmp_game/Devkit.Check" --tests --load --rl "$rl" >/tmp/rook-devkit-check.log 2>&1 \
      && ./tools/rook audit "$tmp_game/Devkit.Check" --no-tests --rl "$rl" >/tmp/rook-devkit-audit.log 2>&1 \
      && ./tools/rook dev "$tmp_game/Devkit.Check" --rl "$rl" -- --json commands >/tmp/rook-devkit-dev.log 2>&1 \
      && ./tools/rook verify "$tmp_game/Devkit.Check" --tests --load --rl "$rl" >/tmp/rook-devkit-verify.log 2>&1; then
      okay "game scaffold + native check/audit/dev/verify"
    else
      bad "game scaffold + native check/verify"
      tail -30 /tmp/rook-devkit-new.log /tmp/rook-devkit-check.log /tmp/rook-devkit-audit.log /tmp/rook-devkit-dev.log /tmp/rook-devkit-verify.log 2>/dev/null >&2 || true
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
    printf 'skip scaffold (no contract-3 rl; install a launcher release or set ROOK_ROOT)\n'
  fi
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
(( fail == 0 ))
