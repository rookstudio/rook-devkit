#!/usr/bin/env bash
# Source-platform smoke: build a real source checkout, scaffold with and without flags, test,
# run the structural entry check, sign, verify under pinned trust, install and execute.
#
# Needs ROOK_ROOT (a rook checkout with artifacts/rl-publish/rl) and a sibling rook-core.
# CI supplies both; locally pass ROOK_ROOT=../rook. The child-registry steps need the optional
# native `dev` module; without it the script prints a named skip.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DEVKIT_ROOT="$ROOT"
export DEVKIT_ROOT
source tools/lib/common.sh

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

rl="${RL_BINARY:-$(find_built_rl "$rook_root" || true)}"
[[ -n "$rl" && -f "$rl" ]] || {
  printf 'platform: missing artifacts/rl-publish/rl (or rl.exe); build the checkout first\n' >&2
  exit 2
}
export RL_BINARY="$rl"
line="$("$rl" --version 2>/dev/null | head -1)"
case "$line" in
  *"module contract "[0-9]*) ;;
  *) printf 'platform: this check needs a module-contract binary, got: %s\n' "$line" >&2; exit 2 ;;
esac
pack_help="$("$rl" --no-color module pack --help 2>&1)" || {
  printf 'platform: `rl module pack --help` failed:\n%s\n' "$pack_help" >&2
  exit 2
}
pack_help_flat="$(printf '%s' "$pack_help" | tr -s '[:space:]' ' ')"
case "$pack_help_flat" in
  *"rl module pack"*) ;;
  *)
    printf 'platform: this launcher has no `module pack`; update the rook checkout (native authoring is required)\n' >&2
    printf '%s\n' "$pack_help" >&2
    exit 2
    ;;
esac
native_dev=0
dev_help="$("$rl" --no-color dev --help 2>/dev/null || true)"
case "$dev_help" in *"rl dev audit"*) native_dev=1 ;; esac

tmp="$(mktemp -d "${TMPDIR:-/tmp}/rook-platform.XXXXXX")"
clean="$(mktemp -d "${TMPDIR:-/tmp}/rook-platform-modules.XXXXXX")"
cleanup() { rm -rf "$tmp" "$clean"; }
trap cleanup EXIT

step() { printf '\n» %s\n' "$*"; }

step 'scaffold without flags from outside the checkout'
(
  cd "${TMPDIR:-/tmp}"
  RL_MODULES="$(to_native_path "$clean")" "$rl" --no-color module new Auto.Platform --output "$(to_native_path "$tmp/auto")"
)
auto_dir="$tmp/auto/Auto.Platform"
[[ -f "$auto_dir/module.json" ]] || { printf 'platform: auto scaffold is missing module.json\n' >&2; exit 1; }
python3 - "$auto_dir/module.json" <<'PY'
import json,sys
data=json.load(open(sys.argv[1],encoding="utf-8"))
assert data["schemaVersion"]==5, data
assert data["packageFormat"]==2, data
assert data["minHostApi"]==5, data
assert data["execution"]=="in-process", data
assert data["contributes"]["games"][0]["id"]=="eco:auto-platform", data
PY
dotnet test "$(to_native_path "$auto_dir/tests/Auto.Platform.Tests/Auto.Platform.Tests.csproj")" --nologo -v:minimal

step 'verify the auto scaffold through the real host'
./tools/rook verify "$auto_dir" --tests --load >/tmp/rook-platform-auto-verify.log

step 'scaffold through the devkit'
./tools/rook new-game Devkit.Platform --source "$rook_root" --output "$tmp/devkit" --no-test
devkit_dir="$tmp/devkit/Devkit.Platform"
[[ -f "$devkit_dir/ROOK-FRICTION.md" ]] || { printf 'platform: scaffold is missing ROOK-FRICTION.md\n' >&2; exit 1; }
dotnet test "$(to_native_path "$devkit_dir/tests/Devkit.Platform.Tests/Devkit.Platform.Tests.csproj")" --nologo -v:minimal
./tools/rook verify "$devkit_dir" --tests --load >/tmp/rook-platform-devkit-verify.log

