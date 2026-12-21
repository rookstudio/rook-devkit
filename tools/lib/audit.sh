#!/usr/bin/env bash
# tools/rook audit
set -euo pipefail

dir=""; explicit_rl=""; source_root=""; report=""; profile=""
tests=1; load=0; publish=0; keep=0; json=0; sign_key=""; trust_key=""; tier=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --tests) tests=1; shift ;;
    --no-tests) tests=0; shift ;;
    --load) load=1; shift ;;
    --publish) publish=1; shift ;;
    --tier) tier="${2:-}"; shift 2 ;;
    --sign) sign_key="${2:-}"; shift 2 ;;
    --trust-key) trust_key="${2:-}"; shift 2 ;;
    --report) report="${2:-}"; shift 2 ;;
    --keep) keep=1; shift ;;
    --json) json=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook audit <module-dir> [options]

Delegate to the optional native `dev` module:
  rl dev audit <module-dir> [--tier draft|preview|publish] [--no-tests] [--load]
                           [--sign KEY] [--trust-key PEM] [--report FILE]

The native audit runs the source policy, `rl module check`, `rl module pack`,
`rl module verify` and `rl module registry check`, and writes a JSON scorecard.
This wrapper maps flags, prints that scorecard concisely and preserves its exit
status. It does not implement a second policy. A hard failure or failed tier
exits non-zero.

  --tests           Run the module tests (default)
  --no-tests        Skip the test suite (draft tier only)
  --load            Perform the structural entry metadata check; no assembly is loaded
  --tier TIER       draft, preview or publish
  --publish         Alias for --tier publish; requires --sign and --trust-key
  --sign KEY        Publisher ECDSA P-256 private key for a signed package
  --trust-key PEM   Publisher public key for package and registry verification
  --report FILE     Write the native JSON scorecard to FILE
  --keep            Keep the temporary audit root and print its path
  --json            Pass through the launcher's machine-readable envelope
  --profile DIR     Profile whose launcher/dev module should run the audit
  --rl PATH         Module-contract launcher
  --source ROOT     Optional Rook checkout used to find a built launcher

Install the optional `dev` module once, for example:
  rl module registry install dev
  # or: rl module pack <rook-modules>/modules/Re.Module.Dev --output /tmp/rook-dev
  #     rl module install /tmp/rook-dev/dev-*.tar.gz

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
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
if [[ -n "$profile" ]]; then
  RL_PROFILE="$(to_native_path "$profile")" require_native_dev "$rl" "rl dev audit"
else
  require_native_dev "$rl" "rl dev audit"
fi
if (( publish )); then
  tier=publish
fi
case "$tier" in
  ""|draft|preview|publish) ;;
  *) die "--tier must be draft, preview or publish." ;;
esac
if [[ "$tier" = publish ]]; then
  [[ -n "$sign_key" ]] || die "--tier publish needs --sign KEY (a signed archive is mandatory)."
  [[ -n "$trust_key" ]] || die "--tier publish needs --trust-key PEM (the matching public key)."
fi
[[ -z "$sign_key" || -f "$sign_key" ]] || die "--sign '$sign_key' does not exist."
[[ -z "$trust_key" || -f "$trust_key" ]] || die "--trust-key '$trust_key' does not exist."

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-audit.XXXXXX")"
trap 'rm -rf "$work"' EXIT
report_path="$report"
[[ -n "$report_path" ]] || report_path="$work/audit.json"

native=(dev audit "$(to_native_path "$dir")")
(( tests )) || native+=(--no-tests)
(( load )) && native+=(--load)
[[ -z "$tier" ]] || native+=(--tier "$tier")
[[ -z "$sign_key" ]] || native+=(--sign "$(to_native_path "$sign_key")")
[[ -z "$trust_key" ]] || native+=(--trust-key "$(to_native_path "$trust_key")")
(( keep )) && native+=(--keep)
native+=(--report "$(to_native_path "$report_path")")

global=()
[[ -z "$profile" ]] || global+=(--profile "$(to_native_path "$profile")")
if (( json )); then
  status=0
  "$rl" --no-color "${global[@]}" --json "${native[@]}" || status=$?
  exit "$status"
fi

status=0
"$rl" --no-color "${global[@]}" "${native[@]}" >"$work/native.log" 2>&1 || status=$?
if [[ ! -f "$report_path" ]]; then
  cat "$work/native.log" >&2
  die "rl dev audit did not write a scorecard (exit $status)."
fi
if (( status != 0 )); then
  cat "$work/native.log" >&2
fi

summary_status=0
python3 - "$report_path" <<'PY' || summary_status=$?
import json
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as handle:
        audit = json.load(handle)
except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
    print(f"audit report unreadable: {error}", file=sys.stderr)
    raise SystemExit(3)

hard = audit.get("hard") or []
warnings = audit.get("warnings") or []
checks = audit.get("checks") or []
succeeded = bool(audit.get("succeeded")) and not hard
source = audit.get("source") or "(unknown)"
tier = audit.get("tier") or "draft"
module = audit.get("module") or "(unknown)"
version = audit.get("version") or "(unknown)"

print(
    f"Audit {source}: {'passed' if succeeded else 'FAILED'} "
    f"({tier} tier, {len(hard)} hard, {len(warnings)} warning(s))"
)
print(f"  module     {module} {version}")
for check in checks:
    name = check.get("name") or "?"
    state = check.get("status") or "?"
    detail = check.get("detail") or ""
    print(f"  {state:<8}  {name}{' - ' + detail if detail else ''}")
for problem in hard:
    print(f"HARD {problem}")
for warning in warnings:
    print(f"WARN {warning}")
raise SystemExit(0 if succeeded else 1)
PY

if (( status != 0 || summary_status != 0 )); then
  exit 1
fi
