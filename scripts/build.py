"""build.py — Сборка итогового list.json из данных парсера, кэша SQLite и manual.json.

Соответствует разделу 4.4, 5 и 8 спецификации docs/SPEC.md:
- Схема: schema = 1.
- Версионирование: строго монотонно возрастающая версия (по умолчанию increment от текущего list.json).
- Обогащение из кэша SQLite: подтягивание bare ID, title и peer_type.
- Применение ручных исключений и дополнений из manual.json.
- Валидация формата перед сохранением.
"""

from __future__ import annotations

import argparse
import json
import logging
import re
import sys
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

try:
    from scripts.resolve import ResolveCache, normalize_username, to_bare_id
except ModuleNotFoundError:
    from resolve import ResolveCache, normalize_username, to_bare_id

logger = logging.getLogger(__name__)

DEFAULT_PARSED_PATH = Path("parsed_entries.json")
DEFAULT_CACHE_DB_PATH = Path("scripts/cache.db")
DEFAULT_MANUAL_PATH = Path("scripts/manual.json")
DEFAULT_OUTPUT_PATH = Path("list.json")
SCHEMA_VERSION = 1


# ---------------------------------------------------------------------------
# Data Models
# ---------------------------------------------------------------------------


@dataclass
class ListEntry:
    """A single record in list.json entries list."""

    entry_id: str
    origin: str  # "official" | "manual"
    tg_id: int | None
    type: str  # "channel" | "chat" | "user" | "unknown"
    usernames: list[str] = field(default_factory=list)
    invite_hashes: list[str] = field(default_factory=list)
    title: str = ""
    source_url: str = ""
    added_at: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "entry_id": self.entry_id,
            "origin": self.origin,
            "tg_id": self.tg_id,
            "type": self.type,
            "usernames": self.usernames,
            "invite_hashes": self.invite_hashes,
            "title": self.title,
            "source_url": self.source_url,
            "added_at": self.added_at,
        }


@dataclass
class ManualData:
    """Container for manual additions and exclusions from manual.json."""

    additions: list[dict[str, Any]] = field(default_factory=list)
    excluded_usernames: set[str] = field(default_factory=set)
    excluded_tg_ids: set[int] = field(default_factory=set)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def normalize_date(d: str) -> str:
    """Normalize date strings (e.g. DD.MM.YYYY to YYYY-MM-DD)."""
    if not d:
        return ""
    s = d.strip()
    match = re.match(r"^(\d{2})\.(\d{2})\.(\d{4})$", s)
    if match:
        day, month, year = match.groups()
        return f"{year}-{month}-{day}"
    return s


def load_manual_rules(path: Path) -> ManualData:
    """Load additions and exclusions from manual.json.

    Supports both:
    1. Dict with 'additions' and 'exclusions' keys.
    2. List of entries (entries with action='exclude' or exclude=True treated as exclusions,
       others as additions).
    """
    if not path.exists():
        logger.debug("Manual file not found at %s; proceeding without manual rules.", path)
        return ManualData()

    content = path.read_text(encoding="utf-8").strip()
    if not content or content == "[]" or content == "{}":
        return ManualData()

    try:
        raw = json.loads(content)
    except json.JSONDecodeError as e:
        logger.warning("Failed to parse manual.json (%s). Ignoring manual rules.", e)
        return ManualData()

    result = ManualData()

    if isinstance(raw, dict):
        # Exclusions in dict format
        for exc in raw.get("exclusions", []):
            if isinstance(exc, dict):
                if exc.get("username"):
                    result.excluded_usernames.add(normalize_username(str(exc["username"])))
                if exc.get("tg_id") is not None:
                    try:
                        result.excluded_tg_ids.add(to_bare_id(exc["tg_id"]))
                    except (ValueError, TypeError):
                        pass
            elif isinstance(exc, str):
                result.excluded_usernames.add(normalize_username(exc))
            elif isinstance(exc, int):
                result.excluded_tg_ids.add(to_bare_id(exc))

        # Additions in dict format
        for add in raw.get("additions", []):
            if isinstance(add, dict):
                result.additions.append(add)

    elif isinstance(raw, list):
        for item in raw:
            if not isinstance(item, dict):
                continue
            if item.get("action") == "exclude" or item.get("exclude") is True:
                if item.get("username"):
                    result.excluded_usernames.add(normalize_username(str(item["username"])))
                if item.get("tg_id") is not None:
                    try:
                        result.excluded_tg_ids.add(to_bare_id(item["tg_id"]))
                    except (ValueError, TypeError):
                        pass
            else:
                result.additions.append(item)

    return result


