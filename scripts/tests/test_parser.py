"""test_parser.py — Comprehensive tests for parser.py using fixture files.

All tests run without any real network requests.
"""

from pathlib import Path
from typing import Callable
import json
import pytest
import httpx

from scripts.parser import (
    ParsedEntry,
    TelegramRef,
    SanityCheckError,
    parse_page,
    extract_telegram_refs,
    get_current_page_number,
    get_last_page_number,
    get_next_page_url,
    build_page_url,
    sanity_check,
    crawl_all_pages,
    fetch_page,
    cli_main,
)


# ===========================================================================
# 1. HTML parsing tests (Table structure, rows, columns, wrappers)
# ===========================================================================


def test_parse_page_returns_correct_number_of_entries(page_1_html: str):
    """page_1.html contains exactly 10 table rows in tbody."""
    entries = parse_page(page_1_html, "https://mininform.gov.by/ru/extrim-material-ru/", 1)
    assert len(entries) == 10
    assert all(isinstance(e, ParsedEntry) for e in entries)


def test_parse_page_entry_fields(page_1_html: str):
    """Check that all fields of ParsedEntry are correctly extracted from td columns."""
    entries = parse_page(page_1_html, "https://mininform.gov.by/ru/extrim-material-ru/", 1)
    first = entries[0]

    assert first.material_type == "Информационная продукция"
    assert "Telegram-чат \"Склад Dapamoga\"" in first.description
    assert "https://t.me/skladdapamoga" in first.description
    assert "Решение суда Ленинского района г. Бреста" in first.court_info
    assert first.date == "06.11.2026"
    assert first.source_url == "https://mininform.gov.by/ru/extrim-material-ru/"
    assert first.page_number == 1
    assert len(first.telegram_refs) > 0


def test_parse_page_handles_double_wrapper(page_1_html: str):
    """page_1 has double nested table wrappers (site quirk), should parse smoothly."""
    entries = parse_page(page_1_html, "http://test", 1)
    assert len(entries) == 10


def test_parse_page_handles_single_wrapper(page_2_html: str):
    """page_2 has single nested table wrapper, should parse smoothly."""
    entries = parse_page(page_2_html, "http://test", 2)
    assert len(entries) == 10


def test_parse_page_handles_new_layout():
    """Check parsing table in div.inner-section-content-wrapper (updated layout)."""
    html = """
    <div class="inner-section-content-wrapper">
        <table>
            <thead>
                <tr>
                    <th>Вид экстремистских материалов</th>
                    <th>Наименование, автор</th>
                    <th>Суд</th>
                    <th>Дата</th>
                </tr>
            </thead>
            <tbody>
                <tr>
                    <td>
                        Информационная продукция
                    </td>
                    <td>
                        Интернет-сайт с названием "ЧЕРНЫЕ РУСЫ", имеющий идентификатор https://www.chernayarus.ru; Youtube-канал с названием "Черные Русы", имеющий идентификатор https://www.youtube.сom/@сernyerusy; Канал на платформе "TikTok"» с названием "Черные Русы", имеющий идентификатор https://www.tiktok.com/@cernyerusy; Telegram-канал с названием "Черные Русы", имеющий идентификатор t.me/chernye_rusy и идентификатор (id), содержащий последовательность цифр 3813562401; Telegram-чат с названием "Черные Русы Chat", имеющий идентификатор (id), содержащий последовательность цифр 4447453412; Логотип (водяной знак) в виде графически изображенной черной птицы.
                    </td>
                    <td>
                        Решение суда Центрального района г.&nbsp;Минска от 11 ноября 2026 года.
                    </td>
                    <td>
                        11.11.2026
                    </td>
                </tr>
            </tbody>
        </table>
    </div>
    """
    entries = parse_page(html, "http://test", 1)
    assert len(entries) == 1
    e = entries[0]
    assert e.material_type == "Информационная продукция"
    assert e.date == "11.11.2026"
    assert "Решение суда Центрального района" in e.court_info
    ref_vals = {r.value for r in e.telegram_refs}
    assert "chernye_rusy" in ref_vals
    assert "3813562401" in ref_vals
    assert "4447453412" in ref_vals


def test_parse_page_empty_html():
    """Empty or table-less HTML returns an empty list without raising."""
    assert parse_page("<html><body><div>No table here</div></body></html>", "http://test", 1) == []
    assert parse_page("", "http://test", 1) == []


# ===========================================================================
# 2. Telegram link extraction & normalisation tests
# ===========================================================================


def test_extract_tme_username():
    """Extract standard t.me/username link with lowercase normalisation."""
    text = 'Telegram-чат "Склад Dapamoga", имеющий идентификатор https://t.me/SkladDapamoga.'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    ref = refs[0]
    assert ref.kind == "username"
    assert ref.value == "skladdapamoga"  # lowercased
    assert ref.title == "Склад Dapamoga"


