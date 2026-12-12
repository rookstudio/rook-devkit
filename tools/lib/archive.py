#!/usr/bin/env python3
"""Deterministic module archives with safe extraction.

The devkit uses this instead of GNU tar and sha256sum so the same commands run
under Linux, macOS and Git Bash on Windows.

Usage:
  python3 tools/lib/archive.py create ARCHIVE SOURCE_DIR MODULE_DIR
  python3 tools/lib/archive.py extract ARCHIVE DEST
  python3 tools/lib/archive.py sha256 FILE
"""

from __future__ import annotations

import gzip
import hashlib
import os
import sys
import tarfile
import zipfile
from pathlib import Path


def fail(message: str) -> "NoReturn":
    print(f"archive: {message}", file=sys.stderr)
    raise SystemExit(1)


def safe_name(name: str) -> bool:
    path = name.replace("\\", "/")
    if not path or path.startswith("/") or path.startswith("../"):
        return False
    parts = [part for part in path.split("/") if part]
    return bool(parts) and all(part not in (".", "..") for part in parts)


def create(archive: Path, source: Path, module_dir: str) -> None:
    root = source / module_dir
    if not root.is_dir():
        fail(f"module directory does not exist: {root}")
    members = [root]
    members.extend(sorted(root.rglob("*"), key=lambda item: item.relative_to(root).as_posix()))
    archive.parent.mkdir(parents=True, exist_ok=True)
    with archive.open("wb") as raw:
        with gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode="w", format=tarfile.GNU_FORMAT) as tar:
                for path in members:
                    if path.is_symlink():
                        fail(f"module tree contains a symlink: {path}")
                    relative = path.relative_to(root).as_posix()
                    name = module_dir if relative == "." else f"{module_dir}/{relative}"
                    info = tar.gettarinfo(str(path), arcname=name)
                    info.mtime = 0
                    info.uid = 0
                    info.gid = 0
                    info.uname = ""
                    info.gname = ""
                    info.mode = 0o755 if info.isdir() else 0o644
                    info.pax_headers = {}
                    if info.isfile():
                        with path.open("rb") as handle:
                            tar.addfile(info, handle)
                    else:
                        tar.addfile(info)


def extract(archive: Path, destination: Path) -> None:
    destination.mkdir(parents=True, exist_ok=True)
    root = destination.resolve()
    if archive.suffix.lower() == ".zip":
        with zipfile.ZipFile(archive) as bundle:
            for info in bundle.infolist():
                mode = (info.external_attr >> 16) & 0o170000
                if mode == 0o120000:
                    fail(f"archive contains a symlink: {info.filename}")
                target = (destination / info.filename).resolve()
                if not str(target).startswith(str(root) + os.sep) and target != root:
                    fail(f"unsafe archive path: {info.filename}")
                if info.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with bundle.open(info) as source, target.open("wb") as output:
                        output.write(source.read())
        return

    with tarfile.open(archive, "r:*") as bundle:
        for member in bundle.getmembers():
            target = (destination / member.name).resolve()
            if not str(target).startswith(str(root) + os.sep) and target != root:
                fail(f"unsafe archive path: {member.name}")
            if member.issym() or member.islnk() or member.isdev():
                fail(f"archive contains a link or device: {member.name}")
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
            elif member.isfile():
                target.parent.mkdir(parents=True, exist_ok=True)
                source = bundle.extractfile(member)
                if source is None:
                    fail(f"unreadable archive member: {member.name}")
                with source, target.open("wb") as output:
                    output.write(source.read())


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main(argv: list[str]) -> int:
    if len(argv) < 2 or argv[1] in {"-h", "--help"}:
        print(__doc__.strip())
        return 0
    command = argv[1]
    if command == "create" and len(argv) == 5:
        create(Path(argv[2]), Path(argv[3]), argv[4])
        return 0
    if command == "extract" and len(argv) == 4:
        extract(Path(argv[2]), Path(argv[3]))
        return 0
    if command == "sha256" and len(argv) == 3:
        print(sha256(Path(argv[2])))
        return 0
    fail("unknown command or wrong argument count; run with --help")


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