def determine_next_version(output_path: Path, explicit_version: int | None = None) -> int:
    """Determine the next monotonically increasing version number.

    If output_path exists and contains a version, returns prev_version + 1.
    If explicit_version is passed, ensures it is >= prev_version.
    """
    prev_version = 0
    if output_path.exists():
        try:
            old_data = json.loads(output_path.read_text(encoding="utf-8"))
            if isinstance(old_data, dict):
                prev_version = int(old_data.get("version", 0))
        except Exception as e:
            logger.warning("Could not read previous version from %s: %s", output_path, e)

    if explicit_version is not None:
        if explicit_version < prev_version:
            raise ValueError(
                f"Explicit version ({explicit_version}) cannot be lower than "
                f"existing version ({prev_version}) according to SPEC."
            )
        return explicit_version

    return max(1, prev_version + 1)


# ---------------------------------------------------------------------------
# Assembly Logic
# ---------------------------------------------------------------------------


def build_list(
    parsed_path: Path,
    cache: ResolveCache,
    manual_data: ManualData,
    version: int,
    schema: int = SCHEMA_VERSION,
) -> dict[str, Any]:
    """Assemble list.json from parsed entries, SQLite cache, and manual overrides."""
    if not parsed_path.exists():
        raise FileNotFoundError(f"Parsed entries file not found: {parsed_path}")

    parsed_content = json.loads(parsed_path.read_text(encoding="utf-8"))
    entries_raw = parsed_content.get("entries", []) if isinstance(parsed_content, dict) else parsed_content

    official_candidates: list[dict[str, Any]] = []

    for item in entries_raw:
        tg_refs = item.get("telegram_refs", [])
        if not tg_refs:
            continue

        raw_date = item.get("date", "")
        added_at = normalize_date(raw_date)
        source_url = item.get("source_url", "")
        item_title = ""

        usernames_set: set[str] = set()
        invite_hashes_set: set[str] = set()

        for ref in tg_refs:
            kind = ref.get("kind")
            val = ref.get("value", "")
            if not val:
                continue

            if kind == "username":
                clean_u = normalize_username(val)
                if clean_u:
                    usernames_set.add(clean_u)
                if not item_title and ref.get("title"):
                    item_title = ref["title"]
            elif kind == "invite_hash":
                invite_hashes_set.add(val.strip())
                if not item_title and ref.get("title"):
                    item_title = ref["title"]

        if not usernames_set and not invite_hashes_set:
            continue

        # If there are usernames, resolve ID and metadata from SQLite cache
        # If multiple usernames exist in this entry, match them with cache
        resolved_tg_ids: dict[int, list[str]] = {}
        unresolved_usernames: list[str] = []

        for u in usernames_set:
            cached = cache.get(u)
            if cached and cached.status == "ok" and cached.tg_id is not None:
                resolved_tg_ids.setdefault(cached.tg_id, []).append(u)
                if not item_title and cached.title:
                    item_title = cached.title
            else:
                unresolved_usernames.append(u)

        if resolved_tg_ids:
            for tg_id, matched_usernames in resolved_tg_ids.items():
                first_cached = cache.get(matched_usernames[0])
                peer_type = (first_cached.peer_type if first_cached else None) or "channel"
                official_candidates.append({
                    "tg_id": tg_id,
                    "type": peer_type,
                    "usernames": sorted(matched_usernames),
                    "invite_hashes": sorted(invite_hashes_set),
                    "title": item_title or (first_cached.title if first_cached else "") or "",
                    "source_url": source_url,
                    "added_at": added_at,
                })
        else:
            # Not resolved yet or unresolved
            official_candidates.append({
                "tg_id": None,
                "type": "channel",
                "usernames": sorted(unresolved_usernames),
                "invite_hashes": sorted(invite_hashes_set),
                "title": item_title,
                "source_url": source_url,
                "added_at": added_at,
            })

    # Apply exclusions from manual_data
    filtered_official: list[dict[str, Any]] = []
    for cand in official_candidates:
        tg_id = cand["tg_id"]
        if tg_id is not None and tg_id in manual_data.excluded_tg_ids:
            logger.info("Excluding candidate by tg_id=%d per manual rule", tg_id)
            continue

        cand_usernames = {normalize_username(u) for u in cand["usernames"]}
        if cand_usernames.intersection(manual_data.excluded_usernames):
            logger.info("Excluding candidate by usernames=%s per manual rule", cand_usernames)
            continue

        filtered_official.append(cand)

    # Deduplicate official entries by tg_id (if present) or by first username
    unique_official: list[dict[str, Any]] = []
    seen_tg_ids: set[int] = set()
    seen_usernames: set[str] = set()

    for cand in filtered_official:
        tg_id = cand["tg_id"]
        if tg_id is not None:
            if tg_id in seen_tg_ids:
                continue
            seen_tg_ids.add(tg_id)
        else:
            primary_u = cand["usernames"][0] if cand["usernames"] else None
            if primary_u:
                if primary_u in seen_usernames:
                    continue
                seen_usernames.add(primary_u)

        unique_official.append(cand)

    # Build final ListEntry objects for official entries
    final_entries: list[ListEntry] = []
    for index, cand in enumerate(unique_official, start=1):
        final_entries.append(
            ListEntry(
                entry_id=f"e-{index:06d}",
                origin="official",
                tg_id=cand["tg_id"],
                type=cand["type"],
                usernames=cand["usernames"],
                invite_hashes=cand["invite_hashes"],
                title=cand["title"],
                source_url=cand["source_url"],
                added_at=cand["added_at"],
            )
        )

    # Process manual additions from manual_data
    for index, add in enumerate(manual_data.additions, start=1):
        add_tg_id = to_bare_id(add["tg_id"]) if add.get("tg_id") is not None else None
        clean_usernames = [normalize_username(u) for u in add.get("usernames", []) if normalize_username(u)]
        final_entries.append(
            ListEntry(
                entry_id=f"m-{index:06d}",
                origin="manual",
                tg_id=add_tg_id,
                type=add.get("type", "channel"),
                usernames=clean_usernames,
                invite_hashes=list(add.get("invite_hashes", [])),
                title=add.get("title", ""),
                source_url=add.get("source_url", ""),
                added_at=normalize_date(add.get("added_at", "")),
            )
        )

    # Determine dates
    all_dates = [e.added_at for e in final_entries if e.added_at]
    source_updated_at = max(all_dates) if all_dates else datetime.now(timezone.utc).strftime("%Y-%m-%d")
    generated_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    output = {
        "schema": schema,
        "version": version,
        "generated_at": generated_at,
        "source_updated_at": source_updated_at,
        "entries": [e.to_dict() for e in final_entries],
    }

    return output


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Build final list.json from parser output, SQLite cache, and manual overrides."
    )
    parser.add_argument(
        "-p",
        "--parsed",
        type=Path,
        default=DEFAULT_PARSED_PATH,
        help="Path to parsed_entries.json (default: %(default)s).",
    )
    parser.add_argument(
        "--db",
        type=Path,
        default=DEFAULT_CACHE_DB_PATH,
        help="Path to SQLite cache database (default: %(default)s).",
    )
    parser.add_argument(
        "-m",
        "--manual",
        type=Path,
        default=DEFAULT_MANUAL_PATH,
        help="Path to manual.json (default: %(default)s).",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PATH,
        help="Path to output list.json (default: %(default)s).",
    )
    parser.add_argument(
        "--version",
        type=int,
        default=None,
        help="Explicit version number (default: auto-increment from existing list.json).",
    )
    parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Enable debug logging.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )

    if not args.parsed.exists():
        logger.error("Parsed entries file not found: %s", args.parsed)
        return 1

    cache = ResolveCache(args.db)
    manual_data = load_manual_rules(args.manual)

    version = determine_next_version(args.output, args.version)
    logger.info("Building list.json (version %d)...", version)

    data = build_list(
        parsed_path=args.parsed,
        cache=cache,
        manual_data=manual_data,
        version=version,
    )

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(data, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    logger.info(
        "Successfully wrote %d entries to %s (version=%d)",
        len(data["entries"]),
        args.output,
        version,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