def test_extract_telegram_me_username():
    """Extract telegram.me/username link with normalisation."""
    text = 'канал размещен по адресу https://telegram.me/TestChannel'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    assert refs[0].kind == "username"
    assert refs[0].value == "testchannel"


def test_extract_tme_without_protocol():
    """Extract t.me/username without https:// prefix."""
    text = 'Telegram-канал с названием "ВОЛЯ", имеющий идентификатор t.me/joinvola_army'
    refs = extract_telegram_refs(text)

    assert any(r.kind == "username" and r.value == "joinvola_army" for r in refs)


def test_extract_invite_link_plus():
    """Extract https://t.me/+HASH invite hash."""
    text = 'Telegram-чат доступен по ссылке https://t.me/+AbCdEf123_xyz'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    assert refs[0].kind == "invite_hash"
    assert refs[0].value == "AbCdEf123_xyz"


def test_extract_invite_link_joinchat():
    """Extract https://t.me/joinchat/HASH invite hash."""
    text = 'Telegram-группа https://t.me/joinchat/AAAAAFabcd1234'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    assert refs[0].kind == "invite_hash"
    assert refs[0].value == "AAAAAFabcd1234"


def test_extract_removes_query_parameters_and_tracking():
    """Ensure ?fbclid=..., ?start=..., etc. are removed and username is clean."""
    text = 'канал https://t.me/my_channel?start=ref123&fbclid=IwAR0xyz'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    assert refs[0].kind == "username"
    assert refs[0].value == "my_channel"


def test_extract_at_username_in_telegram_context():
    """Extract @username when context is Telegram."""
    text = 'в мессенджере "Telegram" зарегистрирован канал @cool_belarus_news.'
    refs = extract_telegram_refs(text)

    assert any(r.kind == "username" and r.value == "cool_belarus_news" for r in refs)


def test_extract_numeric_id_in_telegram_context():
    """Extract numeric ID associated with Telegram."""
    text = 'Telegram-чат, имеющий идентификатор (ID), содержащий последовательность цифр 1002394099620.'
    refs = extract_telegram_refs(text)

    assert len(refs) == 1
    assert refs[0].kind == "numeric_id"
    assert refs[0].value == "1002394099620"


def test_extract_numeric_id_short_form():
    """Extract numeric ID written in short forms like 'ID 3306736200' or 'идентификатор 3306736200'."""
    text = "Telegram-группа 'Воля' t.me/joinvola_army и ID 3306736200."
    refs = extract_telegram_refs(text)

    assert any(r.kind == "numeric_id" and r.value == "3306736200" for r in refs)


def test_extract_both_url_and_numeric_id():
    """When both t.me and numeric ID exist for a channel, extract both."""
    text = (
        'Telegram-канал с наименованием "Чат", имеющий идентификатор '
        'https://t.me/belawoodspeech и идентификатор (ID), содержащий последовательность цифр 1158980195.'
    )
    refs = extract_telegram_refs(text)

    assert len(refs) == 2
    kinds = {r.kind for r in refs}
    assert kinds == {"username", "numeric_id"}
    values = {r.value for r in refs}
    assert values == {"belawoodspeech", "1158980195"}


# ===========================================================================
# 3. Filtering non-Telegram links (CRITICAL requirement)
# ===========================================================================


def test_ignore_instagram_links():
    """Instagram profiles and URLs must be ignored."""
    text = (
        'размещена на странице в социальной сети "Instagram" под названием '
        '"belarus_now", имеющей идентификатор https://www.instagram.com/belarus_now'
    )
    refs = extract_telegram_refs(text)
    assert refs == []


def test_ignore_tiktok_links_and_handles():
    """TikTok handles (@username) and URLs must be ignored."""
    text = 'Аккаунт "BY_NOW" в социально-развлекательной сети "TikTok", имеющий идентификатор @by_now_.'
    refs = extract_telegram_refs(text)
    assert refs == []

    text_url = 'Страница в социально-развлекательной сети "TikTok", имеющая идентификатор https://www.tiktok.com/@lena_mikota'
    refs_url = extract_telegram_refs(text_url)
    assert refs_url == []


def test_ignore_youtube_links_and_handles():
    """YouTube channel links and @handles must be ignored."""
    text = 'YouTube-канал "Новости", имеющий идентификатор https://www.youtube.com/@ChannelNews, username "@ChannelNews"'
    refs = extract_telegram_refs(text)
    assert refs == []


def test_ignore_facebook_links():
    """Facebook profiles must be ignored."""
    text = 'социальной сети "Facebook", имеющей идентификатор https://www.facebook.com/lesley.knife'
    refs = extract_telegram_refs(text)
    assert refs == []


