#!/usr/bin/env bash
# External-author proof. Needs only an installed module-contract `rl`, the packaged SDK feed and this
# devkit: no Rook source checkout, no ROOK_ROOT, no source ProjectReference.
#
# Opt-in. The devkit gate (tests/check.sh) only lint-checks this file.
#   RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed ./tests/external.sh
# Exit codes: 0 green, 1 a proof step failed, 2 a prerequisite is missing or wrong.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed ./tests/external.sh

Prove a third-party module author can scaffold, restore, test, check and pack a
module with only an installed `rl` and its packaged SDK feed.

Environment:
  RL_BINARY           Module-contract launcher executable (required).
  RL_SDK_FEED         Directory of Re.Module.* nupkg files (required).
  RL_CONTRACTS_VERSION  Override the Re.Module.Contracts package version.
  RL_TESTING_VERSION    Override the Re.Module.Testing package version.
  RL_DEV_PACKAGE        Optional dev module .tar.gz to install into the temporary
                        profile and exercise `rl dev test`.

Default versions are the newest feed version that carries Contracts, Testing and
Analyzers together. The script uses a temporary HOME/XDG/NUGET_PACKAGES root and
removes it on exit.
USAGE
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "") ;;
  *) printf 'EXTERNAL FAIL: unknown argument %s\n' "$1" >&2; exit 2 ;;
esac

fail() { printf 'EXTERNAL FAIL: %s\n' "$*" >&2; exit 1; }
prereq() { printf 'EXTERNAL SKIP: %s\n' "$*" >&2; exit 2; }

missing=""
[[ -n "${RL_BINARY:-}" ]] || missing+="RL_BINARY "
[[ -n "${RL_SDK_FEED:-}" ]] || missing+="RL_SDK_FEED "
if [[ -n "$missing" ]]; then
  prereq "set ${missing% } for the external proof (see docs/EXTERNAL.md)"
fi

rl="$RL_BINARY"
feed="$RL_SDK_FEED"
[[ -f "$rl" ]] || prereq "RL_BINARY '$rl' is not a file"
[[ -x "$rl" ]] || prereq "RL_BINARY '$rl' is not executable"
[[ -d "$feed" ]] || prereq "RL_SDK_FEED '$feed' is not a directory"
feed="$(cd "$feed" && pwd)"
command -v dotnet >/dev/null 2>&1 \
  || prereq "dotnet (.NET 10 SDK) is not on PATH"

version_line="$("$rl" --no-color --version 2>/dev/null | head -1 || true)"
case "$version_line" in
  *"module contract "[0-9]*) ;;
  *) prereq "'$rl --version' does not report a module contract (got: ${version_line:-no output})" ;;
esac

pack_help="$("$rl" --no-color module pack --help 2>/dev/null || true)"
case "$pack_help" in
  *"rl module pack"*) ;;
  *) prereq "'$rl' has no 'module pack' command" ;;
esac

# Pick the newest feed version that carries the three packages a package-only module needs.
contracts_version="${RL_CONTRACTS_VERSION:-}"
testing_version="${RL_TESTING_VERSION:-}"
if [[ -z "$contracts_version" ]]; then
  versions=""
  for nupkg in "$feed"/Re.Module.Contracts.*.nupkg; do
    [[ -e "$nupkg" ]] || continue
    name="${nupkg##*/}"
    candidate="${name#Re.Module.Contracts.}"
    candidate="${candidate%.nupkg}"
    [[ -f "$feed/Re.Module.Testing.$candidate.nupkg" ]] || continue
    [[ -f "$feed/Re.Module.Analyzers.$candidate.nupkg" ]] || continue
    versions+="$candidate"$'\n'
  done
  [[ -n "$versions" ]] \
    || prereq "SDK feed '$feed' has no version with Contracts, Testing and Analyzers packages"
  contracts_version="$(printf '%s' "$versions" | sort -V | tail -1)"
