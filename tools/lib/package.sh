#!/usr/bin/env bash
# tools/rook package
set -euo pipefail

dir=""; sign_key=""; rid="${RID:-linux-x64}"; portable=0; rook_arg=""; output=""; project=""; json=0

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
  --rid RID         Runtime identifier (default: linux-x64)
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
[[ -x "$rook_root/scripts/check-module-provenance.sh" ]] || die "Missing $rook_root/scripts/check-module-provenance.sh."
if [[ -n "$sign_key" ]]; then
  [[ -f "$sign_key" ]] || die "Signing key '$sign_key' does not exist."
  [[ -x "$rook_root/scripts/sign-module.sh" ]] || die "Missing $rook_root/scripts/sign-module.sh."
fi

if [[ -z "$project" ]]; then
  project="$(find "$dir" -maxdepth 2 -name '*.csproj' -not -path '*/tests/*' -print -quit)"
fi
[[ -n "$project" && -f "$project" ]] || die "No module csproj found; pass --project."

id="$(manifest_field "$dir/module.json" id)"
version="$(manifest_field "$dir/module.json" version)"
assembly="$(manifest_field "$dir/module.json" assembly)"
[[ -n "$id" && -n "$version" && -n "$assembly" ]] || die "module.json needs id, version and assembly."
[[ -n "$output" ]] || output="$dir/artifacts/modules"
mkdir -p "$output"

stage="$(mktemp -d "${TMPDIR:-/tmp}/rook-package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
publish_dir="$stage/modules/$id"
mkdir -p "$publish_dir"

publish_args=(publish "$project" --configuration Release --self-contained false
  -p:DebugType=None -p:DebugSymbols=false -p:ModuleVersion="$version"
  --output "$publish_dir" --nologo)
if (( ! portable )); then
  publish_args+=(--runtime "$rid")
fi

info "Publishing $id $version"
dotnet "${publish_args[@]}"

# The manifest must ship even if the project does not copy it.
cp "$dir/module.json" "$publish_dir/module.json"
[[ -f "$publish_dir/$assembly" ]] || die "Published output is missing $assembly."

info "Stripping host-owned assemblies and writing provenance"
"$rook_root/scripts/check-module-provenance.sh" --strip "$stage"

if [[ -n "$sign_key" ]] || [[ -n "${RL_MODULE_SIGNING_KEY:-}" ]]; then
  key="$sign_key"
  [[ -n "$key" ]] || key="$RL_MODULE_SIGNING_KEY"
  info "Signing with $key"
  "$rook_root/scripts/sign-module.sh" "$publish_dir" "$key"
fi

archive="$output/$id-$version.tar.gz"
tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
  -C "$stage/modules" -czf "$archive" "$id"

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
  printf '  sha256  %s\n' "$(sha256sum "$archive" | cut -d' ' -f1)"
  printf '  next    rl module verify %s\n' "$archive"
fi
