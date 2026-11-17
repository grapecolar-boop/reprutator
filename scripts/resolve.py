"""resolve.py — Резолв username / ссылок Telegram в числовые ID.

Использует Telethon для запросов к Telegram и локальную базу SQLite
только в качестве кэша (username -> tg_id, peer_type, title, status, resolved_at),
чтобы не опрашивать Telegram повторно.

Особенности:
- Сохраняет числовой bare ID (положительное целое число, без префикса -100).
- Длинные настраиваемые паузы между запросами для защиты от блокировок.
- Автоматический перехват и ожидание при FloodWaitError.
- Пропуск уже закэшированных ресурсов без сетевых запросов и пауз.
- Поддержка входа из JSON (вывод parser.py), TXT или аргументов CLI.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import os
import random
import re
import sqlite3
import sys
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Awaitable, Callable, Iterable, Sequence

from dotenv import load_dotenv
from telethon import TelegramClient
from telethon.errors import (
    ChannelInvalidError,
    ChannelPrivateError,
    FloodWaitError,
    UsernameInvalidError,
    UsernameNotOccupiedError,
)
from telethon.tl import types

logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# Default Constants
# ---------------------------------------------------------------------------

DEFAULT_DB_PATH = Path("scripts/cache.db")
DEFAULT_SESSION_NAME = "bot"
DEFAULT_DELAY_RANGE: tuple[float, float] = (5.0, 10.0)
MAX_FLOOD_RETRIES = 3


# ---------------------------------------------------------------------------
# Helpers: Normalization and Bare ID
# ---------------------------------------------------------------------------


def normalize_username(raw: str) -> str:
    """Normalize a Telegram username, link or handle to a clean lowercase username.

    Examples:
        '@my_channel' -> 'my_channel'
        'https://t.me/my_channel?start=1' -> 'my_channel'
        't.me/joinchat/xyz' -> '' (not a public username)
    """
    if not raw:
        return ""
    s = raw.strip()

    # Remove URL schema and domain if present
    s = re.sub(
        r"^(?:https?://)?(?:www\.)?(?:t\.me|telegram\.me)/",
        "",
        s,
        flags=re.IGNORECASE,
    )
    # Remove query parameters and anchors
    s = s.split("?")[0].split("#")[0].strip("/")

    # If it is an invite link (starts with + or joinchat), it's not a plain username
    if s.startswith("+") or s.lower().startswith("joinchat/"):
        return ""

    # Remove leading @
    if s.startswith("@"):
        s = s[1:]

    return s.strip().lower()


def to_bare_id(raw_id: int | str) -> int:
    """Convert a Telegram ID into a bare positive integer ID (without -100 prefix).

    TDLib and Bot API prepend -100 to supergroups and channels (e.g. -1001234567890),
    and - to basic groups. This extracts the bare ID 1234567890.
    """
    s = str(raw_id).strip()
    if s.startswith("-100"):
        s = s[4:]
    elif s.startswith("-"):
        s = s[1:]
    return int(s)


# ---------------------------------------------------------------------------
# Data Models
# ---------------------------------------------------------------------------


@dataclass
class ResolveRecord:
    """Cached resolution record for a single username."""

    username: str
    tg_id: int | None
    peer_type: str | None  # "channel", "chat", "user", or None
    title: str | None
    status: str  # "ok", "not_found", "restricted", "error"
    error_message: str | None
    resolved_at: str  # ISO-8601 UTC timestamp


# ---------------------------------------------------------------------------
# SQLite Cache
# ---------------------------------------------------------------------------


class ResolveCache:
    """SQLite-backed cache for username -> Telegram ID resolutions."""

    def __init__(self, db_path: str | Path = DEFAULT_DB_PATH) -> None:
        self.db_path = Path(db_path)
        if self.db_path != Path(":memory:"):
            self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_db()

    def _get_connection(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        with self._get_connection() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS resolutions (
                    username TEXT PRIMARY KEY,
                    tg_id INTEGER,
                    peer_type TEXT,
                    title TEXT,
                    status TEXT NOT NULL,
                    error_message TEXT,
                    resolved_at TEXT NOT NULL
                );
                """
            )
            conn.execute(
                """
                CREATE INDEX IF NOT EXISTS idx_resolutions_status
                ON resolutions(status);
                """
            )
            conn.execute(
                """
                CREATE INDEX IF NOT EXISTS idx_resolutions_tg_id
                ON resolutions(tg_id);
                """
            )

    def get(self, username: str) -> ResolveRecord | None:
        """Fetch resolution record from cache if it exists."""
        clean_username = normalize_username(username)
        if not clean_username:
            return None

        with self._get_connection() as conn:
            cursor = conn.execute(
                """
                SELECT username, tg_id, peer_type, title, status, error_message, resolved_at
                FROM resolutions
                WHERE username = ?;
                """,
                (clean_username,),
            )
            row = cursor.fetchone()
            if row is None:
                return None
            return ResolveRecord(
                username=row["username"],
                tg_id=row["tg_id"],
                peer_type=row["peer_type"],
                title=row["title"],
                status=row["status"],
                error_message=row["error_message"],
                resolved_at=row["resolved_at"],
            )

    def save(self, record: ResolveRecord) -> None:
        """Insert or replace a resolution record in the cache."""
        clean_username = normalize_username(record.username)
        if not clean_username:
            return

        with self._get_connection() as conn:
            conn.execute(
                """
                INSERT OR REPLACE INTO resolutions (
                    username, tg_id, peer_type, title, status, error_message, resolved_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?);
                """,
                (
                    clean_username,
                    record.tg_id,
                    record.peer_type,
                    record.title,
                    record.status,
                    record.error_message,
                    record.resolved_at,
                ),
            )

    def has(self, username: str) -> bool:
        """Check if username exists in cache."""
        return self.get(username) is not None

    def count(self) -> int:
        """Return total number of cached records."""
        with self._get_connection() as conn:
            cursor = conn.execute("SELECT COUNT(*) FROM resolutions;")
            return int(cursor.fetchone()[0])

    def get_all(self) -> list[ResolveRecord]:
        """Return all cached records."""
        with self._get_connection() as conn:
            cursor = conn.execute(
                """
                SELECT username, tg_id, peer_type, title, status, error_message, resolved_at
                FROM resolutions
                ORDER BY username;
                """
            )
            return [
                ResolveRecord(
                    username=row["username"],
                    tg_id=row["tg_id"],
                    peer_type=row["peer_type"],
                    title=row["title"],
                    status=row["status"],
                    error_message=row["error_message"],
                    resolved_at=row["resolved_at"],
                )
                for row in cursor.fetchall()
            ]


