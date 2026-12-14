#!/usr/bin/env bash
# Optional dev-module inner loop: install the real `dev` package into a temporary profile, scaffold a
# package-only module, then prove `rl dev test --install` and `rl dev scenario --install` against the
# generated command. The active/default profile must never gain the module.
#
# Opt-in. The devkit gate (tests/check.sh) only lint-checks this file.
#   RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed \
#   RL_DEV_PACKAGE=/path/to/dev-0.19.0-pre.tar.gz ./tests/dev-loop.sh
# Exit codes: 0 green, 1 a proof step failed, 2 a prerequisite is missing or wrong.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: RL_BINARY=/path/to/rl RL_SDK_FEED=/path/to/sdk-feed \
       RL_DEV_PACKAGE=/path/to/dev-0.19.0-pre.tar.gz ./tests/dev-loop.sh

Prove the optional native `dev` module inner loop with an isolated profile:
install the dev package, scaffold a package-only module with the generated
command, run `dev test --install` and `dev scenario --install`, and assert the
active/default user-modules tree stays untouched.

Environment:
  RL_BINARY             Module-contract launcher executable (required).
  RL_SDK_FEED           Directory of Re.Module.* nupkg files (required).
  RL_DEV_PACKAGE        dev-*.tar.gz package to install (required).
  RL_CONTRACTS_VERSION  Override the Re.Module.Contracts package version.
  RL_TESTING_VERSION    Override the Re.Module.Testing package version.

By default the script picks the newest feed version that carries Contracts,
Testing, Analyzers and Sdk together. It uses a temporary HOME/XDG/NUGET_PACKAGES
root, a temporary profile and temporary dev roots; all are removed on exit.
USAGE
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "") ;;
  *) printf 'DEV LOOP FAIL: unknown argument %s\n' "$1" >&2; exit 2 ;;
esac

fail() { printf 'DEV LOOP FAIL: %s\n' "$*" >&2; exit 1; }
prereq() { printf 'DEV LOOP SKIP: %s\n' "$*" >&2; exit 2; }

missing=""
[[ -n "${RL_BINARY:-}" ]] || missing+="RL_BINARY "
[[ -n "${RL_SDK_FEED:-}" ]] || missing+="RL_SDK_FEED "
[[ -n "${RL_DEV_PACKAGE:-}" ]] || missing+="RL_DEV_PACKAGE "
if [[ -n "$missing" ]]; then
  prereq "set ${missing% } for the dev loop proof (see docs/EXTERNAL.md)"
fi

rl="$RL_BINARY"
feed="$RL_SDK_FEED"
dev_package="$RL_DEV_PACKAGE"
[[ -f "$rl" ]] || prereq "RL_BINARY '$rl' is not a file"
[[ -x "$rl" ]] || prereq "RL_BINARY '$rl' is not executable"
[[ -d "$feed" ]] || prereq "RL_SDK_FEED '$feed' is not a directory"
[[ -f "$dev_package" ]] || prereq "RL_DEV_PACKAGE '$dev_package' is not a file"
feed="$(cd "$feed" && pwd)"
rl="$(cd "$(dirname "$rl")" && pwd)/$(basename "$rl")"
dev_package="$(cd "$(dirname "$dev_package")" && pwd)/$(basename "$dev_package")"
command -v dotnet >/dev/null 2>&1 \
  || prereq "dotnet (.NET 10 SDK) is not on PATH"
command -v tar >/dev/null 2>&1 || prereq "tar is not on PATH"
command -v python3 >/dev/null 2>&1 || prereq "python3 is not on PATH"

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

# The dev package manifest names the version this proof exercises.
dev_member="$(tar -tzf "$dev_package" 2>/dev/null | grep -E '(^|/)module\.json$' | head -1 || true)"
[[ -n "$dev_member" ]] || prereq "RL_DEV_PACKAGE '$dev_package' has no module.json"
dev_fields="$(tar -xOf "$dev_package" "$dev_member" | python3 -c \
  'import json,sys; d=json.load(sys.stdin); print(d.get("id",""), d.get("version",""))' || true)"
