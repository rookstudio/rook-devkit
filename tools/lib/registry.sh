#!/usr/bin/env bash
# tools/rook registry
set -euo pipefail

sub="${1:-help}"
if [[ $# -gt 0 ]]; then shift; fi

usage() {
  cat <<'EOF'
Usage: tools/rook registry <init|add|remove|verify|build> [options]

  init DIR [--name NAME]
      Create DIR/modules and DIR/packages for a child registry.

  add ARCHIVE --registry DIR [options]
      Delegate to `rl dev registry add DIR ARCHIVE`.
      Options: --display-name NAME --summary TEXT --group GROUP --tags a,b
               --license SPDX --homepage URL --source URL --optional --default
               --replace --rl PATH
      The package manifest owns the module id, version, kind, minHostApi and
      `after` dependencies. --kind, --min-host-api and --depends are refused
      instead of rewriting what the native writer derives.

  remove DIR ID [--keep-package] [--rl PATH]
      Delegate to `rl dev registry remove DIR ID`.

  verify DIR [--rl PATH] [--trust-key PEM] [--allow-unsigned]
      Delegate to `rl dev registry check`. Unsigned packages are refused unless
      --allow-unsigned is explicit.

  build DIR --rook-registry ROOT [options]
      Run `rl dev registry check` and then the official canonical builder
      (rook-registry/scripts/build-registry.py).
      Options: --name NAME --key PRIVATE.pem --package-base-url URL
               --expires-days N --out FILE --rl PATH --trust-key PEM
               --allow-unsigned (local draft only)

The devkit does not reimplement the registry writer, canonical text, signature or
package checks. The optional `dev` module owns add, remove and check; build only
adds the official builder on top. Copy registry.json and packages/ to the same
host.
EOF
  exit 0
}

need_arg() { if [[ -z "${1:-}" ]]; then die "Missing $2."; fi; }

resolve_registry_rl() {
  local explicit="${1:-}" root
  root="$(find_rook_root "" 2>/dev/null || true)"
  resolve_rl "$root" "$explicit" || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
}

cmd_init() {
  dir=""; name=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name) name="${2:-}"; shift 2 ;;
      -h|--help) usage ;;
      -*) die "Unknown registry init option '$1'." ;;
      *) dir="$1"; shift ;;
    esac
  done
  need_arg "$dir" "registry directory"
  mkdir -p "$dir/modules" "$dir/packages"
  ok "Initialized child registry $dir"
  if [[ -n "$name" ]]; then printf '  name    %s\n' "$name"; fi
  printf '  next    tools/rook registry add <archive> --registry %s --display-name ... --summary ...\n' "$dir"
}

cmd_add() {
  archive=""; registry=""; display=""; summary=""; group=""
  tags=""; license=""; homepage=""; source_url=""; optional=0; default=0; replace=0
  explicit_rl=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --registry) registry="${2:-}"; shift 2 ;;
      --display-name) display="${2:-}"; shift 2 ;;
      --summary) summary="${2:-}"; shift 2 ;;
      --group) group="${2:-}"; shift 2 ;;
      --tags) tags="${2:-}"; shift 2 ;;
      --license) license="${2:-}"; shift 2 ;;
      --homepage) homepage="${2:-}"; shift 2 ;;
      --source) source_url="${2:-}"; shift 2 ;;
      --optional) optional=1; shift ;;
      --default) default=1; shift ;;
      --replace) replace=1; shift ;;
      --rl) explicit_rl="${2:-}"; shift 2 ;;
      --kind|--min-host-api|--depends)
        die "$1 is not supported: rl dev registry add derives it from the package manifest. Remove $1." ;;
      -h|--help) usage ;;
      -*) die "Unknown registry add option '$1'." ;;
      *) archive="$1"; shift ;;
    esac
  done
  need_arg "$archive" "package archive"
  need_arg "$registry" "registry directory"
  [[ -f "$archive" ]] || die "Archive '$archive' does not exist."
  [[ "$archive" == *.tar.gz ]] || die "Expected a .tar.gz module archive (rl dev registry add reads that format)."
  rl="$(resolve_registry_rl "$explicit_rl")"
  require_native_dev "$rl" "rl dev registry"

  args=(dev registry add "$(to_native_path "$registry")" "$(to_native_path "$archive")")
  [[ -z "$display" ]] || args+=(--display-name "$display")
  [[ -z "$summary" ]] || args+=(--summary "$summary")
  [[ -z "$group" ]] || args+=(--group "$group")
  [[ -z "$tags" ]] || args+=(--tags "$tags")
  [[ -z "$license" ]] || args+=(--license "$license")
  [[ -z "$homepage" ]] || args+=(--homepage "$homepage")
  [[ -z "$source_url" ]] || args+=(--source "$source_url")
  (( optional )) && args+=(--optional)
  (( default )) && args+=(--default)
  (( replace )) && args+=(--replace)
  "$rl" --no-color "${args[@]}"
  printf '  next    tools/rook registry build %s --rook-registry <checkout> --name "..." [--key ...]\n' "$registry" >&2
}