step 'sign the package with an ephemeral key'
openssl ecparam -name prime256v1 -genkey -noout -out "$(to_native_path "$tmp/key.pem")"
openssl ec -in "$(to_native_path "$tmp/key.pem")" -pubout -out "$(to_native_path "$tmp/pub.pem")" 2>/dev/null
./tools/rook package "$devkit_dir" --rook "$rook_root" --sign "$tmp/key.pem" --output "$tmp/modules" >/tmp/rook-platform-package.log
archive="$tmp/modules/devkit-platform-1.0.0.tar.gz"
[[ -f "$archive" ]] || { printf 'platform: package archive missing: %s\n' "$archive" >&2; exit 1; }

step 'verify the signed archive through the devkit trust options'
./tools/rook verify "$archive" --trust-key "$tmp/pub.pem" --trust-mode pinned >/tmp/rook-platform-devkit-signed-verify.log

step 'verify under pinned trust and load the entry'
env RL_MODULES="$(to_native_path "$clean")" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$(to_native_path "$tmp/pub.pem")" \
    "$rl" --no-color module verify "$(to_native_path "$archive")" --load | tee /tmp/rook-platform-verify.log
verify_flat="$(tr -s '[:space:]' ' ' </tmp/rook-platform-verify.log)"
case "$verify_flat" in
  *"no assembly loaded"*) ;;
  *)
    printf 'platform: verify --load did not record the structural entry check\n' >&2
    cat /tmp/rook-platform-verify.log >&2
    exit 1
    ;;
esac

if (( native_dev )); then
  step 'build and verify a signed child registry'
  registry_root="$(cd "$rook_root/../rook-registry" 2>/dev/null && pwd || true)"
  [[ -n "$registry_root" && -f "$registry_root/scripts/build-registry.py" ]] || {
    printf 'platform: need a rook-registry checkout beside rook\n' >&2
    exit 1
  }
  ./tools/rook registry init "$tmp/registry" --name "Devkit platform modules" >/dev/null
  ./tools/rook registry add "$archive" --registry "$tmp/registry" \
    --display-name "Devkit Platform" --summary "Generated by the public platform smoke" \
    --group games --license MPL-2.0 >/dev/null
  ./tools/rook registry build "$tmp/registry" --rook-registry "$registry_root" \
    --name "Devkit platform modules" --key "$tmp/key.pem" --trust-key "$tmp/pub.pem" \
    >/tmp/rook-platform-registry.log
  env RL_MODULES="$(to_native_path "$clean")" RL_REGISTRY_TRUST_KEY="$(to_native_path "$tmp/pub.pem")" \
    "$rl" --no-color module registry verify --registry "$(to_native_path "$tmp/registry/registry.json")" \
    | tee /tmp/rook-platform-registry-verify.log
  grep -q 'devkit-platform' /tmp/rook-platform-registry-verify.log
else
  step 'skip signed child registry (optional dev module not installed)'
fi

step 'install under pinned trust and run the generated command'
env RL_MODULES="$(to_native_path "$clean")" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$(to_native_path "$tmp/pub.pem")" \
    "$rl" --no-color module install "$(to_native_path "$archive")" >/tmp/rook-platform-install.log
env RL_MODULES="$(to_native_path "$clean")" \
    RL_MODULE_TRUST_MODE=pinned \
    RL_MODULE_TRUST_KEY="$(to_native_path "$tmp/pub.pem")" \
    "$rl" --no-color devkit-platform hello world >/tmp/rook-platform-run.log
grep -q 'Hello, world' /tmp/rook-platform-run.log

printf '\nPLATFORM GREEN — scaffold, tests, load probe, pinned package, signed registry, install, run\n'