dev_id=""
dev_version=""
read -r dev_id dev_version <<<"$dev_fields" || true
[[ "$dev_id" == "dev" && -n "$dev_version" ]] \
  || prereq "RL_DEV_PACKAGE manifest is not the native dev module (id='$dev_id', version='$dev_version')"

# Pick a version that carries every package a package-only module needs.
contracts_version="${RL_CONTRACTS_VERSION:-}"
testing_version="${RL_TESTING_VERSION:-}"
if [[ -z "$contracts_version" || -z "$testing_version" ]]; then
  versions=""
  for nupkg in "$feed"/Re.Module.Contracts.*.nupkg; do
    [[ -e "$nupkg" ]] || continue
    name="${nupkg##*/}"
    candidate="${name#Re.Module.Contracts.}"
    candidate="${candidate%.nupkg}"
    [[ -f "$feed/Re.Module.Testing.$candidate.nupkg" ]] || continue
    [[ -f "$feed/Re.Module.Analyzers.$candidate.nupkg" ]] || continue
    [[ -f "$feed/Re.Module.Sdk.$candidate.nupkg" ]] || continue
    versions+="$candidate"$'\n'
  done
  [[ -n "$versions" ]] \
    || prereq "SDK feed '$feed' has no version with Contracts, Testing, Analyzers and Sdk packages"
  common_version="$(printf '%s' "$versions" | sort -V | tail -1)"
  contracts_version="${contracts_version:-$common_version}"
  testing_version="${testing_version:-$common_version}"
