#!/usr/bin/env bash
# tools/rook install-skills
set -euo pipefail

harness=""; scope="user"; explicit_dir=""; project_dir="$PWD"; force=0; link=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --harness) harness="${2:-}"; shift 2 ;;
    --scope) scope="${2:-}"; shift 2 ;;
    --dir) explicit_dir="${2:-}"; shift 2 ;;
    --project-dir) project_dir="${2:-}"; shift 2 ;;
    --force) force=1; shift ;;
    --link) link=1; shift ;;
    -h|--help)
      cat <<'EOF'
Usage: tools/rook install-skills [options]

  --harness claude|omp|codex|all   Target harness (default: interactive directory)
  --scope user|project             User home or the project directory (default: user)
  --dir DIR                        Install into DIR/skills regardless of harness
  --project-dir DIR                Project root for --scope project (default: cwd)
  --force                          Replace a different skill with the same name
  --link                           Symlink skill directories instead of copying

Examples:
  tools/rook install-skills --harness claude --scope user
  tools/rook install-skills --harness omp --scope user
  tools/rook install-skills --harness codex --scope project --project-dir ~/src/Acme
EOF
      exit 0 ;;
    *) die "Unknown install-skills option '$1'." ;;
  esac
done

[[ -n "$harness" || -n "$explicit_dir" ]] || \
  die "Choose --harness claude|omp|codex|all or --dir DIR."
[[ "$scope" == "user" || "$scope" == "project" ]] || die "--scope must be user or project."
[[ -d "$project_dir" ]] || die "Project directory '$project_dir' does not exist."

validate_skills "$DEVKIT_ROOT" || die "The skill tree is invalid; refusing to install."

dir_digest() {
  python3 - "$1" <<'PY'
import hashlib,os,sys
root=sys.argv[1]
digest=hashlib.sha256()
for base,dirs,files in os.walk(root):
    dirs.sort(); files.sort()
    for name in files:
        path=os.path.join(base,name)
        relative=os.path.relpath(path,root).replace(os.sep,"/")
        digest.update(relative.encode("utf-8")); digest.update(b"\0")
        with open(path,"rb") as handle:
            for chunk in iter(lambda: handle.read(1024*1024), b""):
                digest.update(chunk)
print(digest.hexdigest())
PY
}

# Installed skills reference the devkit clone by absolute path so commands and
# docs still resolve when the skill is loaded outside the clone.
rewrite_installed_paths() {
  local dest="$1" command="$DEVKIT_ROOT/tools/rook" devkit="$DEVKIT_ROOT"
  if is_windows_shell; then
    command="$(to_native_path "$DEVKIT_ROOT/tools/rook.ps1" | tr '\\' '/')"
    devkit="$(to_native_path "$DEVKIT_ROOT" | tr '\\' '/')"
  fi
  python3 - "$dest" "$devkit" "$command" <<'PY'
import os,re,sys
root,devkit,command=sys.argv[1:]
docs=re.compile(r"(?<![/A-Za-z0-9_.-])docs/([A-Z][A-Z-]*\.md)")
templates=re.compile(r"(?<![/A-Za-z0-9_.-])templates/([a-z][a-z-]*\.md)")
for base,_,files in os.walk(root):
    for name in files:
        if not name.endswith(".md"):
            continue
        path=os.path.join(base,name)
        text=open(path,encoding="utf-8").read()
        text=text.replace("./tools/rook",command)
        text=text.replace(" tools/rook"," "+command)
        text=text.replace("./tests/check.sh",devkit+"/tests/check.sh")
        text=docs.sub(lambda match: devkit+r"/docs/"+match.group(1),text)
        text=templates.sub(lambda match: devkit+r"/templates/"+match.group(1),text)
        open(path,"w",encoding="utf-8").write(text)
PY
}

install_one() {
  local target_root="$1" source="$2" name
  name="$(basename "$source")"
  local dest="$target_root/$name"
  local digest
  digest="$(dir_digest "$source")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if (( link )) && [[ -L "$dest" ]] \
      && [[ "$(cd "$dest" && pwd -P)" == "$(cd "$source" && pwd -P)" ]]; then
      return 0
    fi
    if [[ -f "$dest/.rook-devkit-hash" && "$(cat "$dest/.rook-devkit-hash")" == "$digest" ]]; then
      return 0
    fi
    if (( force )); then
      rm -rf "$dest"
    else
      die "Skill '$name' already exists with different content at $dest. Use --force to replace it."
    fi
  fi
  if (( link )); then
    if ! ln -s "$source" "$dest"; then
      die "Could not create a symlink at $dest. On Windows enable Developer Mode or use --force without --link to copy."
    fi
    return 0
  fi
  cp -R "$source" "$dest"
  rewrite_installed_paths "$dest"
  printf '%s\n' "$digest" >"$dest/.rook-devkit-hash"
}

