#!/usr/bin/env bash
# tools/rook grants
set -euo pipefail

module_dir=""; explicit_rl=""; source_root=""; json=0; schema=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    --schema) schema=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook grants <module-dir> [options]
       tools/rook grants --schema [options]

Delegate to the native module command:
  rl module grants <module-dir>
  rl module grants --schema

Inspect the module's declared sandbox grants through the launcher. The wrapper
runs the native JSON surface and prints the normalized Module, Grants and
Summary lines; it does not parse or validate sandbox.grants.json itself.
Declarations are not authority: host consent, admission and runtime policy decide
which grants, if any, apply.

  --json         Print the launcher's normalized machine-readable envelope
  --schema       Print the exact protocol/module-grants.schema.json document bytes
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Examples:
  tools/rook grants ~/src/Acme.Game
  tools/rook grants --schema > module-grants.schema.json
USAGE
      exit 0 ;;
    -*) die "Unknown grants option '$1'." ;;
    *)
      [[ -z "$module_dir" ]] || die "grants takes one module directory; got extra argument '$1'."
      module_dir="$1"; shift ;;
  esac
done

[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."

if (( schema )); then
  [[ -z "$module_dir" ]] || die "--schema does not take a module directory; got '$module_dir'."
  (( ! json )) || die "--json cannot be combined with --schema; redirect the schema bytes instead."
  work="$(mktemp -d "${TMPDIR:-/tmp}/rook-grants-schema.XXXXXX")"
  trap 'rm -rf "$work"' EXIT
  "$rl" --no-color module grants --schema --output "$(to_native_path "$work/schema.json")" >/dev/null
  cat "$work/schema.json"
  exit 0
fi

need_arg "$module_dir" "module directory"
[[ -d "$module_dir" ]] || die "'$module_dir' is not a directory."
have python3 || die "Python 3 is required to read the rl JSON envelope."

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-grants.XXXXXX")"
trap 'rm -rf "$work"' EXIT

status=0
"$rl" --no-color --json module grants "$(to_native_path "$module_dir")" \
  >"$work/envelope.json" 2>"$work/grants.err" || status=$?
if (( status != 0 )); then
  cat "$work/grants.err" >&2 || true
  die "rl --json module grants failed (exit $status); the grants surface is unavailable."
fi

python3 - "$work/envelope.json" "$json" <<'PY'
import json
import sys

path, as_json = sys.argv[1:3]
try:
    with open(path, encoding="utf-8") as handle:
        document = json.load(handle)
except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
    print(f"rl --json module grants returned an unreadable envelope: {error}", file=sys.stderr)
    raise SystemExit(2)

data = document.get("data") if isinstance(document, dict) and isinstance(document.get("data"), dict) else document
payload = data.get("payload") if isinstance(data, dict) and isinstance(data.get("payload"), dict) else None
if payload is None and isinstance(data, dict) and (
    "grantCount" in data or "summary" in data or "schema" in data
):
    payload = data
if payload is None:
    detail = ""
    if isinstance(data, dict):
        message = data.get("message") or data.get("error")
        if message:
            detail = f": {message}"
    print(f"rl --json module grants returned no payload{detail}", file=sys.stderr)
    raise SystemExit(2)

if as_json == "1":
    print(json.dumps(document, indent=2, sort_keys=True))
    raise SystemExit(0)

module_id = payload.get("moduleId") or payload.get("module")
module_label = str(module_id) if module_id not in (None, "") else str(payload.get("path") or "(unknown)")
grant_count = payload.get("grantCount")
grant_label = str(grant_count) if grant_count is not None else "?"
schema_version = payload.get("schemaVersion")
valid = payload.get("valid")
details = []
if schema_version is not None:
    details.append(f"schema {schema_version}")
if isinstance(valid, bool):
    details.append("valid" if valid else "invalid")
suffix = f" ({', '.join(details)})" if details else ""
summary = payload.get("summary")
lines = summary if isinstance(summary, list) else []

print(f"Module: {module_label}")
path_label = payload.get("path")
if isinstance(path_label, str) and path_label and path_label != module_label:
    print(f"Path: {path_label}")
print(f"Grants: {grant_label}{suffix}")
print("Summary:")
if lines:
    for line in lines:
        print(f"  {line}")
else:
    print("  (none)")
PY
