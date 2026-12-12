#!/usr/bin/env bash
# tools/rook package
set -euo pipefail

dir=""; sign_key=""; rid="${RID:-}"; portable=0; rook_arg=""; output=""; project=""; json=0

host_rid() {
  case "${ROOK_HOST_OS:-$(uname -s 2>/dev/null || printf unknown)}" in
    MINGW*|MSYS*|CYGWIN*)
      case "$(uname -m 2>/dev/null || true)" in
        aarch64|arm64) printf 'win-arm64\n' ;;
        *) printf 'win-x64\n' ;;
      esac ;;
    Darwin)
      case "$(uname -m 2>/dev/null || true)" in
        arm64) printf 'osx-arm64\n' ;;
        *) printf 'osx-x64\n' ;;
      esac ;;
    *)
      case "$(uname -m 2>/dev/null || true)" in
        aarch64|arm64) printf 'linux-arm64\n' ;;
        armv7*) printf 'linux-arm\n' ;;
        *) printf 'linux-x64\n' ;;
      esac ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sign) sign_key="${2:-}"; shift 2 ;;
    --rid) rid="${2:-}"; shift 2 ;;
    --portable) portable=1; shift ;;
    --rook|--source) rook_arg="${2:-}"; shift 2 ;;
    --output) output="${2:-}"; shift 2 ;;
    --project) project="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook package <module-dir> [options]

  --sign KEY        Sign the package with an ECDSA P-256 private key (v3)
  --rid RID         Runtime identifier (default: host RID, e.g. win-x64 or linux-x64)
  --portable        Omit --runtime (portable package)
  --rook ROOT       Rook checkout providing provenance/sign scripts
  --project FILE    Module csproj (default: first non-test csproj)
  --output DIR      Output directory (default: <module>/artifacts/modules)
  --json            Machine output

Requires a Rook checkout for scripts/check-module-provenance.sh and scripts/sign-module.sh.
EOF
      exit 0 ;;
    -*) die "Unknown package option '$1'." ;;
    *) dir="$1"; shift ;;
  esac
done

need_arg "$dir" "module directory"
[[ -d "$dir" ]] || die "'$dir' is not a directory."
dir="$(cd "$dir" && pwd)"
[[ -f "$dir/module.json" ]] || die "No module.json in $dir."

if ! rook_root="$(find_rook_root "$rook_arg")"; then exit 1; fi
[[ -n "$rook_root" ]] || die "Package needs a Rook checkout for the provenance/sign scripts; pass --rook or set ROOK_ROOT."
[[ -f "$rook_root/scripts/check-module-provenance.sh" ]] || die "Missing $rook_root/scripts/check-module-provenance.sh."
have jq || die "Packaging needs jq for the official provenance script. Install jq (https://jqlang.github.io/jq/download/), or run the package step inside WSL."
if [[ -n "$sign_key" ]]; then
  [[ -f "$sign_key" ]] || die "Signing key '$sign_key' does not exist."
  [[ -f "$rook_root/scripts/sign-module.sh" ]] || die "Missing $rook_root/scripts/sign-module.sh."
fi

if [[ -z "$project" ]]; then
  project="$(find "$dir" -maxdepth 2 -name '*.csproj' -not -path '*/tests/*' -print -quit)"
fi
[[ -n "$project" && -f "$project" ]] || die "No module csproj found; pass --project."

if ! python3 "$DEVKIT_ROOT/tools/lib/manifest_check.py" "$dir/module.json" >/dev/null; then
  die "module.json failed validation; run 'tools/rook verify $dir' for details."
fi
id="$(manifest_field "$dir/module.json" id)"
version="$(manifest_field "$dir/module.json" version)"
assembly="$(manifest_field "$dir/module.json" assembly)"
[[ -n "$id" && -n "$version" && -n "$assembly" ]] || die "module.json needs id, version and assembly."
case "$version" in
  */*|*\\*) die "module.json version '$version' cannot contain a path separator." ;;
esac
[[ -n "$output" ]] || output="$dir/artifacts/modules"
mkdir -p "$output"

if (( ! portable )) && [[ -z "$rid" ]]; then
  rid="$(host_rid)"
fi

stage="$(mktemp -d "${TMPDIR:-/tmp}/rook-package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
publish_dir="$stage/modules/$id"
mkdir -p "$publish_dir"

publish_args=(publish "$(to_native_path "$project")" --configuration Release --self-contained false
  -p:DebugType=None -p:DebugSymbols=false -p:ModuleVersion="$version"
  --output "$(to_native_path "$publish_dir")" --nologo)
if (( ! portable )); then
  publish_args+=(--runtime "$rid")
fi

info "Publishing $id $version${rid:+ for $rid}"
dotnet "${publish_args[@]}"

# Match the official package scripts: debug symbols and XML docs are not
# runtime payload and make a portable archive needlessly large.
find "$publish_dir" -type f \( -name '*.pdb' -o -name '*.xml' \) -delete

# The manifest must ship even if the project does not copy it.
cp "$dir/module.json" "$publish_dir/module.json"
[[ -f "$publish_dir/$assembly" ]] || die "Published output is missing $assembly."

info "Stripping host-owned assemblies and writing provenance"
bash "$rook_root/scripts/check-module-provenance.sh" --strip "$stage"

if [[ -n "$sign_key" ]] || [[ -n "${RL_MODULE_SIGNING_KEY:-}" ]]; then
  key="$sign_key"
  [[ -n "$key" ]] || key="$RL_MODULE_SIGNING_KEY"
  info "Signing with $key"
  bash "$rook_root/scripts/sign-module.sh" "$publish_dir" "$key"
fi

archive="$output/$id-$version.tar.gz"
python3 "$DEVKIT_ROOT/tools/lib/archive.py" create "$archive" "$stage/modules" "$id"

if (( json )); then
  python3 - "$archive" "$id" "$version" <<'PY'
import hashlib,json,os,sys
path,module_id,version=sys.argv[1:]
digest=hashlib.sha256(open(path,"rb").read()).hexdigest()
print(json.dumps({
    "module":module_id,"version":version,"archive":os.path.abspath(path),
    "sha256":digest,"bytes":os.path.getsize(path),
},indent=2))
PY
else
  ok "Packaged $archive"
  printf '  sha256  %s\n' "$(python3 "$DEVKIT_ROOT/tools/lib/archive.py" sha256 "$archive")"
  printf '  next    rl module verify %s\n' "$archive"
fi
