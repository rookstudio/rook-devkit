#!/usr/bin/env bash
# tools/rook package
set -euo pipefail

dir=""; sign_key=""; rid=""; portable=0; explicit_rl=""; source_root=""; output=""; project=""; json=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sign) sign_key="${2:-}"; shift 2 ;;
    --rid) rid="${2:-}"; shift 2 ;;
    --portable) portable=1; shift ;;
    --rook|--source) source_root="${2:-}"; shift 2 ;;
    --output) output="${2:-}"; shift 2 ;;
    --project) project="${2:-}"; shift 2 ;;
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook package <module-dir> [options]

Delegates to the module-contract launcher:
  rl module pack <project> [--output DIR] [--rid RID] [--portable] [--key PEM]

  --sign KEY        Sign the package with an ECDSA P-256 private key (signature version 5)
  --rid RID         Runtime identifier (default: host runtime)
  --portable        Publish without a runtime identifier
  --output DIR      Archive directory (default: <module>/artifacts/modules)
  --project FILE    Module csproj (default: the module directory)
  --rl PATH         Contract-3 launcher (default: installed rl, then a source build)
  --json            Machine output

The launcher owns publish, host-assembly stripping, provenance.json, signing and
the deterministic archive. The devkit no longer ships a parallel packager.
EOF
      exit 0 ;;
    -*) die "Unknown package option '$1'." ;;
    *) dir="$1"; shift ;;
  esac
done

need_arg "$dir" "module directory"
[[ -d "$dir" ]] || die "'$dir' is not a directory."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, or pass --rl <path>."
if [[ -n "$sign_key" && ! -f "$sign_key" ]]; then
  die "Signing key '$sign_key' does not exist."
fi

args=(module pack "$(to_native_path "$project")")
if [[ -z "$project" ]]; then
  args=(module pack "$(to_native_path "$dir")")
fi
[[ -z "$output" ]] || args+=(--output "$(to_native_path "$output")")
[[ -z "$rid" ]] || args+=(--rid "$rid")
(( portable )) && args+=(--portable)
[[ -z "$sign_key" ]] || args+=(--key "$(to_native_path "$sign_key")")
(( json )) && args+=(--json)

exec "$rl" "${args[@]}"