def test_ignore_threads_links():
    """Threads profiles must be ignored."""
    text = 'Страница в социально-развлекательной сети "Threads", имеющая идентификатор https://www.threads.com/kutasau'
    refs = extract_telegram_refs(text)
    assert refs == []


def test_ignore_viber_chat():
    """Viber mentions must be ignored."""
    text = 'размещена в закрытом чате "АДВОКАТЫ МГКА" в мессенджере "Viber".'
    refs = extract_telegram_refs(text)
    assert refs == []


def test_mixed_cell_extracts_only_telegram_and_ignores_youtube(page_7_html: str):
    """Row 3 of page_7 contains YouTube + 2 Telegram channels/chats.

    Extract ONLY the 2 Telegram channels and their numeric IDs, ignoring YouTube @Romanchukzs.
    """
    entries = parse_page(page_7_html, "http://test", 7)
    mixed_entry = entries[2]

    assert "YouTube-канал" in mixed_entry.description
    assert "Telegram-канал" in mixed_entry.description

    refs = mixed_entry.telegram_refs
    # YouTube @Romanchukzs must NOT be in refs
    assert not any(r.value == "romanchukzs" for r in refs)

    # Telegram references must be present
    usernames = {r.value for r in refs if r.kind == "username"}
    assert "jaroslav_romanchuk" in usernames
    assert "romanchuk_chat" in usernames

    ids = {r.value for r in refs if r.kind == "numeric_id"}
    assert "1273605750" in ids
    assert "1188993473" in ids


def test_all_fixtures_contain_zero_non_telegram_links(all_pages_html: dict[int, str]):
    """Verify across all 10 fixture pages that no non-telegram platforms leaked into telegram_refs."""
    forbidden = ["instagram", "tiktok", "youtube", "facebook", "threads", "twitter", "vk.com", "ok.ru", "dzen"]

    total_refs = 0
    for page_num, html in all_pages_html.items():
        entries = parse_page(html, f"http://test/{page_num}", page_num)
        for e in entries:
            for r in e.telegram_refs:
                total_refs += 1
                for platform in forbidden:
                    assert platform not in r.value.lower(), (
                        f"Found {platform} in ref value '{r.value}' on page {page_num}"
                    )
                    assert platform not in r.raw.lower(), (
                        f"Found {platform} in raw '{r.raw}' on page {page_num}"
                    )

    # Ensure we actually checked a non-empty set of refs
    assert total_refs > 15


# ===========================================================================
# 4. Pagination tests
# ===========================================================================


def test_get_current_page_number(page_1_html: str, page_2_html: str, page_10_html: str):
    """Current page number is extracted from <b> tag in paginator."""
    assert get_current_page_number(page_1_html) == 1
    assert get_current_page_number(page_2_html) == 2
    assert get_current_page_number(page_10_html) == 10


def test_get_last_page_number(page_1_html: str, page_10_html: str):
    """Last page number (620) is extracted from the 'К последней' link."""
    assert get_last_page_number(page_1_html) == 620
    assert get_last_page_number(page_10_html) == 620


def test_get_next_page_url_from_page_1(page_1_html: str):
    """From page 1, next page link is page 2."""
    next_url = get_next_page_url(page_1_html, "https://mininform.gov.by/ru/extrim-material-ru/")
    assert next_url is not None
    assert "/page/2" in next_url


def test_get_next_page_url_from_page_10(page_10_html: str):
    """On page 10, next numbered link is in range 11-21, so fallback builds page 11."""
    next_url = get_next_page_url(page_10_html, "https://mininform.gov.by/ru/extrim-material-ru/")
    assert next_url is not None
    assert "/page/11" in next_url


def test_get_next_page_url_last_page():
    """When on the true last page, get_next_page_url returns None."""
    # Simulated HTML of page 620 where <b>620</b> is current and last_page is 620
    simulated_last_html = """
    <div class="pages">
        <div class="p_items">
            <a href="/ru/extrim-material-ru/page/619">619</a>
            <b>620</b>
        </div>
    </div>
    """
    assert get_next_page_url(simulated_last_html, "http://test") is None


def test_build_page_url():
    """Verify URL construction for page 1 vs subsequent pages."""
    base = "https://mininform.gov.by/ru/extrim-material-ru"
    assert build_page_url(base, 1) == "https://mininform.gov.by/ru/extrim-material-ru/"
    assert build_page_url(base, 2) == "https://mininform.gov.by/ru/extrim-material-ru/page/2"
    assert build_page_url(base, 15) == "https://mininform.gov.by/ru/extrim-material-ru/page/15"


# ===========================================================================
# 5. Automated crawl_all_pages with mock HTTP client (zero network calls)
# ===========================================================================


