#!/usr/bin/env bash
# tools/rook capabilities
set -euo pipefail

explicit_rl=""; source_root=""; profile=""; json=0; installed=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --rl) explicit_rl="${2:-}"; shift 2 ;;
    --source|--root) source_root="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    --installed) installed=1; shift ;;
    -h|--help)
      cat <<'USAGE'
Usage: tools/rook capabilities [options]

Read the installed command surface from `rl --json commands` and print it grouped
by command root, for an agent choosing a seam. It needs a module-contract launcher
only; the optional native `dev` module is not required.

  --json         Print one normalized JSON document (roots, routes, summaries)
  --installed    Also list installed modules (`rl --json module list`)
  --profile DIR  Profile whose launcher and modules should be read
  --rl PATH      Contract-3 launcher (default: built source, then installed rl)
  --source ROOT  Optional Rook checkout used to find a built launcher

Missing tools are reported, not emulated: this command uses Python 3 because the
devkit requires it, and it never falls back to a second command catalog.

Examples:
  tools/rook capabilities
  tools/rook capabilities --installed
  tools/rook capabilities --json
USAGE
      exit 0 ;;
    -*) die "Unknown capabilities option '$1'." ;;
    *) die "capabilities takes options only; got '$1'." ;;
  esac
done

[[ -n "$source_root" ]] || source_root="$(find_rook_root "" 2>/dev/null || true)"
rl="$(resolve_rl "$source_root" "$explicit_rl" || true)"
[[ -n "$rl" ]] || die "No module-contract rl found. Install the launcher release, build a checkout, or pass --rl."
have python3 || die "Python 3 is required to read the rl JSON envelope."

work="$(mktemp -d "${TMPDIR:-/tmp}/rook-capabilities.XXXXXX")"
trap 'rm -rf "$work"' EXIT

global=(--no-color)
[[ -z "$profile" ]] || global+=(--profile "$(to_native_path "$profile")")

status=0
"$rl" "${global[@]}" --json commands >"$work/commands.json" 2>"$work/commands.err" || status=$?
if (( status != 0 )) || [[ ! -s "$work/commands.json" ]]; then
  cat "$work/commands.err" >&2 || true
  die "rl --json commands failed (exit $status); the command surface is unavailable."
fi

modules_file=""
modules_status=0
if (( installed )); then
  modules_file="$work/modules.json"
  "$rl" "${global[@]}" --json module list >"$modules_file" 2>"$work/modules.err" || modules_status=$?
fi

python3 - "$work/commands.json" "$modules_file" "$modules_status" "$json" "$installed" "$rl" <<'PY'
import json
import signal
import sys

try:
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
except (AttributeError, ValueError):
    pass

commands_path, modules_path, modules_status, as_json, include_modules, rl = sys.argv[1:]

def load(path):
    if not path:
        return {}
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        return {"__error__": str(error)}

def unwrap(document):
    data = document.get("data") if isinstance(document, dict) else None
    if isinstance(data, dict):
        return data
    return document if isinstance(document, dict) else {}

def read_commands(document):
    data = unwrap(document)
    payload = data.get("payload") if isinstance(data, dict) else None
    source = payload if isinstance(payload, dict) else data
    if isinstance(source, dict) and isinstance(source.get("commands"), list):
        commands = []
        for entry in source["commands"]:
            if not isinstance(entry, dict):
                continue
            path = entry.get("path") or []
            route = " ".join(str(part) for part in path if str(part))
            if not route:
                route = str(entry.get("id") or "")
            if not route:
                continue
            root = str(path[0]) if path else route.split()[0]
            commands.append({
                "route": route,
                "root": root,
                "summary": str(entry.get("summary") or ""),
            })
        return commands
    fields = source.get("fields") if isinstance(source, dict) else None
    if isinstance(fields, list):
        commands = []
        for field in fields:
            if not isinstance(field, dict):
                continue
            route = str(field.get("label") or "")
            if not route or route == "Commands":
                continue
            commands.append({
                "route": route,
                "root": route.split()[0],
                "summary": str(field.get("value") or ""),
            })
        return commands
    return []

commands_document = load(commands_path)
commands = read_commands(commands_document)
if not commands:
    error = commands_document.get("__error__") if isinstance(commands_document, dict) else None
    detail = f": {error}" if error else ""
    print(f"rl --json commands returned no command catalog{detail}", file=sys.stderr)
    raise SystemExit(2)

groups = {}
for entry in commands:
    groups.setdefault(entry["root"], []).append(entry)
for entries in groups.values():
    entries.sort(key=lambda entry: entry["route"])

modules = []
module_error = None
if include_modules:
    if modules_status != "0":
        module_error = f"rl --json module list failed (exit {modules_status})"
    else:
        module_document = load(modules_path)
        if isinstance(module_document, dict) and module_document.get("__error__"):
            module_error = str(module_document["__error__"])
        else:
            data = unwrap(module_document)
            payload = data.get("payload")
            source = payload if isinstance(payload, dict) else data
            for entry in source.get("modules") or []:
                if not isinstance(entry, dict):
                    continue
                modules.append({
                    key: entry.get(key)
                    for key in ("id", "version", "kind", "origin", "distribution", "root")
                })
            modules.sort(key=lambda entry: str(entry.get("id") or ""))

if as_json == "1":
    document = {
        "rl": rl,
        "commandCount": len(commands),
        "roots": [
            {
                "root": root,
                "commandCount": len(groups[root]),
                "commands": groups[root],
            }
            for root in sorted(groups)
        ],
    }
    if include_modules:
        document["modules"] = modules
        if module_error:
            document["moduleError"] = module_error
    print(json.dumps(document, indent=2, sort_keys=True))
    raise SystemExit(0)

print(f"Rook capability roots ({len(commands)} commands)")
print(f"rl: {rl}")
for root in sorted(groups):
    print(f"\n{root} ({len(groups[root])})")
    for entry in groups[root]:
        print(f"  {entry['route']}")

if include_modules:
    print(f"\nInstalled modules ({len(modules)})")
    if module_error:
        print(f"  unavailable: {module_error}")
    for entry in modules:
        print(
            "  {id} {version} [{kind}] {origin}/{distribution} {root}".format(
                id=entry.get("id") or "?",
                version=entry.get("version") or "?",
                kind=entry.get("kind") or "?",
                origin=entry.get("origin") or "?",
                distribution=entry.get("distribution") or "?",
                root=entry.get("root") or "?",
            )
        )
PY
