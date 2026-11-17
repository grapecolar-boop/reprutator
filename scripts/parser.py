"""parser.py — Парсинг списка экстремистских материалов с сайта Минформа РБ.

Извлекает Telegram-ссылки (t.me, telegram.me, @username), нормализует их,
обходит пагинацию автоматически.  Запускается вручную или по расписанию.

Использование:
    python parser.py --output parsed.json
    python parser.py --output parsed.json --previous-count 6100 --verbose
"""

from __future__ import annotations

import argparse
import json
import logging
import random
import re
import sys
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Literal
from urllib.parse import urljoin

import httpx
from bs4 import BeautifulSoup

logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

DEFAULT_BASE_URL = "https://mininform.gov.by/ru/extrim-material-ru/"
USER_AGENT = (
    "ReprutatorBot/1.0 (extremist-list-parser; contact: reprutator@example.com)"
)
REQUEST_DELAY_RANGE: tuple[float, float] = (1.0, 3.0)
MAX_PAGES = 1000  # safety limit against infinite loops


# ---------------------------------------------------------------------------
# Exceptions
# ---------------------------------------------------------------------------


class SanityCheckError(Exception):
    """Raised when the parsed result fails sanity checks."""


# ---------------------------------------------------------------------------
# Data classes
# ---------------------------------------------------------------------------


@dataclass
class TelegramRef:
    """A normalised Telegram reference extracted from entry text."""

    kind: Literal["username", "invite_hash", "numeric_id"]
    value: str  # lowercase username / invite hash / numeric id string
    raw: str  # original matched substring
    title: str = ""  # best-effort channel/chat title


@dataclass
class ParsedEntry:
    """Single row from the extremist-materials table."""

    material_type: str  # td[0]: вид материала
    description: str  # td[1]: полный текст (наименование, идентификаторы)
    court_info: str  # td[2]: суд и дата решения
    date: str  # td[3]: дата вступления в силу (DD.MM.YYYY)
    source_url: str  # URL страницы, откуда получена запись
    page_number: int  # номер страницы пагинации
    telegram_refs: list[TelegramRef] = field(default_factory=list)


# ---------------------------------------------------------------------------
# Telegram-link extraction  (regex zoo)
# ---------------------------------------------------------------------------

# URL-based: https://t.me/... and telegram.me/...
# Negative look-behind prevents matching «somet.me/...» inside other domains.
_TG_URL_RE = re.compile(
    r"(?<![a-zA-Z0-9])(?:https?://)?(?:t\.me|telegram\.me)"
    r"/([^\s\"«»,;)\]>]+)",
    re.IGNORECASE,
)

# @username — Telegram usernames are 5-32 chars, start with a letter.
_TG_AT_RE = re.compile(r"@([A-Za-z][A-Za-z0-9_]{4,31})\b")

# Numeric-only ID pattern: «идентификатор (ID) … цифр 1234567890» or «ID 1234567890»
_TG_NUMERIC_ID_RE = re.compile(
    r"(?:идентификатор(?:\s*\(ID\))?(?:[^\.\;]{0,60}?цифр)?|\bID)\s*[:=\s]\s*(\d{5,})",
    re.IGNORECASE,
)

# Platforms that also use @username or have channels — used to reject false positives.
_NON_TG_CONTEXT_RE = re.compile(
    r"tiktok|instagram|threads|facebook|twitter|youtube|viber|vkontakte|vk\.com|ok\.ru|odnoklassniki|dzen",
    re.IGNORECASE,
)

# ---------------------------------------------------------------------------
# Title extraction helpers
# ---------------------------------------------------------------------------

_TITLE_PATTERNS: list[re.Pattern[str]] = [
    # Telegram-канал "TITLE", имеющий…
    re.compile(
        r"[Tt]elegram[-\s](?:канал|чат|групп|бот)\w*\s+\"(.+?)\"\s*[,.]",
    ),
    # Telegram-канал с названием "TITLE", имеющий…
    re.compile(
        r"[Tt]elegram[-\s](?:канал|чат|групп|бот)\w*"
        r"\s+с\s+\w+\s+\"(.+?)\"\s*[,.]",
    ),
    # Группа/Канал/Чат "TITLE" в мессенджере "Telegram"
    re.compile(
        r"(?:Группа|Канал|Чат|группа|канал|чат)"
        r"\s+\"(.+?)\"\s+в\s+мессенджер",
        re.IGNORECASE,
    ),
    # с наименованием/названием "TITLE", …  (generic fallback)
    re.compile(
        r"(?:названи|наименовани)\w+\s+\"(.+?)\"\s*[,.]",
    ),
]


def _extract_title(text: str) -> str:
    """Best-effort extraction of channel/chat title from description."""
    for pat in _TITLE_PATTERNS:
        m = pat.search(text)
        if m:
            return m.group(1).strip()
    return ""


