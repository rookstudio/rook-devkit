#!/usr/bin/env bash
# tools/rook friction
set -euo pipefail

cmd="${1:-help}"
if [[ $# -gt 0 ]]; then shift; fi

friction_usage() {
  cat <<'EOF'
Usage: tools/rook friction <init|add|path|list|share> [options]

The friction log is a local, append-only ROOK-FRICTION.md in the module project.
It records missing or awkward reusable platform seams and workarounds. The devkit
never uploads it; sharing is a manual, reviewed action.

  init                  Create the file with its privacy header.
  add <title>           Append one entry. Requires --area and --observed.
  path                  Print the file path.
  list                  Print the file path and entry count.
  share                 Print review instructions; do not upload anything.

add options:
  --project DIR         Project directory (default: current directory)
  --area NAME           Feature area, e.g. install, launch, content, accounts, cli
  --tried TEXT          What you attempted
  --expected TEXT       What a good shared seam would have provided
  --observed TEXT       What actually happened; required
  --workaround TEXT     What you did instead
  --seam TEXT           The generalized mechanism the platform should own
  --evidence TEXT       Command, path or error code; remove secrets and personal data
  --json                Machine-readable result

Entries are written even when a workaround succeeded. A per-game workaround is
evidence that a shared seam may be missing, not a reason to keep the copy.
EOF
}

project="$PWD"
area=""; tried=""; expected=""; observed=""; workaround=""; seam=""; evidence=""
json=0; title=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) project="${2:-}"; shift 2 ;;
    --area) area="${2:-}"; shift 2 ;;
    --tried) tried="${2:-}"; shift 2 ;;
    --expected) expected="${2:-}"; shift 2 ;;
    --observed) observed="${2:-}"; shift 2 ;;
    --workaround) workaround="${2:-}"; shift 2 ;;
    --seam) seam="${2:-}"; shift 2 ;;
    --evidence) evidence="${2:-}"; shift 2 ;;
    --json) json=1; shift ;;
    -h|--help) friction_usage; exit 0 ;;
    -*) die "Unknown friction option '$1'." ;;
    *)
      if [[ -z "$title" ]]; then title="$1"; shift
      else die "Unexpected argument '$1'."; fi ;;
  esac
done

[[ -d "$project" ]] || die "Project directory '$project' does not exist."
project="$(cd "$project" && pwd)"
file="$project/ROOK-FRICTION.md"

header() {
  cat <<'EOF'
# Rook friction log

Local, append-only notes about missing or awkward reusable platform seams. This
file is not telemetry: the devkit never uploads it. Review it yourself and remove
secrets, account data and personal paths before sharing it in an issue or a pull
request.

One entry per friction. Prefer the generalized mechanism the platform should own
over a per-game workaround. Commands, paths and error codes are the evidence.
EOF
}

sanitize() {
  python3 - "${HOME:-}" "$1" <<'PY'
import re, sys
home, text = sys.argv[1], sys.argv[2]
text = re.sub(r"\x1b\[[0-9;]*m", "", text)
if home:
    text = text.replace(home, "~")
print(" ".join(text.split()))
PY
}

check_secret() {
  local name="$1" value="$2"
  python3 - "$value" <<'PY' || die "Refusing to write $name: it looks like a secret. Remove credentials before recording friction."
import re, sys
text = sys.argv[1]
patterns = [
    r"gh[pousr]_[A-Za-z0-9]{20,}",
    r"github_pat_[A-Za-z0-9_]{20,}",
    r"sk-[A-Za-z0-9]{20,}",
    r"AKIA[0-9A-Z]{16}",
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    r"(?i)(password|passwd|secret|token)\s*[:=]\s*\S+",
]
sys.exit(1 if any(re.search(pattern, text) for pattern in patterns) else 0)
PY
}

field() {
  local label="$1" value="$2"
  [[ -n "$value" ]] || return 0
  printf -- '- **%s:** %s\n' "$label" "$value"
}

ensure_file() {
  if [[ ! -f "$file" ]]; then
    ( umask 077; header >"$file" )
  fi
}

case "$cmd" in
  help|-h|--help) friction_usage ;;
  init)
    ensure_file
    if (( json )); then
      printf '{"path":%s}\n' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$file")"
    else
      printf 'Friction log: %s\n' "$file"
    fi
    ;;
  path)
    printf '%s\n' "$file"
    ;;
  list)
    [[ -f "$file" ]] || { printf '%s\n' "No friction log at $file"; exit 0; }
    count="$(grep -c '^## ' "$file" || true)"
    if (( json )); then
      printf '{"path":%s,"entries":%d}\n' \
        "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$file")" "$count"
    else
      printf 'Friction log: %s\nEntries: %s\n' "$file" "$count"
    fi
    ;;
  add)
    [[ -n "$title" ]] || die "friction add needs a title. Run 'tools/rook friction --help'."
    [[ -n "$area" ]] || die "friction add needs --area."
    [[ -n "$observed" ]] || die "friction add needs --observed."
    title="$(sanitize "$title")"
    area="$(sanitize "$area")"
    tried="$(sanitize "$tried")"
    expected="$(sanitize "$expected")"
    observed="$(sanitize "$observed")"
    workaround="$(sanitize "$workaround")"
    seam="$(sanitize "$seam")"
    evidence="$(sanitize "$evidence")"
    for pair in "title|$title" "area|$area" "tried|$tried" "expected|$expected" \
                "observed|$observed" "workaround|$workaround" "seam|$seam" "evidence|$evidence"; do
      check_secret "${pair%%|*}" "${pair#*|}"
    done
    ensure_file
    if ! root="$(find_rook_root 2>/dev/null)"; then root=""; fi
    contract="$(source_contract_version "$root" 2>/dev/null || true)"
    environment="devkit $DEVKIT_VERSION"
    if [[ -n "$contract" ]]; then environment+="; source contract $contract"; fi
    timestamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    {
      printf '\n## %s - %s\n\n' "$timestamp" "$title"
      field "Area" "$area"
      field "Tried" "$tried"
      field "Expected" "$expected"
      field "Observed" "$observed"
      field "Workaround" "$workaround"
      field "Generalized seam" "$seam"
      field "Evidence" "$evidence"
      field "Environment" "$environment"
    } >>"$file"
    if (( json )); then
      python3 - "$file" "$title" <<'PY'
import json, sys
print(json.dumps({"path": sys.argv[1], "title": sys.argv[2]}))
PY
    else
      printf 'Recorded friction: %s\n' "$file"
    fi
    ;;
  share)
    [[ -f "$file" ]] || { printf '%s\n' "No friction log at $file"; exit 0; }
    cat <<EOF
Review $file for secrets, account data and personal paths, then attach it to a
platform issue or pull request. Nothing is uploaded automatically.

Suggested summary:
  tools/rook friction list --project $(printf '%q' "$project")
EOF
    ;;
  *) die "Unknown friction command '$cmd'. Run 'tools/rook friction --help'." ;;
esac