fi
[[ -f "$feed/Re.Module.Contracts.$contracts_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Contracts $contracts_version"
[[ -f "$feed/Re.Module.Testing.$testing_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Testing $testing_version"
[[ -f "$feed/Re.Module.Analyzers.$contracts_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Analyzers $contracts_version"
[[ -f "$feed/Re.Module.Sdk.$contracts_version.nupkg" ]] \
  || prereq "SDK feed '$feed' is missing Re.Module.Sdk $contracts_version"

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-dev-loop.XXXXXX")"
kept_test_root=""
kept_scenario_root=""
cleanup() {
  local root
  for root in "$work" "${kept_test_root:-}" "${kept_scenario_root:-}"; do
    if [[ -n "$root" && -d "$root" ]]; then
      rm -rf "$root"
    fi
  done
}
trap cleanup EXIT INT TERM

profile="$work/profile"
home="$work/home"
data_home="$work/xdg-data"
config_home="$work/xdg-config"
cache_home="$work/xdg-cache"
nuget_packages="$work/nuget"
dotnet_home="$work/dotnet"
mkdir -p "$profile" "$home" "$data_home" "$config_home" "$cache_home" "$nuget_packages" "$dotnet_home"

export HOME="$home"
export XDG_DATA_HOME="$data_home"
export XDG_CONFIG_HOME="$config_home"
export XDG_CACHE_HOME="$cache_home"
export NUGET_PACKAGES="$nuget_packages"
export DOTNET_CLI_HOME="$dotnet_home"
export DOTNET_NOLOGO=1
export DOTNET_CLI_TELEMETRY_OPTOUT=1
unset ROOK_ROOT ROOK_CORE_ROOT RL_MODULES RL_PROFILE ROOK_PROFILE RL_PORTABLE_ROOT \
  ROOK_RL ROOK_RL_DAEMON_SOCKET RL_MODULE_TRUST_MODE RL_MODULE_TRUST_KEY 2>/dev/null || true

module_name="Dev.Loop"
module_id="dev-loop"
command_group="dev-loop"
module_dir="$work/src/$module_name"
default_user_modules="$data_home/rook/user-modules"
scenario_script="$work/scenario.json"
log="$work/dev-loop.log"
: >"$log"

show_log() {
  if [[ -f "$1" ]]; then
    tail -30 "$1" >&2 || true
  fi
}

log_line() { printf '%s\n' "$*" >>"$log"; }

# 1. Install the real optional dev package through the native installer into the temporary profile.
log_line "install dev $dev_version into $profile"
if ! "$rl" --no-color --profile "$profile" module install "$dev_package" \
    >>"$log" 2>&1; then
  show_log "$log"
  fail "'rl module install' of the dev package failed"
fi
dev_installed_manifest="$profile/data/rook/user-modules/$dev_id/module.json"
[[ -f "$dev_installed_manifest" ]] \
  || fail "the temporary profile did not receive the installed dev module"
dev_installed_version="$(python3 -c \
  'import json,sys; print(json.load(open(sys.argv[1],encoding="utf-8")).get("version",""))' \
  "$dev_installed_manifest" || true)"
[[ "$dev_installed_version" == "$dev_version" ]] \
  || fail "installed dev version '$dev_installed_version' does not match the package '$dev_version'"
dev_help="$("$rl" --no-color --profile "$profile" dev --help 2>/dev/null || true)"
case "$dev_help" in
  *"rl dev test"*) ;;
  *) fail "the installed dev package does not expose 'rl dev test'" ;;
esac
case "$dev_help" in
  *"rl dev scenario"*) ;;
  *) fail "the installed dev package does not expose 'rl dev scenario'" ;;
esac

# 2. Scaffold a package-only extension with the generated hello command.
mkdir -p "$work/src"
if ! "$rl" --no-color module new "$module_name" --output "$work/src" \
    --id "$module_id" --group "$command_group" --template extension \
    --contracts-version "$contracts_version" \
    --testing-version "$testing_version" \
    --sdk-feed "$feed" >>"$log" 2>&1; then
  show_log "$log"
  fail "'rl module new' failed"
fi
module_csproj="$module_dir/$module_name.csproj"
test_csproj="$module_dir/tests/$module_name.Tests/$module_name.Tests.csproj"
module_source="$module_dir/LoopModule.cs"
[[ -f "$module_csproj" ]] || fail "scaffold has no module csproj"
[[ -f "$test_csproj" ]] || fail "scaffold has no test project"
[[ -f "$module_source" ]] || fail "scaffold has no generated module source"
grep -Fq '<PackageReference Include="Re.Module.Contracts" Version="'"$contracts_version"'"' "$module_csproj" \
  || fail "module csproj does not package-reference Re.Module.Contracts $contracts_version"
grep -Fq '<PackageReference Include="Re.Module.Analyzers"' "$module_csproj" \
  || fail "module csproj does not package-reference the analyzers"
if grep -q '<ProjectReference' "$module_csproj"; then
  fail "module csproj is not package-only (contains a ProjectReference)"
fi
grep -Fq '<PackageReference Include="Re.Module.Testing" Version="'"$testing_version"'"' "$test_csproj" \
  || fail "test csproj does not package-reference Re.Module.Testing $testing_version"
grep -Fq '[Command("re.product/'"$command_group"'.hello"' "$module_source" \
  || fail "generated module does not declare re.product/$command_group.hello"

# 3. dev test --install: prove source check, tests, pack, native install, load and command registry.
#    --keep keeps the temporary root so the installed user-modules tree can be asserted.
if ! "$rl" --no-color --profile "$profile" --json dev test "$module_dir" --install --keep \
    >"$work/dev-test.json" 2>"$work/dev-test.err"; then
  show_log "$work/dev-test.err"
  show_log "$work/dev-test.json"
  fail "'rl dev test --install' failed"
fi
if ! kept_test_root="$(python3 - "$work/dev-test.json" "$module_id" <<'PY'
import json
import sys

path, module = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
start = text.find("{")
if start < 0:
    raise SystemExit("dev test printed no JSON envelope")
document = json.loads(text[start:])
if document.get("exitCode") != 0:
    raise SystemExit(f"dev test exit code {document.get('exitCode')!r}")
payload = (document.get("data") or {}).get("payload") or {}
expected = {
    "module": module,
    "installed": True,
    "loaded": True,
    "commandsPassed": True,
    "kept": True,
}
for key, value in expected.items():
    if payload.get(key) != value:
        raise SystemExit(f"dev test {key}={payload.get(key)!r}, expected {value!r}")
root = payload.get("root") or ""
if not root:
    raise SystemExit("dev test payload has no temporary root")
print(root)
PY
)"; then
  show_log "$work/dev-test.json"
  fail "dev test payload did not prove install, load and commands"
fi
[[ -f "$kept_test_root/profile/data/rook/user-modules/$module_id/module.json" ]] \
  || fail "dev test did not install the module into its temporary profile"
[[ ! -e "$default_user_modules/$module_id" ]] \
  || fail "dev test wrote the module into the active/default user-modules"
[[ ! -e "$profile/data/rook/user-modules/$module_id" ]] \
  || fail "dev test wrote the module into the selected dev profile instead of its temporary profile"

# 4. dev scenario --install: assert real command output and positive/negative exit codes.
cat >"$scenario_script" <<EOF
[
  {
    "name": "commands",
    "args": ["commands"],
    "exit": 0,
    "contains": ["rl $command_group hello"],
    "notContains": ["failed to load"]
  },
  {
    "name": "hello",
    "args": ["$command_group", "hello", "world"],
    "exit": 0,
    "contains": ["Hello, world from $module_id."]
  },
  {
    "name": "missing-arg",
    "args": ["$command_group", "hello"],
    "exit": 2,
    "contains": ["RCL1008"]
  }
]
EOF
if ! "$rl" --no-color --profile "$profile" --json dev scenario "$module_dir" \
    "$scenario_script" --install --keep \
    >"$work/dev-scenario.json" 2>"$work/dev-scenario.err"; then
  show_log "$work/dev-scenario.err"
  show_log "$work/dev-scenario.json"
  fail "'rl dev scenario --install' failed"
fi
if ! kept_scenario_root="$(python3 - "$work/dev-scenario.json" "$module_id" <<'PY'
import json
import sys

path, module = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
start = text.find("{")
if start < 0:
    raise SystemExit("dev scenario printed no JSON envelope")
document = json.loads(text[start:])
if document.get("exitCode") != 0:
    raise SystemExit(f"dev scenario exit code {document.get('exitCode')!r}")
payload = (document.get("data") or {}).get("payload") or {}
if payload.get("module") != module:
    raise SystemExit(f"dev scenario module={payload.get('module')!r}")
for key, value in {"installed": True, "succeeded": True, "kept": True, "failed": 0}.items():
    if payload.get(key) != value:
        raise SystemExit(f"dev scenario {key}={payload.get(key)!r}, expected {value!r}")
steps = payload.get("steps") or []
expected = [("commands", 0), ("hello", 0), ("missing-arg", 2)]
actual = [(step.get("name"), step.get("exitCode")) for step in steps]
if actual != expected:
    raise SystemExit(f"dev scenario steps={actual!r}, expected {expected!r}")
for step in steps:
    if not step.get("succeeded") or step.get("failures"):
        raise SystemExit(f"dev scenario step failed: {step!r}")
root = payload.get("root") or ""
if not root:
    raise SystemExit("dev scenario payload has no temporary root")
print(root)
PY
)"; then
  show_log "$work/dev-scenario.json"
  fail "dev scenario payload did not prove its command assertions"