# ---------------------------------------------------------------------------
# Core extraction logic
# ---------------------------------------------------------------------------


def _clean_url_path(path: str) -> str:
    """Strip query params, fragments, and trailing punctuation."""
    path = path.split("?")[0]
    path = path.split("#")[0]
    path = path.rstrip(".,;:!)»\"'")
    return path


def _get_clause(text: str, pos: int) -> str:
    """Find the bounding clause or sentence around pos (delimited by ; or newline)."""
    start = 0
    for sep in [";", "\n"]:
        idx = text.rfind(sep, 0, pos)
        if idx != -1 and idx + 1 > start:
            start = idx + 1
    end = len(text)
    for sep in [";", "\n"]:
        idx = text.find(sep, pos)
        if idx != -1 and idx < end:
            end = idx
    return text[start:end].strip()


def _is_telegram_context(text: str, pos: int, window: int = 200) -> bool:
    """Return True if reference at *pos* is in a Telegram context."""
    # First check the immediate clause delimited by ; or \n
    clause = _get_clause(text, pos)
    if _NON_TG_CONTEXT_RE.search(clause):
        return False
    if re.search(r"telegram|телеграм", clause, re.IGNORECASE):
        return True

    # If clause does not specify, check wider window
    start = max(0, pos - window)
    end = min(len(text), pos + window)
    ctx = text[start:end]
    if _NON_TG_CONTEXT_RE.search(ctx):
        return False
    if re.search(r"telegram|телеграм", ctx, re.IGNORECASE):
        return True
    return False


def _extract_title(text: str, pos: int | None = None) -> str:
    """Best-effort extraction of channel/chat title from description.

    If pos is given, prioritises the title in the clause containing pos.
    """
    if pos is not None:
        clause = _get_clause(text, pos)
        for pat in _TITLE_PATTERNS:
            m = pat.search(clause)
            if m:
                return m.group(1).strip()

    for pat in _TITLE_PATTERNS:
        m = pat.search(text)
        if m:
            return m.group(1).strip()
    return ""


def extract_telegram_refs(text: str) -> list[TelegramRef]:
    """Extract and normalise Telegram references from a description cell.

    Finds ``t.me/…``, ``telegram.me/…``, ``@username`` (only in Telegram
    context) and numeric IDs.  Ignores Instagram / TikTok / YouTube / etc.
    """
    refs: list[TelegramRef] = []

    # --- 1. URL-based links ---
    for m in _TG_URL_RE.finditer(text):
        raw = m.group(0).rstrip(".,;:!)»\"'")
        path = _clean_url_path(m.group(1))
        if not path:
            continue

        title = _extract_title(text, m.start())
        if path.startswith("+"):
            refs.append(
                TelegramRef("invite_hash", path[1:], raw, title)
            )
        elif path.lower().startswith("joinchat/"):
            hash_val = path[len("joinchat/"):]
            if hash_val:
                refs.append(
                    TelegramRef("invite_hash", hash_val, raw, title)
                )
        else:
            username = path.split("/")[0].lower()
            if username and not username.isdigit():
                refs.append(
                    TelegramRef("username", username, raw, title)
                )

    # --- 2. @username — only in Telegram context ---
    for m in _TG_AT_RE.finditer(text):
        # Skip if the @ is part of a URL (preceded by '/')
        if m.start() > 0 and text[m.start() - 1] == "/":
            continue

        username = m.group(1).lower()

        # Skip if already captured via URL
        if any(r.value == username and r.kind == "username" for r in refs):
            continue

        if _is_telegram_context(text, m.start()):
            title = _extract_title(text, m.start())
            refs.append(
                TelegramRef("username", username, m.group(0), title)
            )

    # --- 3. Numeric IDs ---
    for m in _TG_NUMERIC_ID_RE.finditer(text):
        if _is_telegram_context(text, m.start()):
            title = _extract_title(text, m.start())
            refs.append(
                TelegramRef("numeric_id", m.group(1), m.group(0), title)
            )

    return _deduplicate_refs(refs)


def _deduplicate_refs(refs: list[TelegramRef]) -> list[TelegramRef]:
    """Remove duplicate refs by (kind, value), keeping non-empty title."""
    seen: dict[tuple[str, str], TelegramRef] = {}
    for r in refs:
        key = (r.kind, r.value)
        if key not in seen:
            seen[key] = r
        elif not seen[key].title and r.title:
            seen[key].title = r.title
    return list(seen.values())


# ---------------------------------------------------------------------------
# HTML page parsing
# ---------------------------------------------------------------------------