# ---------------------------------------------------------------------------
# Telegram Resolver Logic
# ---------------------------------------------------------------------------


class TelegramResolver:
    """Resolves Telegram usernames to numeric IDs with caching, delays, and FloodWait protection."""

    def __init__(
        self,
        client: TelegramClient,
        cache: ResolveCache,
        delay_range: tuple[float, float] = DEFAULT_DELAY_RANGE,
        sleep_fn: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ) -> None:
        self.client = client
        self.cache = cache
        self.delay_range = delay_range
        self.sleep_fn = sleep_fn

    async def resolve_username(
        self,
        username: str,
        force: bool = False,
        retry_errors: bool = False,
    ) -> ResolveRecord:
        """Resolve a single username into a ResolveRecord.

        If already present in SQLite cache, returns cached record without making
        network calls or pausing. Otherwise calls Telethon, updates cache, and pauses.
        """
        clean_username = normalize_username(username)
        if not clean_username:
            now_iso = datetime.now(timezone.utc).isoformat()
            return ResolveRecord(
                username=username,
                tg_id=None,
                peer_type=None,
                title=None,
                status="error",
                error_message="Empty or invalid username",
                resolved_at=now_iso,
            )

        if not force:
            cached = self.cache.get(clean_username)
            if cached is not None:
                if cached.status == "ok" or not retry_errors:
                    logger.debug("Cache hit for username '%s'", clean_username)
                    return cached

        # Network resolution via Telethon
        record = await self._resolve_from_telegram(clean_username)
        self.cache.save(record)

        # Apply polite rate-limiting pause after a live network request
        if self.delay_range and self.delay_range[1] > 0:
            delay = random.uniform(*self.delay_range)
            logger.debug(
                "Waiting %.2fs after resolving '%s' (polite rate limit)",
                delay,
                clean_username,
            )
            await self.sleep_fn(delay)

        return record

    async def _resolve_from_telegram(
        self,
        username: str,
        max_flood_retries: int = MAX_FLOOD_RETRIES,
    ) -> ResolveRecord:
        """Call Telethon client.get_entity with error handling and FloodWait retry."""
        now_iso = datetime.now(timezone.utc).isoformat()

        for attempt in range(max_flood_retries + 1):
            try:
                entity = await self.client.get_entity(username)
                bare_id = to_bare_id(entity.id)

                if isinstance(entity, types.Channel):
                    peer_type = "channel"
                    title = getattr(entity, "title", "") or ""
                elif isinstance(entity, types.Chat):
                    peer_type = "chat"
                    title = getattr(entity, "title", "") or ""
                elif isinstance(entity, types.User):
                    peer_type = "user"
                    first = getattr(entity, "first_name", "") or ""
                    last = getattr(entity, "last_name", "") or ""
                    title = f"{first} {last}".strip()
                else:
                    peer_type = "unknown"
                    title = getattr(entity, "title", "") or ""

                logger.info(
                    "Resolved '%s' -> tg_id=%d, type=%s, title='%s'",
                    username,
                    bare_id,
                    peer_type,
                    title,
                )
                return ResolveRecord(
                    username=username,
                    tg_id=bare_id,
                    peer_type=peer_type,
                    title=title,
                    status="ok",
                    error_message=None,
                    resolved_at=now_iso,
                )

            except FloodWaitError as e:
                logger.warning(
                    "FloodWaitError: Telegram asked to wait %d seconds for '%s' (attempt %d/%d)",
                    e.seconds,
                    username,
                    attempt + 1,
                    max_flood_retries,
                )
                if attempt < max_flood_retries:
                    # Sleep required seconds plus 1 second safety buffer
                    await self.sleep_fn(e.seconds + 1)
                    continue

                return ResolveRecord(
                    username=username,
                    tg_id=None,
                    peer_type=None,
                    title=None,
                    status="error",
                    error_message=f"FloodWait exceeded: {e.seconds}s",
                    resolved_at=now_iso,
                )

            except (UsernameNotOccupiedError, UsernameInvalidError) as e:
                logger.info("Username not found on Telegram: '%s' (%s)", username, e)
                return ResolveRecord(
                    username=username,
                    tg_id=None,
                    peer_type=None,
                    title=None,
                    status="not_found",
                    error_message=str(e),
                    resolved_at=now_iso,
                )

            except (ChannelPrivateError, ChannelInvalidError) as e:
                logger.info(
                    "Channel restricted or private: '%s' (%s)", username, e
                )
                return ResolveRecord(
                    username=username,
                    tg_id=None,
                    peer_type=None,
                    title=None,
                    status="restricted",
                    error_message=str(e),
                    resolved_at=now_iso,
                )

            except ValueError as e:
                msg = str(e)
                if "Cannot find any entity" in msg or "No user has" in msg:
                    status = "not_found"
                else:
                    status = "error"
                logger.info("ValueError resolving '%s': %s", username, msg)
                return ResolveRecord(
                    username=username,
                    tg_id=None,
                    peer_type=None,
                    title=None,
                    status=status,
                    error_message=msg,
                    resolved_at=now_iso,
                )

            except Exception as e:
                logger.exception(
                    "Unexpected error resolving '%s': %s", username, e
                )
                return ResolveRecord(
                    username=username,
                    tg_id=None,
                    peer_type=None,
                    title=None,
                    status="error",
                    error_message=str(e),
                    resolved_at=now_iso,
                )

        return ResolveRecord(
            username=username,
            tg_id=None,
            peer_type=None,
            title=None,
            status="error",
            error_message="Max flood retries reached",
            resolved_at=now_iso,
        )

    async def resolve_all(
        self,
        usernames: Iterable[str],
        force: bool = False,
        retry_errors: bool = False,
        progress_callback: (
            Callable[[int, int, ResolveRecord], None] | None
        ) = None,
    ) -> list[ResolveRecord]:
        """Resolve an iterable of usernames with deduplication and progress reporting."""
        # Clean and deduplicate while preserving encounter order
        seen: set[str] = set()
        unique_usernames: list[str] = []
        for u in usernames:
            clean = normalize_username(u)
            if clean and clean not in seen:
                seen.add(clean)
                unique_usernames.append(clean)

        total = len(unique_usernames)
        results: list[ResolveRecord] = []

        for index, uname in enumerate(unique_usernames, start=1):
            record = await self.resolve_username(
                uname, force=force, retry_errors=retry_errors
            )
            results.append(record)
            if progress_callback:
                progress_callback(index, total, record)

        return results