def test_crawl_all_pages_with_mock_client(all_pages_html: dict[int, str]):
    """Crawl pages 1 through 10 using a mocked HTTP transport returning fixtures."""
    def mock_handler(request: httpx.Request) -> httpx.Response:
        url_str = str(request.url)
        # Check which page is requested
        if "/page/" in url_str:
            num = int(url_str.split("/page/")[1].split("/")[0])
        else:
            num = 1

        if num in all_pages_html:
            return httpx.Response(200, text=all_pages_html[num])
        return httpx.Response(404, text="Not Found")

    transport = httpx.MockTransport(mock_handler)
    with httpx.Client(transport=transport) as client:
        # Crawl up to 10 pages
        entries = crawl_all_pages(
            "https://mininform.gov.by/ru/extrim-material-ru",
            client,
            max_pages=10,
            delay_range=(0.0, 0.0),  # zero delay in tests
        )

    # 10 pages * 10 entries = 100 entries
    assert len(entries) == 100
    page_numbers = {e.page_number for e in entries}
    assert page_numbers == set(range(1, 11))


# ===========================================================================
# 6. Sanity check tests
# ===========================================================================


def test_sanity_check_empty_list_raises():
    """Empty list must trigger SanityCheckError."""
    with pytest.raises(SanityCheckError, match="empty list"):
        sanity_check([])


def test_sanity_check_drop_more_than_20_percent_raises():
    """If count drops by >20% compared to previous, raise SanityCheckError."""
    # Previous was 100, now 79 (dropped by 21%)
    fake_entries = [
        ParsedEntry("type", "desc", "court", "01.01.2026", "url", 1)
        for _ in range(79)
    ]
    with pytest.raises(SanityCheckError, match="dropped by more than 20 %"):
        sanity_check(fake_entries, previous_count=100)


def test_sanity_check_acceptable_drop_passes():
    """If count dropped by <=20% (e.g. 100 -> 85), pass."""
    fake_entries = [
        ParsedEntry("type", "desc", "court", "01.01.2026", "url", 1)
        for _ in range(85)
    ]
    # Should not raise
    sanity_check(fake_entries, previous_count=100)


def test_sanity_check_increased_count_passes():
    """If count increased or stayed equal, pass."""
    fake_entries = [
        ParsedEntry("type", "desc", "court", "01.01.2026", "url", 1)
        for _ in range(120)
    ]
    sanity_check(fake_entries, previous_count=100)
    sanity_check(fake_entries, previous_count=None)


# ===========================================================================
# 7. Local caching tests
# ===========================================================================


def test_fetch_page_reads_from_cache_without_network(tmp_path: Path):
    """When cache file exists, fetch_page must read from disk and not call client."""
    cached_file = tmp_path / "page_1.html"
    cached_file.write_text("<html><body><table><tbody><tr><td>T</td><td>Telegram https://t.me/cached</td><td>C</td><td>01.01.2026</td></tr></tbody></table></div></div></body></html>", encoding="utf-8")

    def failing_handler(request: httpx.Request) -> httpx.Response:
        pytest.fail("Network client should not be called when cache exists!")

    with httpx.Client(transport=httpx.MockTransport(failing_handler)) as client:
        content = fetch_page("http://test/page_1", client, cache_path=cached_file)
        assert "cached" in content


def test_fetch_page_writes_to_cache(tmp_path: Path):
    """When cache file does not exist, fetch_page fetches via client and writes to disk."""
    cache_file = tmp_path / "page_new.html"
    assert not cache_file.exists()

    def mock_handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text="<html>Sample content</html>")

    with httpx.Client(transport=httpx.MockTransport(mock_handler)) as client:
        content = fetch_page("http://test/page_new", client, cache_path=cache_file)
        assert content == "<html>Sample content</html>"
        assert cache_file.exists()
        assert cache_file.read_text(encoding="utf-8") == "<html>Sample content</html>"


# ===========================================================================
# 8. CLI integration test
# ===========================================================================


def test_cli_main_with_cache_dir(tmp_path: Path, all_pages_html: dict[int, str], monkeypatch):
    """Test cli_main writing output JSON using cache_dir with pre-populated fixtures."""
    cache_dir = tmp_path / "cache"
    cache_dir.mkdir()
    # Populate cache with first 3 pages
    for i in range(1, 4):
        (cache_dir / f"page_{i}.html").write_text(all_pages_html[i], encoding="utf-8")

    out_file = tmp_path / "output.json"

    # Avoid any network calls
    def failing_send(self, request, *args, **kwargs):
        pytest.fail(f"Unexpected network call to {request.url}")

    monkeypatch.setattr(httpx.Client, "send", failing_send)

    cli_main([
        "--max-pages", "3",
        "--cache-dir", str(cache_dir),
        "-o", str(out_file),
        "--previous-count", "25",
    ])

    assert out_file.exists()
    data = json.loads(out_file.read_text(encoding="utf-8"))
    assert data["total_parsed"] == 30
    assert data["with_telegram"] > 0
    assert len(data["entries"]) == 30
