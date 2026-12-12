#!/usr/bin/env bash
# Shared helpers. Sourced by tools/rook; not executable on its own.
set -euo pipefail

if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'; C_RED=$'\033[31m'; C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'; C_BLUE=$'\033[34m'; C_BOLD=$'\033[1m'
else
  C_RESET=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_BOLD=""
fi
export C_RESET C_RED C_GREEN C_YELLOW C_BLUE C_BOLD

log()  { printf '%s\n' "$*" >&2; }
info() { printf '%s%s%s\n' "$C_BLUE" "$*" "$C_RESET" >&2; }
warn() { printf '%s%s%s\n' "$C_YELLOW" "$*" "$C_RESET" >&2; }
fail() { printf '%s%s%s\n' "$C_RED" "$*" "$C_RESET" >&2; }
ok()   { printf '%s%s%s\n' "$C_GREEN" "$*" "$C_RESET" >&2; }
die()  { fail "$*"; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

today() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Print the directory of the Rook launcher checkout, or empty.
find_rook_root() {
  local explicit="${1:-}"
  if [[ -n "$explicit" ]]; then
    [[ -f "$explicit/src/Re.Module.Contracts/Re.Module.Contracts.csproj" ]] || {
      log "error: --source/--root '$explicit' does not look like a rook checkout."
      return 1
    }
    (cd "$explicit" && pwd)
    return 0
  fi
  if [[ -n "${ROOK_ROOT:-}" ]]; then
    [[ -f "$ROOK_ROOT/src/Re.Module.Contracts/Re.Module.Contracts.csproj" ]] || {
      log "error: ROOK_ROOT '$ROOK_ROOT' does not look like a rook checkout."
      return 1
    }
    (cd "$ROOK_ROOT" && pwd)
    return 0
  fi
  local candidates=(
    "$DEVKIT_ROOT/../rook"
    "$PWD/rook"
    "$PWD/../rook"
    "$PWD/../../rook"
  )
  local c
  for c in "${candidates[@]}"; do
    if [[ -f "$c/src/Re.Module.Contracts/Re.Module.Contracts.csproj" ]]; then
      (cd "$c" && pwd)
      return 0
    fi
  done
  return 0
}

# Directory that holds the CLI install root, for a readable doctor message.
xdg_data_home() { printf '%s\n' "${XDG_DATA_HOME:-${HOME:-${TMPDIR:-/tmp}}/.local/share}"; }

user_module_root() {
  printf '%s\n' "${RL_MODULES:-$(xdg_data_home)/rook/user-modules}"
}

# Run a command with a timeout and never fail the caller. stdout only.
run_soft() {
  local seconds="$1"; shift
  if have timeout; then
    timeout "$seconds" "$@" 2>/dev/null || true
  else
    "$@" 2>/dev/null || true
  fi
}

# Read a field from module.json without executing anything.
manifest_field() {
  local file="$1" field="$2"
  python3 - "$file" "$field" <<'PY' 2>/dev/null || true
import json,sys
try:
    data=json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(0)
value=data.get(sys.argv[2])
if isinstance(value,(dict,list)):
    print(json.dumps(value,separators=(",",":")))
elif value is not None:
    print(value)
PY
}

# Find the source contract and package version in a checkout.
source_contract_version() {
  local root="$1"
  sed -n 's/.*public const int Version = \([0-9][0-9]*\).*/\1/p' \
    "$root/src/Re.Module.Contracts/ModuleContracts.cs" 2>/dev/null | head -1
}

source_package_version() {
  local root="$1"
  sed -n 's/.*<Version>\(.*\)<\/Version>.*/\1/p' \
    "$root/src/Re.Module.Contracts/Re.Module.Contracts.csproj" 2>/dev/null | head -1
}

# Resolve the source launcher. An installed rl is deliberately not a fallback:
# the withdrawn 1.0.0 artifact must not be treated as a supported host.
resolve_rl() {
  local root="${1:-}" explicit="${2:-}"
  if [[ -n "$explicit" ]]; then
    [[ -x "$explicit" ]] || die "--rl '$explicit' is not executable."
    printf '%s\n' "$explicit"; return 0
  fi
  if [[ -n "$root" && -x "$root/artifacts/rl-publish/rl" ]]; then
    printf '%s\n' "$root/artifacts/rl-publish/rl"; return 0
  fi
  return 1
}

# A launcher invocation isolated from the user's module set. Prevents a mixed-contract
# installed root from stalling a source build. Usage: rl_clean <rl>
rl_clean() {
  local rl="$1"; shift
  local clean
  clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-empty-modules.XXXXXX")"
  local status=0
  RL_MODULES="$clean" "$rl" "$@" || status=$?
  rm -rf "$clean"
  return "$status"
}

# Require a positional argument with a clear message.
need_arg() {
  local value="${1:-}" name="$2"
  [[ -n "$value" ]] || die "Missing $name."
}

# Check that the skills tree is internally consistent. Prints issues to stderr.
validate_skills() {
  local root="$1" status=0 dir name fm_name desc
  for dir in "$root"/skills/*/; do
    [[ -d "$dir" ]] || continue
    name="$(basename "$dir")"
    if [[ ! -f "$dir/SKILL.md" ]]; then
      fail "skill '$name' has no SKILL.md"; status=1; continue
    fi
    fm_name="$(sed -n 's/^name:[[:space:]]*//p' "$dir/SKILL.md" | head -1)"
    desc="$(sed -n 's/^description:[[:space:]]*//p' "$dir/SKILL.md" | head -1)"
    [[ "$fm_name" == "$name" ]] || { fail "skill '$name' frontmatter name is '$fm_name'"; status=1; }
    [[ -n "$desc" ]] || { fail "skill '$name' has no description"; status=1; }
    if ! grep -q '^# ' "$dir/SKILL.md"; then
      fail "skill '$name' has no H1"; status=1
    fi
  done
  return "$status"
}
