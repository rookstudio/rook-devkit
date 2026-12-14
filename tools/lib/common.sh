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

# Windows Python installs expose `python` or `py`, rarely `python3`. The tools
# call `python3` consistently; this shim keeps that contract without a second
# implementation.
if ! command -v python3 >/dev/null 2>&1; then
  if command -v python >/dev/null 2>&1; then
    python3() { python "$@"; }
  elif command -v py >/dev/null 2>&1; then
    python3() { py -3 "$@"; }
  fi
fi

ROOK_HOST_OS="$(uname -s 2>/dev/null || printf unknown)"
export ROOK_HOST_OS

is_windows_shell() {
  case "$ROOK_HOST_OS" in MINGW*|MSYS*|CYGWIN*) return 0 ;; esac
  return 1
}

# Convert a path for a native Windows executable or a generated MSBuild file.
# Git Bash itself keeps POSIX paths.
to_native_path() {
  local path="$1"
  if is_windows_shell && have cygpath; then
    cygpath -w "$path"
  else
    printf '%s\n' "$path"
  fi
}

# Convert a Windows environment path back to the shell form.
to_posix_path() {
  local path="$1"
  if is_windows_shell && have cygpath; then
    cygpath -u "$path"
  else
    printf '%s\n' "$path"
  fi
}

home_dir() {
  if [[ -n "${HOME:-}" ]]; then
    printf '%s\n' "$HOME"
  elif [[ -n "${USERPROFILE:-}" ]]; then
    printf '%s\n' "${USERPROFILE//\\//}"
  else
    return 1
  fi
}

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
# Windows uses LOCALAPPDATA, matching Re.Platform.Local.ProductPaths; Linux
# and macOS use XDG_DATA_HOME.
platform_data_home() {
  if is_windows_shell && [[ -n "${LOCALAPPDATA:-}" ]]; then
    printf '%s\n' "$(to_posix_path "$LOCALAPPDATA")"
  elif [[ -n "${XDG_DATA_HOME:-}" ]]; then
    printf '%s\n' "$XDG_DATA_HOME"
  elif [[ -n "${HOME:-}" ]]; then
    printf '%s\n' "$HOME/.local/share"
  else
    return 1
  fi
}

user_module_root() {
  if [[ -n "${RL_MODULES:-}" ]]; then
    printf '%s\n' "$RL_MODULES"
  else
    local data
    data="$(platform_data_home)" || return 1
    printf '%s\n' "$data/rook/user-modules"
  fi
}

have_gnu_timeout() {
  have timeout && timeout --version 2>/dev/null | grep -q 'GNU coreutils'
}

# Run with a time limit when the host has GNU timeout or gtimeout. Windows ships
# an unrelated timeout.exe; running that would be worse than no limit.
run_timeout() {
  local seconds="$1"; shift
  if have gtimeout; then
    gtimeout "$seconds" "$@"
  elif have_gnu_timeout; then
    timeout "$seconds" "$@"
  else
    "$@"
  fi
}

# Run a command with a timeout and never fail the caller. stdout only.
run_soft() {
  local seconds="$1"; shift
  run_timeout "$seconds" "$@" 2>/dev/null || true
}

# Print the installed launcher, including the .exe form on Windows.
find_installed_rl() {
  local candidate
  for candidate in rl rl.exe; do
    if command -v "$candidate" >/dev/null 2>&1; then
      command -v "$candidate"
      return 0
    fi
  done
  return 1
}

# Print the built source launcher, including the .exe form on Windows.
find_built_rl() {
  local root="$1" candidate
  for candidate in "$root/artifacts/rl-publish/rl" "$root/artifacts/rl-publish/rl.exe"; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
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

# Resolve the module launcher: an explicit path, a source build, or an installed
# module-contract rl on PATH. doctor reports an old contract line.
resolve_rl() {
  local root="${1:-}" explicit="${2:-}"
  if [[ -z "$explicit" && -n "${RL_BINARY:-}" ]]; then
    [[ -f "$RL_BINARY" ]] || die "RL_BINARY '$RL_BINARY' does not exist."
    printf '%s\n' "$RL_BINARY"; return 0
  fi
  if [[ -n "$explicit" ]]; then
    [[ -f "$explicit" ]] || die "--rl '$explicit' does not exist."
    if [[ ! -x "$explicit" && "$explicit" != *.exe && "$explicit" != *.cmd && "$explicit" != *.bat ]]; then
      die "--rl '$explicit' is not executable."
    fi
    printf '%s\n' "$explicit"; return 0
  fi
  if [[ -n "$root" ]]; then
    find_built_rl "$root" && return 0
  fi
  # A released launcher is the normal external case. Contract-2 installs are not
  # selected.
  if installed="$(find_installed_rl)"; then
    line="$(run_soft 15 "$installed" --version | head -1)"
    if [[ "$line" == *"module contract "[0-9]* ]]; then
      contract="${line#*module contract }"
      contract="${contract%%[!0-9]*}"
      if [ "$contract" -ge 3 ]; then
        printf '%s\n' "$installed"
        return 0
      fi
    fi
  fi
  return 1
}

# Require a positional argument with a clear message.
need_arg() {
  local value="${1:-}" name="$2"
  [[ -n "$value" ]] || die "Missing $name."
}

# The native `dev` module is optional; the base launcher does not bundle it. Probe its help
# before delegating so a missing module gets an install path instead of a generic unknown command.
require_native_dev() {
  local rl="$1" needle="$2" help
  help="$("$rl" --no-color dev --help 2>/dev/null || true)"
  case "$help" in
    *"$needle"*) return 0 ;;
  esac
  fail "The optional native 'dev' module is not available to $rl."
  cat >&2 <<EOF
Install it, then rerun:
  rl module registry install dev          # when a configured registry offers dev
or build and install the package from a rook-modules checkout:
  rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
  rl module install /tmp/rook-dev/dev-*.tar.gz
If it is installed in an isolated profile, set RL_PROFILE to that profile.
EOF
  exit 1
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