fi
[[ -f "$kept_scenario_root/profile/data/rook/user-modules/$module_id/module.json" ]] \
  || fail "dev scenario did not install the module into its temporary profile"
[[ ! -e "$default_user_modules/$module_id" ]] \
  || fail "dev scenario wrote the module into the active/default user-modules"
[[ ! -e "$profile/data/rook/user-modules/$module_id" ]] \
  || fail "dev scenario wrote the module into the selected dev profile instead of its temporary profile"

printf 'DEV LOOP GREEN\n'
printf 'evidence:\n'
printf '  launcher:    %s\n' "$version_line"
printf '  dev module:  %s %s (installed in %s)\n' "$dev_id" "$dev_version" "$profile"
printf '  sdk feed:    %s (Contracts/Testing/Analyzers/Sdk %s)\n' "$feed" "$contracts_version"
printf '  module:      %s (%s, package-only)\n' "$module_id" "$module_dir"
printf '  command:     rl %s hello world -> Hello, world from %s.\n' "$command_group" "$module_id"
printf '  dev test:    install, load and commands passed (temporary root %s)\n' "$kept_test_root"
printf '  scenario:    commands exit 0, hello exit 0, missing-arg exit 2 (temporary root %s)\n' "$kept_scenario_root"
printf '  isolation:   %s and %s did not gain %s\n' "$default_user_modules" "${profile}/data/rook/user-modules" "$module_id"
