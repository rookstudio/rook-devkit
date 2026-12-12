#!/usr/bin/env bash
# Public-platform smoke: build a real source checkout, scaffold with and without flags, test,
# verify with the production loader, sign, verify under pinned trust, install and execute.
#
# Needs ROOK_ROOT (a rook checkout with artifacts/rl-publish/rl) and a sibling rook-core.
# CI supplies both; locally pass ROOK_ROOT=../rook.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

rook_root="${ROOK_ROOT:-}"
[[ -n "$rook_root" ]] || { printf 'platform: set ROOK_ROOT to a rook checkout\n' >&2; exit 2; }
[[ -d "$rook_root" ]] || { printf 'platform: ROOK_ROOT does not exist: %s\n' "$rook_root" >&2; exit 2; }
rook_root="$(cd "$rook_root" && pwd)"
core_root="${ROOK_CORE_ROOT:-}"
if [[ -z "$core_root" && -d "$rook_root/../rook-core" ]]; then
  core_root="$(cd "$rook_root/../rook-core" && pwd)"
fi
[[ -n "$core_root" && -d "$core_root" ]] || {
  printf 'platform: need rook-core beside rook (or set ROOK_CORE_ROOT)\n' >&2
  exit 2
}
export ROOK_ROOT="$rook_root" ROOK_CORE_ROOT="$core_root"

rl="$rook_root/artifacts/rl-publish/rl"
[[ -x "$rl" ]] || {
  printf 'platform: missing %s; build the checkout first\n' "$rl" >&2
  exit 2
}
line="$("$rl" --version 2>/dev/null | head -1)"
case "$line" in
  *"module contract 3"*) ;;
  *) printf 'platform: this check needs a contract-3 binary, got: %s\n' "$line" >&2; exit 2 ;;
esac

tmp="$(mktemp -d "${TMPDIR:-/tmp}/rook-platform.XXXXXX")"
clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-platform-modules.XXXXXX")"
cleanup() { rm -rf "$tmp" "$clean"; }
trap cleanup EXIT

step() { printf '\n» %s\n' "$*"; }

step 'scaffold without flags from outside the checkout'
(
  cd "${TMPDIR:-/tmp}"
  RL_MODULES="$clean" "$rl" --no-color module new Auto.Platform --output "$tmp/auto"
)
auto_dir="$tmp/auto/Auto.Platform"
[[ -f "$auto_dir/module.json" ]] || { printf 'platform: auto scaffold is missing module.json\n' >&2; exit 1; }
python3 - "$auto_dir/module.json" <<'PY'
import json,sys
data=json.load(open(sys.argv[1],encoding="utf-8"))
assert data["schemaVersion"]==3, data
assert data["contributes"]["games"][0]["id"]=="eco:auto-platform", data
PY
dotnet test "$auto_dir/tests/Auto.Platform.Tests/Auto.Platform.Tests.csproj" --nologo -v:minimal

step 'verify the auto scaffold through the real host'
./tools/rook verify "$auto_dir" --tests --load >/tmp/rook-platform-auto-verify.log

step 'scaffold through the devkit'
./tools/rook new-game Devkit.Platform --source "$rook_root" --output "$tmp/devkit" --no-test
devkit_dir="$tmp/devkit/Devkit.Platform"
dotnet test "$devkit_dir/tests/Devkit.Platform.Tests/Devkit.Platform.Tests.csproj" --nologo -v:minimal
./tools/rook verify "$devkit_dir" --tests --load >/tmp/rook-platform-devkit-verify.log

step 'sign the package with an ephemeral key'
openssl ecparam -name prime256v1 -genkey -noout -out "$tmp/key.pem"
openssl ec -in "$tmp/key.pem" -pubout -out "$tmp/pub.pem" 2>/dev/null
./tools/rook package "$devkit_dir" --rook "$rook_root" --sign "$tmp/key.pem" --output "$tmp/modules" >/tmp/rook-platform-package.log
archive="$tmp/modules/devkit-platform-1.0.0.tar.gz"
[[ -f "$archive" ]] || { printf 'platform: package archive missing: %s\n' "$archive" >&2; exit 1; }

step 'verify under pinned trust and load the entry'
env RL_MODULES="$clean" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$tmp/pub.pem" \
    "$rl" --no-color module verify "$archive" --load | tee /tmp/rook-platform-verify.log
grep -q 'Loaded:' /tmp/rook-platform-verify.log

step 'install under pinned trust and run the generated command'
env RL_MODULES="$clean" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$tmp/pub.pem" \
    "$rl" --no-color module install "$archive" >/tmp/rook-platform-install.log
env RL_MODULES="$clean" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$tmp/pub.pem" \
    "$rl" --no-color devkit-platform hello world >/tmp/rook-platform-run.log
grep -q 'Hello, world' /tmp/rook-platform-run.log

printf '\nPLATFORM GREEN — auto scaffold, devkit scaffold, tests, load probe, pinned package, install, run\n'