def parse_page(
    html: str,
    source_url: str,
    page_num: int,
) -> list[ParsedEntry]:
    """Parse one HTML page and return table rows as ``ParsedEntry`` objects.

    Supports both legacy layout (inside ``div.table-wrapper``) and updated layout
    (inside ``div.inner-section-content-wrapper`` or any standalone ``<table>``)
    with 4 columns per row.
    """
    soup = BeautifulSoup(html, "html.parser")
    table = (
        soup.select_one("div.inner-section-content-wrapper table")
        or soup.select_one("div.table-wrapper table")
        or soup.find("table")
    )
    if table is None:
        logger.warning("No <table> found on page %d", page_num)
        return []

    tbody = table.find("tbody")
    rows = (
        tbody.find_all("tr", recursive=False)
        if tbody is not None
        else table.find_all("tr")
    )

    entries: list[ParsedEntry] = []
    for tr in rows:
        tds = tr.find_all("td", recursive=False)
        if len(tds) < 4:
            logger.debug(
                "Skipping row with %d cells on page %d", len(tds), page_num
            )
            continue

        desc = tds[1].get_text(strip=True)
        entries.append(
            ParsedEntry(
                material_type=tds[0].get_text(strip=True),
                description=desc,
                court_info=tds[2].get_text(strip=True),
                date=tds[3].get_text(strip=True),
                source_url=source_url,
                page_number=page_num,
                telegram_refs=extract_telegram_refs(desc),
            )
        )

    logger.info("Page %d: parsed %d entries", page_num, len(entries))
    return entries


# ---------------------------------------------------------------------------
# Pagination helpers
# ---------------------------------------------------------------------------


def get_current_page_number(html: str) -> int | None:
    """Return the current page number from ``<b>N</b>`` in the paginator."""
    soup = BeautifulSoup(html, "html.parser")
    p_items = soup.select_one("div.pages div.p_items")
    if p_items is None:
        return None
    bold = p_items.find("b")
    if bold is None:
        return None
    try:
        return int(bold.get_text(strip=True))
    except ValueError:
        return None


def get_last_page_number(html: str) -> int | None:
    """Extract last-page number from the ``a.p_next`` «К последней» link."""
    soup = BeautifulSoup(html, "html.parser")
    link = soup.select_one("a.p_next")
    if link is None:
        return None
    href = link.get("href", "")
    m = re.search(r"/page/(\d+)", href)
    return int(m.group(1)) if m else None


def get_next_page_url(html: str, base_url: str) -> str | None:
    """Return the URL for the next page, or ``None`` if on the last one."""
    current = get_current_page_number(html)
    if current is None:
        return None

    next_num = current + 1
    soup = BeautifulSoup(html, "html.parser")
    p_items = soup.select_one("div.pages div.p_items")
    if p_items is None:
        return None

    # Try to find a direct numbered link for the next page
    for a in p_items.find_all("a"):
        link_text = a.get_text(strip=True)
        try:
            if int(link_text) == next_num:
                return a["href"]
        except (ValueError, KeyError):
            continue

    # Fallback: the next page may be outside the visible window (e.g. on
    # page 10, the paginator shows "11-21" as a range link).  If we know
    # the last page and haven't reached it yet, build the URL directly.
    last = get_last_page_number(html)
    if last is not None and next_num <= last:
        return build_page_url(base_url, next_num)

    return None


def build_page_url(base_url: str, page: int) -> str:
    """Build the full URL for a given page number.

    Page 1 is the bare *base_url*; subsequent pages append ``/page/{N}``.
    """
    base = base_url.rstrip("/")
    if page <= 1:
        return base + "/"
    return f"{base}/page/{page}"


# ---------------------------------------------------------------------------
# Sanity check
# ---------------------------------------------------------------------------


def sanity_check(
    entries: list[ParsedEntry],
    previous_count: int | None = None,
) -> None:
    """Abort if the result is empty or shrank by more than 20 %."""
    count = len(entries)

    if count == 0:
        raise SanityCheckError("Parser returned an empty list of entries.")

    if previous_count is not None and previous_count > 0:
        ratio = count / previous_count
        if ratio < 0.8:
            raise SanityCheckError(
                f"Entry count dropped by more than 20 %: "
                f"{previous_count} → {count} ({ratio:.1%})"
            )

    logger.info("Sanity check passed: %d entries", count)


# ---------------------------------------------------------------------------
# HTTP fetching (polite crawler)
# ---------------------------------------------------------------------------


def fetch_page(
    url: str,
    client: httpx.Client,
    cache_path: Path | None = None,
) -> str:
    """GET a single page (raises on HTTP errors), with optional local caching."""
    if cache_path and cache_path.exists():
        logger.debug("Reading from cache %s", cache_path)
        return cache_path.read_text(encoding="utf-8")

    logger.debug("Fetching %s", url)
    resp = client.get(url)
    resp.raise_for_status()
    html = resp.text

    if cache_path:
        cache_path.parent.mkdir(parents=True, exist_ok=True)
        cache_path.write_text(html, encoding="utf-8")

    return html


