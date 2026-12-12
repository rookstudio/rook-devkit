#!/usr/bin/env bash
# tools/rook registry
set -euo pipefail

sub="${1:-help}"
if [[ $# -gt 0 ]]; then shift; fi

usage() {
  cat <<'EOF'
Usage: tools/rook registry <init|add|verify|build> [options]

  init DIR [--name NAME]
      Create DIR/modules and DIR/packages for a child registry.

  add ARCHIVE --registry DIR --display-name NAME --summary TEXT [options]
      Copy a package archive into DIR/packages and write DIR/modules/<id>.json.
      Options: --kind game|extension --group GROUP --tags a,b --license SPDX
               --homepage URL --source URL --depends ID=RANGE (repeatable)
               --optional --default --min-host-api N

  verify DIR [--rl PATH] [--trust-key PEM] [--allow-unsigned]
      Run the launcher's native publication gate over every modules/*.json entry and
      package archive. Unsigned packages are refused unless --allow-unsigned is explicit.

  build DIR --rook-registry ROOT [options]
      Invoke the official canonical builder (rook-registry/scripts/build-registry.py).
      Options: --name NAME --key PRIVATE.pem --package-base-url URL
               --expires-days N --out FILE --rl PATH --trust-key PEM
               --allow-unsigned (local draft only)

The devkit does not reimplement the registry canonical text, signature, or package
checks. Verify uses `rl module registry check`; build runs it before the official
script. Copy the resulting registry.json and packages directory to the same host.
EOF
  exit 0
}

need_arg() { if [[ -z "${1:-}" ]]; then die "Missing $2."; fi; }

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
  archive=""; registry=""; display=""; summary="A Rook module."; kind=""; group=""
  tags=""; license=""; homepage=""; source_url=""; min_api=""; optional=0; default=0
  depends=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --registry) registry="${2:-}"; shift 2 ;;
      --display-name) display="${2:-}"; shift 2 ;;
      --summary) summary="${2:-}"; shift 2 ;;
      --kind) kind="${2:-}"; shift 2 ;;
      --group) group="${2:-}"; shift 2 ;;
      --tags) tags="${2:-}"; shift 2 ;;
      --license) license="${2:-}"; shift 2 ;;
      --homepage) homepage="${2:-}"; shift 2 ;;
      --source) source_url="${2:-}"; shift 2 ;;
      --min-host-api) min_api="${2:-}"; shift 2 ;;
      --depends) depends+=("${2:-}"); shift 2 ;;
      --optional) optional=1; shift ;;
      --default) default=1; shift ;;
      -h|--help) usage ;;
      -*) die "Unknown registry add option '$1'." ;;
      *) archive="$1"; shift ;;
    esac
  done
  need_arg "$archive" "package archive"
  need_arg "$registry" "registry directory"
  need_arg "$display" "--display-name"
  [[ -f "$archive" ]] || die "Archive '$archive' does not exist."
  [[ "$archive" == *.tar.gz || "$archive" == *.tgz ]] || die "Expected a .tar.gz/.tgz module archive."
  mkdir -p "$registry/modules" "$registry/packages"

  # The archive may contain the module directory at its root or one level down.
  meta="$(python3 - "$archive" <<'PY'
import json,sys,tarfile
path=sys.argv[1]
with tarfile.open(path,"r:gz") as tar:
    candidates=[m for m in tar.getmembers()
                if m.isfile() and m.name.endswith("/module.json")
                and m.name.count("/")<=2]
    if not candidates:
        raise SystemExit("archive has no */module.json")
    member=sorted(candidates,key=lambda m:(m.name.count("/"),m.name))[0]
    data=json.load(tar.extractfile(member))
