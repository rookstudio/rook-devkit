#!/usr/bin/env python3
"""Static policy for an external Rook module source tree.

Native `rl` checks read the manifest, assembly and package. This policy catches the
agent-slop cases that are visible only in the source tree: a bundled distribution,
a module that reimplements a host seam, committed machine paths or secrets, and a
missing conformance test. Hard failures must block a publish; warnings are named so
an agent can fix them deliberately.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

SAFE_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$")
SEMVER = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$")
ABSOLUTE_HOME = re.compile(r"(/home/[A-Za-z0-9._-]+/|/Users/[A-Za-z0-9._-]+/|[A-Za-z]:\\\\Users\\\\)")
SECRET = re.compile(
    r"(?i)\b(api[_-]?key|client[_-]?secret|private[_-]?key|access[_-]?token|password)\b"
    r"\s*[:=]\s*[\"'][^\"']{12,}[\"']"
)
FORBIDDEN_REFERENCES = (
    "Re.Cli",
    "Re.Host",
    "Re.Modules",
    "Re.Application",
    "Re.Product",
    "Re.Platform.Local",
    "Re.Kernel",
)
SKIP_DIRS = {"bin", "obj", ".git", "artifacts", "node_modules", ".vs"}


def read_json(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise SystemExit(f"HARD manifest: {error}") from error
    if not isinstance(value, dict):
        raise SystemExit("HARD manifest: module.json must be an object")
    return value


def text_files(root: Path):
    for path in sorted(root.rglob("*")):
        if not path.is_file() or any(part in SKIP_DIRS for part in path.parts):
            continue
        if path.suffix.lower() in {".dll", ".pdb", ".png", ".jpg", ".jpeg", ".ico", ".zip", ".gz"}:
            continue
        if path.stat().st_size > 512 * 1024:
            continue
        try:
            yield path, path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue


def main() -> int:
    if len(sys.argv) < 2:
        raise SystemExit("usage: audit_policy.py [--publish] <module-dir>")
    publish = "--publish" in sys.argv[1:]
    args = [value for value in sys.argv[1:] if value != "--publish"]
    root = Path(args[0]).resolve()
    hard: list[str] = []
    warn: list[str] = []

    manifest_path = root / "module.json"
    if not manifest_path.is_file():
        raise SystemExit("HARD manifest: module.json is missing")
    manifest = read_json(manifest_path)

    if manifest.get("schemaVersion") != 3:
        hard.append("manifest: schemaVersion must be 3 for a new external module")
    if not SAFE_ID.fullmatch(str(manifest.get("id", ""))):
        hard.append("manifest: id is not a safe module id")
    if not SEMVER.fullmatch(str(manifest.get("version", ""))):
        hard.append("manifest: version is not semantic")
    if manifest.get("kind") not in ("game", "extension"):
        hard.append("manifest: kind must be game or extension")
    if manifest.get("distribution") != "registry":
        hard.append("manifest: distribution must be 'registry' for an external module")
    for field in ("assembly", "entry"):
        if not isinstance(manifest.get(field), str) or not manifest[field].strip():
            hard.append(f"manifest: {field} is required")
    minimum = manifest.get("minHostApi")
    if not isinstance(minimum, int) or isinstance(minimum, bool) or minimum < 1:
        hard.append("manifest: minHostApi must be a positive integer")
    if manifest.get("kind") == "game":
        games = (manifest.get("contributes") or {}).get("games")
        if not isinstance(games, list) or not games:
            hard.append("manifest: a game must declare contributes.games")
    if manifest.get("kind") == "extension":
        games = (manifest.get("contributes") or {}).get("games")
        if games:
            hard.append("manifest: an extension must not declare contributes.games")
    if not manifest.get("signature"):
        warn.append("manifest: unsigned source; rl module pack --key is required for a registry release")

    tests = sorted((root / "tests").rglob("*.csproj")) if (root / "tests").is_dir() else []
    if not tests:
        hard.append("tests: no tests/*.csproj; conformance is not optional")
    else:
        test_source = "\n".join(
            content for path, content in text_files(root / "tests") if path.suffix == ".cs"
        )
        if "ModuleConformance" not in test_source:
            hard.append("tests: no ModuleConformance.Inspect call")
        if "ModuleTestHost" not in test_source:
            warn.append("tests: no host journey (ModuleTestHost)")

    if not (root / "README.md").is_file():
        hard.append("docs: README.md is missing")
    if not (root / "LICENSE").is_file():
        warn.append("docs: LICENSE is missing")
    if not (root / "ROOK-FRICTION.md").is_file():
        warn.append("docs: ROOK-FRICTION.md is missing; record a missing seam instead of copying one")
    if not (root / "AGENTS.md").is_file():
        warn.append("docs: AGENTS.md is missing; agents lose the module contract")

    for path in root.rglob("*.csproj"):
        if any(part in SKIP_DIRS for part in path.parts):
            continue
        content = path.read_text(encoding="utf-8", errors="replace")
        for name in FORBIDDEN_REFERENCES:
            if re.search(rf"(ProjectReference|PackageReference)[^>]*Include=\"[^\"]*{re.escape(name)}", content):
                hard.append(f"project: {path.relative_to(root)} references host assembly {name}")
            if re.search(rf"Include=\"[^\"]*{re.escape(name)}\.csproj\"", content):
                hard.append(f"project: {path.relative_to(root)} references host project {name}")

    for path, content in text_files(root):
        relative = path.relative_to(root)
        if ABSOLUTE_HOME.search(content):
            if path.name == "nuget.config":
                warn.append(f"path: {relative} points at a local SDK feed; replace it before a public source release")
            elif path.suffix == ".csproj" and not publish:
                warn.append(f"path: {relative} uses a source-local project reference; publish with --sdk-feed")
            else:
                hard.append(f"path: {relative} contains an absolute user path")
        if SECRET.search(content):
            hard.append(f"secret: {relative} looks like a committed credential")
        if path.suffix == ".cs" and re.search(r"\bProcess\.Start\b", content):
            warn.append(f"seam: {relative} starts a process directly; use the host process seam")

    for problem in hard:
        print(f"HARD {problem}")
    for problem in warn:
        print(f"WARN {problem}")
    print(f"policy: {len(hard)} hard, {len(warn)} warning(s)")
    return 1 if hard else 0


if __name__ == "__main__":
    raise SystemExit(main())