def crawl_all_pages(
    base_url: str,
    client: httpx.Client,
    *,
    max_pages: int = MAX_PAGES,
    delay_range: tuple[float, float] = REQUEST_DELAY_RANGE,
    cache_dir: Path | None = None,
) -> list[ParsedEntry]:
    """Crawl every page of the list, following pagination automatically.

    1. Fetch page 1, determine total pages from ``a.p_next``.
    2. Iterate pages 2 … *last_page* (capped by *max_pages*).
    3. Sleep *delay_range* seconds between requests (polite crawling).
    4. Optionally reads/stores cached responses in *cache_dir*.
    """
    all_entries: list[ParsedEntry] = []
    if cache_dir:
        cache_dir = Path(cache_dir)
        cache_dir.mkdir(parents=True, exist_ok=True)

    # — Page 1 —
    url = build_page_url(base_url, 1)
    cache_file = cache_dir / "page_1.html" if cache_dir else None
    html = fetch_page(url, client, cache_path=cache_file)
    all_entries.extend(parse_page(html, url, 1))

    # — Determine last page —
    last_page = get_last_page_number(html)
    if last_page is None:
        current = get_current_page_number(html)
        if current is None:
            logger.info(
                "No pagination found; returning %d entries from page 1",
                len(all_entries),
            )
            return all_entries
        last_page = current  # assume single page

    effective_last = min(last_page, max_pages)
    logger.info("Total pages: %d (crawling up to %d)", last_page, effective_last)

    # — Pages 2 … N —
    for page_num in range(2, effective_last + 1):
        cache_file = cache_dir / f"page_{page_num}.html" if cache_dir else None
        # Only delay if not cached
        if not (cache_file and cache_file.exists()):
            delay = random.uniform(*delay_range)
            time.sleep(delay)

        url = build_page_url(base_url, page_num)
        try:
            html = fetch_page(url, client, cache_path=cache_file)
        except httpx.HTTPError as exc:
            logger.error("Failed to fetch page %d: %s", page_num, exc)
            continue

        all_entries.extend(parse_page(html, url, page_num))
        logger.info(
            "Progress: %d / %d pages, %d entries total",
            page_num,
            effective_last,
            len(all_entries),
        )

    return all_entries


# ---------------------------------------------------------------------------
# Serialisation helper
# ---------------------------------------------------------------------------


def _entry_to_dict(entry: ParsedEntry) -> dict:
    return {
        "material_type": entry.material_type,
        "description": entry.description,
        "court_info": entry.court_info,
        "date": entry.date,
        "source_url": entry.source_url,
        "page_number": entry.page_number,
        "telegram_refs": [
            {
                "kind": r.kind,
                "value": r.value,
                "raw": r.raw,
                "title": r.title,
            }
            for r in entry.telegram_refs
        ],
    }


# ---------------------------------------------------------------------------
# CLI entry point
# ---------------------------------------------------------------------------


def cli_main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description="Parse the republican list of extremist materials "
        "from mininform.gov.by and extract Telegram references."
    )
    parser.add_argument(
        "--base-url",
        default=DEFAULT_BASE_URL,
        help="Base URL of the list page (default: %(default)s)",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=Path("parsed_entries.json"),
        help="Output JSON file (default: %(default)s)",
    )
    parser.add_argument(
        "--previous-count",
        type=int,
        default=None,
        help="Previous entry count for sanity-check (drop >20%% = error)",
    )
    parser.add_argument(
        "--max-pages",
        type=int,
        default=MAX_PAGES,
        help="Max pages to crawl (default: %(default)s)",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=None,
        help="Directory to cache downloaded HTML pages",
    )
    parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Enable debug logging",
    )
    args = parser.parse_args(argv)

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )

    with httpx.Client(
        headers={"User-Agent": USER_AGENT},
        timeout=30.0,
        follow_redirects=True,
    ) as client:
        entries = crawl_all_pages(
            args.base_url,
            client,
            max_pages=args.max_pages,
            cache_dir=args.cache_dir,
        )

    sanity_check(entries, previous_count=args.previous_count)

    # — Write JSON —
    tg_entries = [e for e in entries if e.telegram_refs]
    output_data = {
        "total_parsed": len(entries),
        "with_telegram": len(tg_entries),
        "entries": [_entry_to_dict(e) for e in entries],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output_data, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    logger.info(
        "Wrote %d entries (%d with Telegram refs) to %s",
        len(entries),
        len(tg_entries),
        args.output,
    )


if __name__ == "__main__":
    cli_main()
