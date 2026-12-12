#!/usr/bin/env python3
"""Validate a Rook module.json against the contract-3 host rules.

This is the devkit's preflight, not a second loader. It mirrors the checks in
rook/src/Re.Modules/ModuleManifest.cs so a module author sees the same refusal
before a build or a launcher run. The host remains authoritative.

Usage: python3 tools/lib/manifest_check.py module.json [--json]
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any

HOST_API = 3
SCHEMA_MIN = 1
SCHEMA_MAX = 3
SIGNATURE_VERSIONS = {1, 2, 3}
ALLOWED_TOP = {
    "id", "assembly", "entry", "after", "afteroptional", "schemaversion", "kind",
    "distribution", "execution", "version", "minhostapi", "contractversion",
    "permissions", "settings", "capabilities", "contributes", "sha256",
    "signature", "signaturealgorithm", "signatureversion", "files",
}
ALLOWED_GAME = {"id", "name", "storeids", "executable", "roots", "tools"}
ALLOWED_FILE = {"path", "sha256"}
HEX64 = re.compile(r"^[0-9a-fA-F]{64}$")
CAPABILITY = re.compile(r"^[a-z][a-z0-9.-]{0,47}:[a-z][a-z0-9.-]{0,46}$")


class DuplicateField(ValueError):
    pass


def _pairs(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    seen: set[str] = set()
    for key, value in pairs:
        folded = key.casefold()
        if folded in seen:
            raise DuplicateField(f"duplicate field '{key}'")
        seen.add(folded)
        result[key] = value
    return result


def get(obj: dict[str, Any], name: str, default: Any = None) -> Any:
    for key, value in obj.items():
        if key.casefold() == name.casefold():
            return value
    return default


def has(obj: dict[str, Any], name: str) -> bool:
    return any(key.casefold() == name.casefold() for key in obj)


def control(value: str) -> bool:
    return any(ord(ch) < 32 or ord(ch) == 127 for ch in value)


def token(value: Any, maximum: int = 96) -> bool:
    if not isinstance(value, str) or not 1 <= len(value) <= maximum:
        return False
    if not value[0].isascii() or not value[0].isalnum():
        return False
    return all(ch.isascii() and (ch.isalnum() or ch in "-_.:") for ch in value)


def store_token(value: Any) -> bool:
    return (
        isinstance(value, str)
        and 1 <= len(value) <= 32
        and value[0].isascii()
        and value[0].isalnum()
        and all(ch.isascii() and (ch.isalnum() or ch in "-_.") for ch in value)
    )


def relative_path(value: Any) -> bool:
    if not isinstance(value, str) or not value or control(value):
        return False
    path = value.replace("\\", "/")
    if path.startswith("/") or re.match(r"^[A-Za-z]:/", path):
        return False
    parts = [part for part in path.split("/") if part]
    return bool(parts) and all(part not in (".", "..") for part in parts)


def check_list(
    obj: dict[str, Any], name: str, errors: list[str], *,
    maximum: int = 64, item_max: int = 128, token_items: bool = False,
    delimiter: bool = True, seen: set[str] | None = None,
) -> list[str]:
    value = get(obj, name)
    if value is None:
        return []
    if not isinstance(value, list):
        errors.append(f"{name} must be an array")
        return []
    if len(value) > maximum:
        errors.append(f"{name} declares more than {maximum} entries")
    local_seen = seen if seen is not None else set()
    result: list[str] = []
    for item in value:
        if token_items:
            if not token(item, 96):
                errors.append(f"{name} has invalid id {item!r}")
                continue
        elif not isinstance(item, str) or not item or len(item) > item_max or control(item):
            errors.append(f"{name} has an invalid entry")
            continue
        if delimiter and any(ch in item for ch in ",=\t"):
            errors.append(f"{name} entry {item!r} contains a canonical delimiter")
        if item in local_seen:
            errors.append(f"{name} declares {item!r} twice")
        local_seen.add(item)
        result.append(item)
    return result


def validate(data: dict[str, Any], path: Path) -> dict[str, Any]:
    errors: list[str] = []
    warnings: list[str] = []
    fields: dict[str, Any] = {}

    if not isinstance(data, dict):
        return {
            "path": str(path), "valid": False,
            "errors": ["module.json must contain a JSON object"],
            "signed": False, "warnings": [], "fields": {},
        }

    unknown = sorted(key for key in data if key.casefold() not in ALLOWED_TOP)
    if unknown:
        errors.append("unknown fields: " + ", ".join(unknown))

    module_id = get(data, "id")
    assembly = get(data, "assembly")
    entry = get(data, "entry")
    for name, value, maximum in (
        ("id", module_id, 64), ("assembly", assembly, 260), ("entry", entry, 260),
    ):
        if not isinstance(value, str) or not value:
            errors.append(f"missing or non-string {name}")
            continue
        if len(value) > maximum or control(value):
            errors.append(f"{name} is invalid")
        if name == "id" and not token(value):
            errors.append("id must be a 1-64 character token")
        if name == "assembly" and not relative_path(value):
            errors.append("assembly must be a relative file path without '..'")
    if isinstance(entry, str) and entry and not rel_entry(entry):
        errors.append("entry must be a non-empty type name without control characters")

    version = get(data, "version")
    if version is None:
        warnings.append("version is missing; the host defaults to 1.0.0, but packaging needs one")
    elif not isinstance(version, str) or not version or len(version) > 64 or control(version):
        errors.append("version must be a 1-64 character string")

    schema = get(data, "schemaVersion", 1)
    if isinstance(schema, bool) or not isinstance(schema, int) or not SCHEMA_MIN <= schema <= SCHEMA_MAX:
        errors.append(f"schemaVersion must be an integer {SCHEMA_MIN}..{SCHEMA_MAX}")
        schema = 1
    elif schema < 3:
        warnings.append(f"schemaVersion {schema} is legacy; current game modules use schema 3")

    min_api = get(data, "minHostApi", 1)
    if isinstance(min_api, bool) or not isinstance(min_api, int) or min_api < 1:
        errors.append("minHostApi must be an integer >= 1")
        min_api = 1
    elif min_api > HOST_API:
        errors.append(f"minHostApi {min_api} requires a newer host; this line provides {HOST_API}")
    elif min_api < HOST_API:
        warnings.append(f"minHostApi {min_api} targets an older host; the supported source line is {HOST_API}")

    contract = get(data, "contractVersion")
    if contract is not None:
        if isinstance(contract, bool) or not isinstance(contract, int) or contract < 1:
            errors.append("contractVersion must be an integer >= 1")
        elif contract != HOST_API:
            warnings.append(f"contractVersion {contract} is descriptive only; the source line is {HOST_API}")

    kind = get(data, "kind")
    if kind is not None and (not isinstance(kind, str) or kind.casefold() not in {"game", "extension"}):
        errors.append(f"kind {kind!r} is not game or extension")

    distribution = get(data, "distribution")
    if distribution is not None and (
        not isinstance(distribution, str)
        or distribution.casefold() not in {"bundled", "registry"}
    ):
        errors.append("distribution must be bundled or registry")

    execution = get(data, "execution")
    if execution is not None and (
        not isinstance(execution, str)
        or execution.casefold() not in {"in-process", "isolated"}
    ):
        errors.append("execution must be in-process or isolated")

    after = check_list(data, "after", errors, token_items=True)
    after_optional = check_list(data, "afterOptional", errors, token_items=True)
    for label, values in (("after", after), ("afterOptional", after_optional)):
        if isinstance(module_id, str) and module_id in values:
            errors.append(f"{label} cannot contain the module's own id")
    _ = after_optional

    check_list(data, "permissions", errors)
    check_list(data, "settings", errors)

    capabilities = check_list(data, "capabilities", errors, maximum=32, item_max=96)
    for capability in capabilities:
        domain, _, name = capability.partition(":") if isinstance(capability, str) else ("", "", "")
        if (
            not CAPABILITY.fullmatch(capability)
            or "--" in capability
            or ".." in capability
            or domain.endswith(("-", "."))
            or name.endswith(("-", "."))
        ):
            errors.append(
                f"capability {capability!r} must be a lowercase domain:name token "
                "of at most 96 characters"
            )

    contributes = get(data, "contributes")
    games: list[dict[str, Any]] = []
    if contributes is not None:
        if not isinstance(contributes, dict):
            errors.append("contributes must be an object")
        else:
            unknown = sorted(key for key in contributes if key.casefold() != "games")
            if unknown:
                errors.append("contributes has unknown fields: " + ", ".join(unknown))
            games_value = get(contributes, "games")
            if games_value is not None and not isinstance(games_value, list):
                errors.append("contributes.games must be an array")
            elif isinstance(games_value, list):
                if len(games_value) > 32:
                    errors.append("contributes.games declares more than 32 entries")
                seen_games: set[str] = set()
                for game in games_value:
                    if not isinstance(game, dict):
                        errors.append("contributes.games entries must be objects")
                        continue
                    unknown = sorted(key for key in game if key.casefold() not in ALLOWED_GAME)
                    if unknown:
                        errors.append(
                            "contributes.games entry has unknown fields: " + ", ".join(unknown)
                        )
                    game_id = get(game, "id")
                    if not isinstance(game_id, str) or not game_id.startswith("eco:") or not token(game_id):
                        errors.append(f"contributed game id {game_id!r} must be an eco: token")
                    elif game_id in seen_games:
                        errors.append(f"contributed game id {game_id!r} is declared twice")
                    else:
                        seen_games.add(game_id)
                    name = get(game, "name")
                    if not isinstance(name, str) or not name or len(name) > 120 or control(name):
                        errors.append(f"contributed game {game_id!r} needs a name of at most 120 characters")
                    store_ids = get(game, "storeIds")
                    if store_ids is not None:
                        if not isinstance(store_ids, dict):
                            errors.append(f"contributed game {game_id!r} storeIds must be an object")
                        else:
                            if len(store_ids) > 16:
                                errors.append(f"contributed game {game_id!r} declares more than 16 store ids")
                            for store, value in store_ids.items():
                                if not store_token(store) or not isinstance(value, str) or not value or len(value) > 128 or control(value) or any(ch in value for ch in ",=\t"):
                                    errors.append(f"contributed game {game_id!r} has an invalid store id entry")
                    executable = get(game, "executable")
                    if executable is not None and (
                        not isinstance(executable, str) or len(executable) > 512 or control(executable)
                    ):
                        errors.append(f"contributed game {game_id!r} has an invalid executable")
                    check_list(game, "roots", errors, maximum=32, item_max=512)
                    check_list(game, "tools", errors, maximum=32, item_max=512)
                    games.append(game)
    if isinstance(kind, str) and kind.casefold() == "game" and schema >= 3 and not games:
        errors.append("schema-3 game modules need a non-empty contributes.games")

    if contributes is not None and schema < 3:
        errors.append("contributes requires schemaVersion 3")

    signature_version = get(data, "signatureVersion", 1)
    if isinstance(signature_version, bool) or not isinstance(signature_version, int) or signature_version not in SIGNATURE_VERSIONS:
        errors.append("signatureVersion must be 1, 2 or 3")
        signature_version = 1

    signature = get(data, "signature")
    if signature is not None and not isinstance(signature, str):
        errors.append("signature must be a string")
    if contributes is not None and isinstance(signature, str) and signature.strip() and signature_version < 3:
        errors.append("contributes requires signatureVersion 3 when the manifest is signed")

    files = get(data, "files")
    if signature_version == 1:
        if files is not None:
            errors.append("signatureVersion 1 must not declare files[]")
    else:
        if not isinstance(files, list) or not files:
            errors.append(f"signatureVersion {signature_version} needs a non-empty files[]")
        else:
            seen_paths: set[str] = set()
            for item in files:
                if not isinstance(item, dict):
                    errors.append("files[] entries must be objects")
                    continue
                unknown = sorted(key for key in item if key.casefold() not in ALLOWED_FILE)
                if unknown:
                    errors.append("files[] entry has unknown fields: " + ", ".join(unknown))
                file_path = get(item, "path")
                if not relative_path(file_path):
                    errors.append(f"files[] path {file_path!r} is not a safe relative path")
                elif file_path in seen_paths:
                    errors.append(f"files[] path {file_path!r} is declared twice")
                else:
                    seen_paths.add(file_path)
                digest = get(item, "sha256")
                if not isinstance(digest, str) or not HEX64.fullmatch(digest):
                    errors.append(f"files[] entry {file_path!r} needs a 64-hex sha256")
            if isinstance(assembly, str) and assembly not in seen_paths:
                errors.append("files[] must include the entry assembly")

    top_digest = get(data, "sha256")
    if top_digest is not None and (not isinstance(top_digest, str) or not HEX64.fullmatch(top_digest)):
        errors.append("sha256 must be 64 hex characters")

    algorithm = get(data, "signatureAlgorithm")
    if algorithm is not None and not isinstance(algorithm, str):
        errors.append("signatureAlgorithm must be a string")

    fields.update({
        "id": module_id if isinstance(module_id, str) else None,
        "version": version if isinstance(version, str) else None,
        "kind": kind if isinstance(kind, str) else None,
        "schemaVersion": schema,
        "minHostApi": min_api,
        "assembly": assembly if isinstance(assembly, str) else None,
        "entry": entry if isinstance(entry, str) else None,
    })
    return {
        "path": str(path),
        "valid": not errors,
        "signed": isinstance(signature, str) and bool(signature.strip()),
        "errors": errors,
        "warnings": warnings,
        "fields": fields,
    }


def rel_entry(value: str) -> bool:
    return bool(value) and len(value) <= 260 and not control(value)


def main(argv: list[str]) -> int:
    args = [arg for arg in argv[1:] if arg != "--json"]
    if not args or args[0] in {"-h", "--help"}:
        print(__doc__.strip())
        return 0
    path = Path(args[0])
    try:
        data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_pairs)
    except DuplicateField as exc:
        result = {
            "path": str(path), "valid": False, "errors": [str(exc)],
            "signed": False, "warnings": [], "fields": {},
        }
    except Exception as exc:
        result = {
            "path": str(path), "valid": False,
            "errors": [f"manifest JSON: {exc}"], "signed": False, "warnings": [], "fields": {},
        }
    else:
        result = validate(data, path)
    json.dump(result, sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
