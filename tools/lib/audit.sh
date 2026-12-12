#!/usr/bin/env bash
# tools/rook audit
set -euo pipefail

dir=""; explicit_rl=""; source_root=""
tests=1; load=0; publish=0; sign_key=""; trust_key=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --no-tests) tests=0; shift ;;
    --load) load=1; shift ;;
    --publish) publish=1; shift ;;
    --sign) sign_key="${2:-}"; shift 2 ;;
    --trust-key) trust_key="${2:-}"; shift 2 ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook audit <module-dir> [options]

Run the native authoring gate, package the exact archive, validate it through
`rl module registry check`, and apply the devkit's static quality policy. Exit 1
on any hard failure. An AI agent should not claim a module is publishable until
this passes.

  --tests           Run the module tests (default)
  --no-tests        Skip the test suite
  --load            Also run the production loader in a temporary root
  --publish         Publish policy: require a source without local project paths,
                    a signed package (--sign) and the matching --trust-key.
  --sign KEY        Publisher ECDSA P-256 private key for a signed package
  --trust-key PEM   Publisher public key for the registry package gate
  --rl PATH         Contract-3 launcher
  --source ROOT     Optional Rook checkout

  tools/rook audit ~/src/Acme.Game
  tools/rook audit ~/src/Acme.Game --publish --sign publisher.pem --trust-key publisher-public.pem
USAGE
      exit 0 ;;
    -*) die "Unknown audit option '$1'." ;;
    *) dir="$1"; shift ;;
  esac
done

need_arg "$dir" "module directory"
[[ -d "$dir" ]] || die "'$dir' is not a directory."
[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No contract-3 rl found. Install the launcher release, build a checkout, or pass --rl."
if (( publish )); then
  [[ -n "$sign_key" ]] || die "--publish needs --sign KEY (a signed archive is mandatory)."
  [[ -n "$trust_key" ]] || die "--publish needs --trust-key PEM (the matching public key)."
fi
[[ -z "$sign_key" || -f "$sign_key" ]] || die "--sign '$sign_key' does not exist."
[[ -z "$trust_key" || -f "$trust_key" ]] || die "--trust-key '$trust_key' does not exist."

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-audit.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/packages" "$work/registry/modules" "$work/registry/packages"

hard=0
policy_args=("$dir")
(( publish )) && policy_args=(--publish "$dir")
if ! python3 "$DEVKIT_ROOT/tools/lib/audit_policy.py" "${policy_args[@]}" >"$work/policy.log"; then
  hard=$((hard + 1))
fi
warnings=$(grep -c '^WARN ' "$work/policy.log" || true)
cat "$work/policy.log"

info "Native source gate"
check_args=(check "$dir" --rl "$rl")
(( tests )) && check_args+=(--tests)
(( load )) && check_args+=(--load)
if ! "$DEVKIT_ROOT/tools/rook" "${check_args[@]}" >"$work/check.log" 2>&1; then
  hard=$((hard + 1))
  cat "$work/check.log" >&2
else
  printf '  passed  rl module check\n' >&2
fi

info "Package and registry shape"
package_args=(package "$dir" --output "$work/packages" --rl "$rl")
[[ -z "$sign_key" ]] || package_args+=(--sign "$sign_key")
if ! "$DEVKIT_ROOT/tools/rook" "${package_args[@]}" >"$work/package.log" 2>&1; then
  hard=$((hard + 1))
  cat "$work/package.log" >&2
else
  archive="$(find "$work/packages" -maxdepth 1 -name '*.tar.gz' -print -quit)"
  if [[ -z "$archive" ]]; then
    hard=$((hard + 1))
    printf '  failed  pack produced no archive\n' >&2
  else
    module_id="$(tar -tzf "$archive" | sed -n '1s#/.*##p' | head -1)"
    manifest="$(tar -xOzf "$archive" "$module_id/module.json")"
    printf '%s\n' "$manifest" >"$work/manifest.json"
    cp "$archive" "$work/registry/packages/"
    jq -n --arg id "$module_id" \
      --arg version "$(jq -r '.version' "$work/manifest.json")" \
      --arg kind "$(jq -r '.kind // "extension"' "$work/manifest.json")" \
      --arg url "packages/$(basename "$archive")" \
      --argjson api "$(jq '.minHostApi' "$work/manifest.json")" \
      --argjson deps "$(jq '[.after[]? | {id: ., range: "*"}]' "$work/manifest.json")" \
      '{id:$id,version:$version,kind:$kind,displayName:$id,summary:"audited package",package:{url:$url},dependencies:$deps,minHostApi:$api}' \
      >"$work/registry/modules/$module_id.json"
    check=(--no-color module registry check "$work/registry")
    if [[ -n "$trust_key" ]]; then
      check+=(--trust-key "$trust_key")
    else
      check+=(--allow-unsigned)
    fi
    if ! "$rl" "${check[@]}" >"$work/registry.log" 2>&1; then
      hard=$((hard + 1))
      cat "$work/registry.log" >&2
    else
      printf '  passed  rl module registry check\n' >&2
    fi
  fi
fi

printf '\nAudit %s: %s (%s hard, %s warning(s))\n' \
  "$dir" "$([[ "$hard" -eq 0 ]] && printf passed || printf FAILED)" "$hard" "$warnings"
(( hard == 0 ))