# ---------------------------------------------------------------------------
# Input Extraction Helpers
# ---------------------------------------------------------------------------


def extract_usernames_from_file(file_path: Path) -> list[str]:
    """Extract a list of raw usernames from parsed.json or a plain text file."""
    if not file_path.exists():
        raise FileNotFoundError(f"Input file not found: {file_path}")

    content = file_path.read_text(encoding="utf-8")

    # Try JSON format
    try:
        data = json.loads(content)
        if isinstance(data, dict) and "entries" in data:
            # parser.py output format
            usernames: list[str] = []
            for entry in data["entries"]:
                for ref in entry.get("telegram_refs", []):
                    if ref.get("kind") == "username" and ref.get("value"):
                        usernames.append(ref["value"])
            return usernames

        if isinstance(data, list):
            # Plain JSON list of strings
            return [str(x) for x in data if str(x).strip()]
    except json.JSONDecodeError:
        pass

    # Fallback to plain text line-by-line
    return [line.strip() for line in content.splitlines() if line.strip()]


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Resolve Telegram usernames to numeric IDs using Telethon and SQLite cache."
    )
    parser.add_argument(
        "-i",
        "--input",
        type=Path,
        default=None,
        help="Input JSON file from parser.py or text file with usernames.",
    )
    parser.add_argument(
        "-u",
        "--usernames",
        type=str,
        default=None,
        help="Comma-separated list of usernames to resolve.",
    )
    parser.add_argument(
        "--db",
        type=Path,
        default=DEFAULT_DB_PATH,
        help="Path to SQLite cache database (default: %(default)s).",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=None,
        help="Optional path to output JSON file with resolution results.",
    )
    parser.add_argument(
        "--delay-min",
        type=float,
        default=DEFAULT_DELAY_RANGE[0],
        help="Minimum delay (seconds) between live Telegram requests (default: %(default)s).",
    )
    parser.add_argument(
        "--delay-max",
        type=float,
        default=DEFAULT_DELAY_RANGE[1],
        help="Maximum delay (seconds) between live Telegram requests (default: %(default)s).",
    )
    parser.add_argument(
        "--session",
        type=str,
        default=None,
        help="Telethon session name (default: from .env or 'bot').",
    )
    parser.add_argument(
        "--api-id",
        type=int,
        default=None,
        help="Telegram API ID (default: from .env).",
    )
    parser.add_argument(
        "--api-hash",
        type=str,
        default=None,
        help="Telegram API Hash (default: from .env).",
    )
    parser.add_argument(
        "--phone",
        type=str,
        default=None,
        help="Telegram phone number (default: from .env).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Force re-resolving even if already present in SQLite cache.",
    )
    parser.add_argument(
        "--retry-errors",
        action="store_true",
        help="Retry resolving usernames whose status was error/restricted previously.",
    )
    parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Enable debug logging.",
    )
    return parser