print("\t".join([
    str(data.get("id","")), str(data.get("version","")),
    str(data.get("kind") or "extension"), str(data.get("minHostApi",1)),
]))
PY
)"
  IFS=$'\t' read -r id version manifest_kind manifest_api <<<"$meta"
  [[ -n "$id" && -n "$version" ]] || die "Archive manifest has no id/version."
  [[ -n "$kind" ]] || kind="$manifest_kind"
  case "$kind" in game|extension) ;; *) die "Registry kind must be game or extension." ;; esac
  [[ -n "$min_api" ]] || min_api="$manifest_api"

  base="$(basename "$archive")"
  cp "$archive" "$registry/packages/$base"
  deps_json="$(python3 - "${depends[@]}" <<'PY'
import json,sys
out=[]
for item in sys.argv[1:]:
    if "=" not in item:
        raise SystemExit(f"dependency '{item}' must be ID=RANGE")
    ident, rng = item.split("=",1)
    if not ident or not rng:
        raise SystemExit(f"dependency '{item}' must be ID=RANGE")
    out.append({"id":ident,"range":rng})
print(json.dumps(out,separators=(",",":")))
PY
)"
  tags_json="$(python3 - "$tags" <<'PY'
import json,sys
print(json.dumps([t for t in sys.argv[1].split(",") if t],separators=(",",":")))
PY
)"
  out="$registry/modules/$id.json"
  python3 - "$out" "$id" "$version" "$kind" "$display" "$summary" "packages/$base" \
    "$group" "$min_api" "$optional" "$default" "$tags_json" "$license" "$homepage" \
    "$source_url" "$deps_json" <<'PY'
import json,sys
(out,ident,version,kind,display,summary,url,group,min_api,optional,default,
 tags,license,homepage,source,deps)=sys.argv[1:]
entry={
 "id":ident,"version":version,"kind":kind,"displayName":display,"summary":summary,
 "package":{"url":url},"dependencies":json.loads(deps),
 "optional":optional=="1","default":default=="1",
 "minHostApi":int(min_api),
}
if group: entry["group"]=group
tags_values=json.loads(tags)
if tags_values: entry["tags"]=tags_values
for key,value in (("license",license),("homepage",homepage),("source",source)):
    if value: entry[key]=value
with open(out,"w",encoding="utf-8") as handle:
    json.dump(entry,handle,indent=2,ensure_ascii=False); handle.write("\n")
PY
  ok "Added $id $version to $registry"
  printf '  entry   %s\n' "$out"
  printf '  next    tools/rook registry build %s --rook-registry <checkout> --name "..." [--key ...]\n' "$registry"
}

resolve_verify_rl() {
  local root explicit out
  explicit="${1:-}"
  root="$(find_rook_root "" 2>/dev/null || true)"
  out="$(resolve_rl "$root" "$explicit" 2>/dev/null || true)"
  [[ -n "$out" ]] || die "No contract-3 rl found. Install the launcher release, build a checkout, or pass --rl."
  "$out" module registry check --help >/dev/null 2>&1 ||
    die "$out does not provide 'module registry check'; use a current launcher build."
  printf '%s\n' "$out"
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
  rl="$(resolve_verify_rl "$explicit_rl")"
  args=(--no-color module registry check "$dir")
  if [[ "$allow_unsigned" -eq 1 ]]; then
    args+=(--allow-unsigned)
    [[ -z "$key" ]] || args+=(--trust-key "$key")
  else
    args+=(--trust-key "$key")
  fi
  "$rl" "${args[@]}"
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
  rl="$(resolve_verify_rl "$explicit_rl")"
  check=(--no-color module registry check "$dir")
  if [[ "$allow_unsigned" -eq 1 ]]; then
    check+=(--allow-unsigned)
    [[ -z "$trust_key" ]] || check+=(--trust-key "$trust_key")
  else
    [[ -n "$trust_key" ]] || die "Pass --trust-key PEM or --allow-unsigned for the package gate."
    check+=(--trust-key "$trust_key")
  fi
  "$rl" "${check[@]}" || die "Registry packages failed the publication gate."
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
  verify) cmd_verify "$@" ;;
  build) cmd_build "$@" ;;
  *) die "Unknown registry command '$sub'. Run 'tools/rook registry --help'." ;;
esac