install_tree() {
  local target_root="$1"
  mkdir -p "$target_root"
  local count=0 dir
  for dir in "$DEVKIT_ROOT"/skills/*/; do
    [[ -d "$dir" ]] || continue
    install_one "$target_root" "$dir"
    count=$((count+1))
  done
  printf '%s\n' "rook-devkit $DEVKIT_VERSION installed $count skills into $target_root" >"$target_root/.rook-devkit"
  ok "Installed $count skills into $target_root"
}

write_codex_agents() {
  local file="$1" skills_dir="$2" command="$DEVKIT_ROOT/tools/rook" display_skills="$2"
  if is_windows_shell; then
    command="$(to_native_path "$DEVKIT_ROOT/tools/rook.ps1" | tr '\\' '/')"
    display_skills="$(to_native_path "$skills_dir" | tr '\\' '/')"
  fi
  local begin="<!-- rook-devkit:begin -->"
  local end="<!-- rook-devkit:end -->"
  local block
  block="$(cat <<EOF
$begin
## Rook development

This repository uses Rook. Before changing a module, game integration or platform code:

1. Read the Rook skills installed at \`$display_skills\`.
2. Start with \`rook-orientation/SKILL.md\`, then \`rook-module-design/SKILL.md\`.
3. Run \`$command doctor\` before building. Module work uses the installed launcher
   release; a source checkout is only for platform contributors.
4. Reuse an existing platform seam before adding a mechanism. Record a missing/awkward seam in
   \`ROOK-FRICTION.md\` with \`$command friction add\`; the file is local, never uploaded.
5. Verify with the module's tests and \`$command verify\`; never claim a live path from a unit test.

The skills are generated by Rook Devkit $DEVKIT_VERSION. Do not edit them in place; edit the devkit.
$end
EOF
)"
  touch "$file"
  if grep -qF "$begin" "$file"; then
    python3 - "$file" "$begin" "$end" <<'PY'
import sys
path,begin,end=sys.argv[1],sys.argv[2],sys.argv[3]
text=open(path,encoding="utf-8").read()
start=text.index(begin); stop=text.index(end)+len(end)
text=text[:start]+text[stop:]
open(path,"w",encoding="utf-8").write(text)
PY
  fi
  printf '\n%s\n' "$block" >>"$file"
  ok "Wrote the Rook block into $file"
}

resolve_targets() {
  local h="$1" home=""
  if [[ "$scope" == "user" ]]; then home="$(home_dir)" || die "HOME is not set; use --dir DIR or --scope project."; fi
  case "$h" in
    claude)
      if [[ "$scope" == "user" ]]; then printf '%s\n' "$home/.claude/skills";
      else printf '%s\n' "$project_dir/.claude/skills"; fi ;;
    omp)
      if [[ "$scope" == "user" ]]; then printf '%s\n' "$home/.omp/agent/skills";
      else printf '%s\n' "$project_dir/.omp/skills"; fi ;;
    codex)
      if [[ "$scope" == "user" ]]; then printf '%s\n' "$home/.rook-devkit/skills";
      else printf '%s\n' "$project_dir/.rook-devkit/skills"; fi ;;
    *) die "Unknown harness '$h'." ;;
  esac
}

if [[ -n "$explicit_dir" ]]; then
  install_tree "$explicit_dir"
  exit 0
fi

targets=()
case "$harness" in
  all) targets=(claude omp codex) ;;
  claude|omp|codex) targets=("$harness") ;;
  *) die "--harness must be claude, omp, codex or all." ;;
esac

for h in "${targets[@]}"; do
  target="$(resolve_targets "$h")"
  install_tree "$target"
  if [[ "$h" == "codex" ]]; then
    if [[ "$scope" == "user" ]]; then write_codex_agents "$(home_dir)/.codex/AGENTS.md" "$target";
    else write_codex_agents "$project_dir/AGENTS.md" "$target"; fi
  fi
done