async def async_main(args: argparse.Namespace) -> int:
    load_dotenv()

    # Collect target usernames
    targets: list[str] = []
    if args.input:
        targets.extend(extract_usernames_from_file(args.input))
    if args.usernames:
        targets.extend(
            [u.strip() for u in args.usernames.split(",") if u.strip()]
        )

    if not targets:
        logger.error(
            "No usernames provided. Use --input <file> or --usernames <list>."
        )
        return 1

    api_id = args.api_id or os.getenv("API_ID")
    api_hash = args.api_hash or os.getenv("API_HASH")
    session_name = (
        args.session or os.getenv("SESSION_NAME") or DEFAULT_SESSION_NAME
    )
    phone_number = args.phone or os.getenv("PHONE_NUMBER")

    if not api_id or not api_hash:
        logger.error(
            "API_ID and API_HASH must be provided in .env or via CLI arguments."
        )
        return 1

    cache = ResolveCache(args.db)
    client = TelegramClient(session_name, int(api_id), api_hash)

    logger.info("Connecting to Telegram via session '%s'...", session_name)
    await client.start(phone=phone_number)

    delay_range = (max(0.0, args.delay_min), max(args.delay_min, args.delay_max))
    resolver = TelegramResolver(
        client=client,
        cache=cache,
        delay_range=delay_range,
    )

    def on_progress(idx: int, total: int, rec: ResolveRecord) -> None:
        status_symbol = {
            "ok": "✓",
            "not_found": "✗ (not found)",
            "restricted": "⚠ (restricted)",
            "error": "!",
        }.get(rec.status, "?")
        print(f"[{idx}/{total}] @{rec.username} -> {status_symbol} {rec.tg_id or ''} {rec.title or ''}")

    try:
        results = await resolver.resolve_all(
            usernames=targets,
            force=args.force,
            retry_errors=args.retry_errors,
            progress_callback=on_progress,
        )
    finally:
        await client.disconnect()

    # Summary
    ok_count = sum(1 for r in results if r.status == "ok")
    nf_count = sum(1 for r in results if r.status == "not_found")
    re_count = sum(1 for r in results if r.status == "restricted")
    err_count = sum(1 for r in results if r.status == "error")

    print("\n--- Resolution Summary ---")
    print(f"Total processed: {len(results)}")
    print(f"  Success (OK):  {ok_count}")
    print(f"  Not Found:     {nf_count}")
    print(f"  Restricted:    {re_count}")
    print(f"  Errors:        {err_count}")
    print(f"Total in SQLite cache: {cache.count()}")

    if args.output:
        out_data = {
            "total": len(results),
            "ok": ok_count,
            "not_found": nf_count,
            "restricted": re_count,
            "error": err_count,
            "results": [asdict(r) for r in results],
        }
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(
            json.dumps(out_data, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(f"Results written to: {args.output}")

    return 0


def main(argv: Sequence[str] | None = None) -> None:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )

    exit_code = asyncio.run(async_main(args))
    if exit_code != 0:
        sys.exit(exit_code)


if __name__ == "__main__":
    main()