fi
testing_version="${testing_version:-$contracts_version}"
[[ -f "$feed/Re.Module.Contracts.$contracts_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Contracts $contracts_version"
[[ -f "$feed/Re.Module.Testing.$testing_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Testing $testing_version"
[[ -f "$feed/Re.Module.Analyzers.$contracts_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Analyzers $contracts_version"

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-external.XXXXXX")"
cleanup() { rm -rf "$work"; }
trap cleanup EXIT INT TERM

# Isolate every user-level path so only the launcher and the feed can satisfy the build.
export HOME="$work/home"
export XDG_DATA_HOME="$work/xdg-data"
export XDG_CONFIG_HOME="$work/xdg-config"
export XDG_CACHE_HOME="$work/xdg-cache"
export NUGET_PACKAGES="$work/nuget"
export DOTNET_CLI_HOME="$work/dotnet"
export DOTNET_NOLOGO=1
export DOTNET_CLI_TELEMETRY_OPTOUT=1
unset ROOK_ROOT ROOK_CORE_ROOT RL_MODULES RL_PROFILE ROOK_PROFILE RL_PORTABLE_ROOT \
  RL_MODULE_TRUST_MODE RL_MODULE_TRUST_KEY RL_MODULE_TRUST_KEYS RL_REGISTRY_TRUST_KEY \
  RL_REVOCATION_TRUST_KEY RL_MODULE_REVOCATIONS RL_MODULE_REVOCATIONS_URL 2>/dev/null || true
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$NUGET_PACKAGES" \
  "$DOTNET_CLI_HOME"

module_dir="$work/src/External.Golden"
log() { printf '%s\n' "$*" >&2; }
show_log() {
  if [[ -f "$1" ]]; then
    tail -30 "$1" >&2 || true
  fi
}

log "rl:         $rl ($version_line)"
log "sdk feed:   $feed"
log "packages:   contracts/testing/analyzers $contracts_version"
log "workspace:  $work"

# 1. Scaffold from packages only. No --contracts-project, no ROOK_ROOT, no checkout discovery.
if ! "$rl" --no-color module new External.Golden --output "$work/src" \
    --contracts-version "$contracts_version" \
    --testing-version "$testing_version" \
    --sdk-feed "$feed" >"$work/new.log" 2>&1; then
  show_log "$work/new.log"
  fail "'rl module new' failed"
fi
[[ -f "$module_dir/External.Golden.csproj" ]] || fail "scaffold has no module csproj"

csproj="$module_dir/External.Golden.csproj"
test_csproj="$module_dir/tests/External.Golden.Tests/External.Golden.Tests.csproj"
nuget_config="$module_dir/nuget.config"
[[ -f "$test_csproj" ]] || fail "scaffold has no test project"
[[ -f "$nuget_config" ]] || fail "scaffold has no nuget.config"
grep -Fq '<PackageReference Include="Re.Module.Contracts" Version="'"$contracts_version"'"' "$csproj" \
  || fail "module csproj does not package-reference Re.Module.Contracts $contracts_version"
grep -Fq '<PackageReference Include="Re.Module.Analyzers"' "$csproj" \
  || fail "module csproj does not package-reference the analyzers"
if grep -q '<ProjectReference' "$csproj"; then
  fail "module csproj contains a ProjectReference"
fi
grep -Fq '<PackageReference Include="Re.Module.Testing" Version="'"$testing_version"'"' "$test_csproj" \
  || fail "test csproj does not package-reference Re.Module.Testing $testing_version"
if grep -Eq '<ProjectReference[^>]*(Re\.Module|rook-core|src/Re)' "$test_csproj"; then
  fail "test csproj references Rook source projects"
fi
grep -Fq "value=\"$feed\"" "$nuget_config" \
  || fail "nuget.config does not point at the SDK feed"

# 2. Build and run the generated tests with the isolated package cache.
if ! dotnet restore "$test_csproj" >"$work/restore.log" 2>&1; then
  show_log "$work/restore.log"
  fail "dotnet restore failed"
fi
if ! dotnet test "$test_csproj" --no-restore >"$work/test.log" 2>&1; then
  show_log "$work/test.log"
  fail "dotnet test failed"
fi

# 3. Native authoring gates.
if ! "$rl" --no-color module check "$module_dir" --tests >"$work/check.log" 2>&1; then
  show_log "$work/check.log"
  fail "'rl module check --tests' failed"
fi
mkdir -p "$work/pkg"
if ! "$rl" --no-color module pack "$module_dir" --output "$work/pkg" \
    >"$work/pack.log" 2>&1; then
  show_log "$work/pack.log"
  fail "'rl module pack' failed"
fi
archive="$(find "$work/pkg" -maxdepth 1 -name '*.tar.gz' -print -quit)"
[[ -n "$archive" ]] || fail "'rl module pack' produced no archive"

# 4. Optional native dev module. Absent is a named skip, not a fake pass. A caller
# can provide the dev package; installing it into the temp profile keeps the proof
# independent of the machine's active profile.
dev_state="skipped (optional native dev module is not exposed)"
dev_available=0
if [[ -n "${RL_DEV_PACKAGE:-}" ]]; then
  [[ -f "$RL_DEV_PACKAGE" ]] || fail "RL_DEV_PACKAGE '$RL_DEV_PACKAGE' is not a file"
  mkdir -p "$work/profile"
  if ! "$rl" --no-color --profile "$work/profile" module install "$RL_DEV_PACKAGE" \
      >"$work/dev-install.log" 2>&1; then
    show_log "$work/dev-install.log"
    fail "'rl module install' of RL_DEV_PACKAGE failed"
  fi
  dev_available=1
else
  dev_help="$("$rl" --no-color dev --help 2>/dev/null || true)"
  case "$dev_help" in
    *"rl dev test"*) dev_available=1 ;;
  esac
fi
if (( dev_available )); then
  mkdir -p "$work/profile"
  if ! "$rl" --no-color --profile "$work/profile" dev test "$module_dir" \
      >"$work/dev-test.log" 2>&1; then
    show_log "$work/dev-test.log"
    fail "'rl dev test' failed"
  fi
  dev_state="passed (rl dev test, temporary profile)"
fi

printf 'EXTERNAL GREEN\n'
printf 'evidence:\n'
printf '  launcher:   %s\n' "$version_line"
printf '  sdk feed:   %s\n' "$feed"
printf '  packages:   Re.Module.Contracts/Testing/Analyzers %s\n' "$contracts_version"
printf '  scaffold:   %s\n' "$module_dir"
printf '  references: PackageReference only; no ProjectReference to Rook source\n'
printf '  restore:    dotnet restore tests/External.Golden.Tests/External.Golden.Tests.csproj\n'
printf '  tests:      dotnet test (generated conformance + host journey)\n'
printf '  check:      rl module check --tests\n'
printf '  pack:       rl module pack -> %s\n' "${archive##*/}"
printf '  dev:        %s\n' "$dev_state"