cmd_remove() {
  registry=""; id=""; explicit_rl=""; keep_package=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --keep-package) keep_package=1; shift ;;
      --rl) explicit_rl="${2:-}"; shift 2 ;;
      -h|--help) usage ;;
      -*) die "Unknown registry remove option '$1'." ;;
      *) if [[ -z "$registry" ]]; then registry="$1"; elif [[ -z "$id" ]]; then id="$1"; else die "Unexpected argument '$1'."; fi; shift ;;
    esac
  done
  need_arg "$registry" "registry directory"
  need_arg "$id" "module id"
  rl="$(resolve_registry_rl "$explicit_rl")"
  require_native_dev "$rl" "rl dev registry"
  args=(dev registry remove "$(to_native_path "$registry")" "$id")
  (( keep_package )) && args+=(--keep-package)
  "$rl" --no-color "${args[@]}"
}

cmd_verify() {
  dir=""; explicit_rl=""; key=""; allow_unsigned=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --rl) explicit_rl="${2:-}"; shift 2 ;;
      --trust-key) key="${2:-}"; shift 2 ;;
      --allow-unsigned) allow_unsigned=1; shift ;;
      -h|--help) usage ;;
      -*) die "Unknown registry verify option '$1'." ;;
      *) dir="$1"; shift ;;
    esac
  done
  need_arg "$dir" "registry directory"
  [[ -d "$dir/modules" ]] || die "'$dir' has no modules/ directory."
  if [[ "$allow_unsigned" -eq 0 && -z "$key" ]]; then
    die "Pass --trust-key PEM for a publication check, or --allow-unsigned for a local draft."
  fi
  [[ -z "$key" || -f "$key" ]] || die "--trust-key '$key' does not exist."
  rl="$(resolve_registry_rl "$explicit_rl")"
  require_native_dev "$rl" "rl dev registry"
  args=(dev registry check "$(to_native_path "$dir")")
  if [[ "$allow_unsigned" -eq 1 ]]; then
    args+=(--allow-unsigned)
    [[ -z "$key" ]] || args+=(--trust-key "$(to_native_path "$key")")
  else
    args+=(--trust-key "$(to_native_path "$key")")
  fi
  "$rl" --no-color "${args[@]}"
}

cmd_build() {
  dir=""; rook_registry="${ROOK_REGISTRY:-}"; name="Rook community modules"
  key=""; base_url=""; days="90"; out="registry.json"; trust_key=""; allow_unsigned=0
  explicit_rl=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --rook-registry) rook_registry="${2:-}"; shift 2 ;;
      --name) name="${2:-}"; shift 2 ;;
      --key) key="${2:-}"; shift 2 ;;
      --rl) explicit_rl="${2:-}"; shift 2 ;;
      --trust-key) trust_key="${2:-}"; shift 2 ;;
      --allow-unsigned) allow_unsigned=1; shift ;;
      --package-base-url) base_url="${2:-}"; shift 2 ;;
      --expires-days) days="${2:-}"; shift 2 ;;
      --out) out="${2:-}"; shift 2 ;;
      -h|--help) usage ;;
      -*) die "Unknown registry build option '$1'." ;;
      *) dir="$1"; shift ;;
    esac
  done
  need_arg "$dir" "registry directory"
  need_arg "$rook_registry" "--rook-registry (or ROOK_REGISTRY)"
  builder="$rook_registry/scripts/build-registry.py"
  [[ -f "$builder" ]] || die "Missing $builder; point --rook-registry at a rook-registry checkout."
  if [[ -z "$trust_key" && -f "$rook_registry/keys/official-module-public.pem" ]]; then
    trust_key="$rook_registry/keys/official-module-public.pem"
  fi
  rl="$(resolve_registry_rl "$explicit_rl")"
  require_native_dev "$rl" "rl dev registry"
  check=(dev registry check "$(to_native_path "$dir")")
  if [[ "$allow_unsigned" -eq 1 ]]; then
    check+=(--allow-unsigned)
    [[ -z "$trust_key" ]] || check+=(--trust-key "$(to_native_path "$trust_key")")
  else
    [[ -n "$trust_key" ]] || die "Pass --trust-key PEM or --allow-unsigned for the package gate."
    check+=(--trust-key "$(to_native_path "$trust_key")")
  fi
  "$rl" --no-color "${check[@]}" || die "Registry packages failed the publication gate."
  args=(--dir "$dir" --name "$name" --expires-days "$days" --out "$out")
  if [[ -n "$key" ]]; then args+=(--key "$key"); fi
  if [[ -n "$base_url" ]]; then args+=(--package-base-url "$base_url"); fi
  python3 "$builder" "${args[@]}"
  ok "Built $dir/$out"
  printf '  next    serve %s and %s over HTTPS; clients verify with the publisher key\n' \
    "$dir/$out" "$dir/packages"
}

case "$sub" in
  help|-h|--help) usage ;;
  init) cmd_init "$@" ;;
  add) cmd_add "$@" ;;
  remove) cmd_remove "$@" ;;
  verify) cmd_verify "$@" ;;
  build) cmd_build "$@" ;;
  *) die "Unknown registry command '$sub'. Run 'tools/rook registry --help'." ;;
esac
