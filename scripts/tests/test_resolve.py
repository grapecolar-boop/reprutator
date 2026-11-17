"""test_resolve.py — Unit tests for scripts/resolve.py using mocks."""

from __future__ import annotations

import asyncio
import functools
import json
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from telethon.errors import (
    ChannelPrivateError,
    FloodWaitError,
    UsernameInvalidError,
    UsernameNotOccupiedError,
)
from telethon.tl import types

from scripts.resolve import (
    ResolveCache,
    ResolveRecord,
    TelegramResolver,
    async_main,
    build_arg_parser,
    extract_usernames_from_file,
    normalize_username,
    to_bare_id,
)


def async_test(coro):
    """Decorator to run an async test inside asyncio.run."""
    @functools.wraps(coro)
    def wrapper(*args, **kwargs):
        return asyncio.run(coro(*args, **kwargs))
    return wrapper



# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------


@pytest.fixture
def temp_cache(tmp_path: Path) -> ResolveCache:
    """Return a fresh ResolveCache backed by a temporary SQLite file."""
    db_file = tmp_path / "test_cache.db"
    return ResolveCache(db_path=db_file)


@pytest.fixture
def mock_client() -> MagicMock:
    """Mock Telethon client with async get_entity."""
    client = MagicMock()
    client.get_entity = AsyncMock()
    return client


# ---------------------------------------------------------------------------
# 1. Normalization & Bare ID
# ---------------------------------------------------------------------------


def test_normalize_username() -> None:
    assert normalize_username("Simple_User") == "simple_user"
    assert normalize_username("@at_prefix") == "at_prefix"
    assert normalize_username("https://t.me/web_link") == "web_link"
    assert normalize_username("http://telegram.me/another_link") == "another_link"
    assert normalize_username("https://t.me/with_params?start=123") == "with_params"
    assert normalize_username("t.me/trailing_slash/") == "trailing_slash"
    assert normalize_username("  @whitespace_user  ") == "whitespace_user"

    # Invite links should not be treated as public usernames
    assert normalize_username("https://t.me/+inviteHash123") == ""
    assert normalize_username("https://t.me/joinchat/inviteHash123") == ""
    assert normalize_username("") == ""


def test_to_bare_id() -> None:
    # Telegram supergroups and channels have -100 prefix in Bot API / TDLib
    assert to_bare_id("-1001234567890") == 1234567890
    assert to_bare_id(-1001234567890) == 1234567890

    # Basic groups have - prefix
    assert to_bare_id("-123456") == 123456
    assert to_bare_id(-123456) == 123456

    # Normal user bare ID
    assert to_bare_id("987654321") == 987654321
    assert to_bare_id(987654321) == 987654321


# ---------------------------------------------------------------------------
# 2. SQLite Cache
# ---------------------------------------------------------------------------


def test_resolve_cache_crud(temp_cache: ResolveCache) -> None:
    # Initially empty
    assert temp_cache.count() == 0
    assert temp_cache.get("my_channel") is None
    assert not temp_cache.has("my_channel")

    record = ResolveRecord(
        username="my_channel",
        tg_id=1234567890,
        peer_type="channel",
        title="My Cool Channel",
        status="ok",
        error_message=None,
        resolved_at="2026-11-12T00:00:00Z",
    )
    temp_cache.save(record)

    assert temp_cache.count() == 1
    assert temp_cache.has("my_channel")
    # Lookup should be case-insensitive and tolerate '@'
    fetched = temp_cache.get("@MY_CHANNEL")
    assert fetched is not None
    assert fetched.username == "my_channel"
    assert fetched.tg_id == 1234567890
    assert fetched.peer_type == "channel"
    assert fetched.title == "My Cool Channel"
    assert fetched.status == "ok"
    assert fetched.error_message is None

    # Save error record
    err_record = ResolveRecord(
        username="dead_channel",
        tg_id=None,
        peer_type=None,
        title=None,
        status="not_found",
        error_message="Username not occupied",
        resolved_at="2026-11-12T00:01:00Z",
    )
    temp_cache.save(err_record)

    assert temp_cache.count() == 2
    fetched_err = temp_cache.get("dead_channel")
    assert fetched_err is not None
    assert fetched_err.status == "not_found"
    assert fetched_err.tg_id is None
    assert fetched_err.error_message == "Username not occupied"

    # Overwrite / update record
    updated_record = ResolveRecord(
        username="dead_channel",
        tg_id=99999,
        peer_type="user",
        title="Revived",
        status="ok",
        error_message=None,
        resolved_at="2026-11-12T00:02:00Z",
    )
    temp_cache.save(updated_record)
    assert temp_cache.count() == 2
    fetched_updated = temp_cache.get("dead_channel")
    assert fetched_updated is not None
    assert fetched_updated.status == "ok"
    assert fetched_updated.tg_id == 99999

    all_records = temp_cache.get_all()
    assert len(all_records) == 2


# ---------------------------------------------------------------------------
# 3. TelegramResolver — Success & Entity Types
# ---------------------------------------------------------------------------


@async_test
async def test_resolve_channel_success(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # Setup mock channel
    mock_channel = MagicMock(spec=types.Channel)
    mock_channel.id = 1122334455
    mock_channel.title = "News Daily"
    mock_client.get_entity.return_value = mock_channel

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(5.0, 10.0),
        sleep_fn=mock_sleep,
    )

    rec = await resolver.resolve_username("news_daily")

    assert rec.status == "ok"
    assert rec.tg_id == 1122334455
    assert rec.peer_type == "channel"
    assert rec.title == "News Daily"
    assert rec.error_message is None

    # Verify saved in SQLite cache
    cached = temp_cache.get("news_daily")
    assert cached is not None
    assert cached.tg_id == 1122334455

    # Verify sleep was called after network request
    assert mock_sleep.await_count == 1
    sleep_arg = mock_sleep.await_args[0][0]
    assert 5.0 <= sleep_arg <= 10.0


@async_test
async def test_resolve_user_success(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # Setup mock user
    mock_user = MagicMock(spec=types.User)
    mock_user.id = 556677
    mock_user.first_name = "Alex"
    mock_user.last_name = "Smith"
    mock_client.get_entity.return_value = mock_user

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=mock_sleep,
    )

    rec = await resolver.resolve_username("@alex_smith")

    assert rec.status == "ok"
    assert rec.tg_id == 556677
    assert rec.peer_type == "user"
    assert rec.title == "Alex Smith"


@async_test
async def test_resolve_chat_success(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # Setup mock basic chat
    mock_chat = MagicMock(spec=types.Chat)
    mock_chat.id = -98765
    mock_chat.title = "Friends Group"
    mock_client.get_entity.return_value = mock_chat

    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=AsyncMock(),
    )

    rec = await resolver.resolve_username("friends_group")

    assert rec.status == "ok"
    assert rec.tg_id == 98765
    assert rec.peer_type == "chat"
    assert rec.title == "Friends Group"


# ---------------------------------------------------------------------------
# 4. TelegramResolver — Cache Hit (Do not query Telegram repeatedly)
# ---------------------------------------------------------------------------


@async_test
async def test_cache_hit_skips_network_and_sleep(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # Pre-populate cache
    temp_cache.save(
        ResolveRecord(
            username="cached_ch",
            tg_id=777777,
            peer_type="channel",
            title="Cached Channel",
            status="ok",
            error_message=None,
            resolved_at="2026-11-12T00:00:00Z",
        )
    )

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(5.0, 10.0),
        sleep_fn=mock_sleep,
    )

    rec = await resolver.resolve_username("cached_ch")

    # Result from cache
    assert rec.tg_id == 777777
    assert rec.status == "ok"

    # Telegram client and sleep must NOT have been called!
    mock_client.get_entity.assert_not_called()
    mock_sleep.assert_not_called()


@async_test
async def test_force_flag_bypasses_cache(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    temp_cache.save(
        ResolveRecord(
            username="cached_ch",
            tg_id=777777,
            peer_type="channel",
            title="Old Title",
            status="ok",
            error_message=None,
            resolved_at="2026-11-12T00:00:00Z",
        )
    )

    # Mock new entity returned by Telegram
    new_ch = MagicMock(spec=types.Channel)
    new_ch.id = 888888
    new_ch.title = "New Title"
    mock_client.get_entity.return_value = new_ch

    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=AsyncMock(),
    )

    # Force re-resolve
    rec = await resolver.resolve_username("cached_ch", force=True)

    assert rec.tg_id == 888888
    assert rec.title == "New Title"
    mock_client.get_entity.assert_called_once_with("cached_ch")


# ---------------------------------------------------------------------------
# 5. TelegramResolver — Error Handling & FloodWait
# ---------------------------------------------------------------------------


@async_test
async def test_resolve_not_found(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    mock_client.get_entity.side_effect = UsernameNotOccupiedError(request=None)

    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=AsyncMock(),
    )

    rec = await resolver.resolve_username("non_existent_uname")

    assert rec.status == "not_found"
    assert rec.tg_id is None

    # Ensure saved to cache so subsequent calls don't query Telegram
    cached = temp_cache.get("non_existent_uname")
    assert cached is not None
    assert cached.status == "not_found"


@async_test
async def test_resolve_restricted_channel(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    mock_client.get_entity.side_effect = ChannelPrivateError(request=None)

    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=AsyncMock(),
    )

    rec = await resolver.resolve_username("private_chat")

    assert rec.status == "restricted"
    assert rec.tg_id is None
    assert temp_cache.get("private_chat").status == "restricted"


@async_test
async def test_resolve_flood_wait_retries_and_succeeds(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # First attempt raises FloodWait(seconds=30), second succeeds
    flood_error = FloodWaitError(request=None)
    flood_error.seconds = 30

    mock_channel = MagicMock(spec=types.Channel)
    mock_channel.id = 12345
    mock_channel.title = "After Flood Channel"

    mock_client.get_entity.side_effect = [flood_error, mock_channel]

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=mock_sleep,
    )

    rec = await resolver.resolve_username("flood_ch")

    assert rec.status == "ok"
    assert rec.tg_id == 12345

    # Check that sleep was called with 31 seconds (30 + 1 safety buffer)
    mock_sleep.assert_any_await(31)


@async_test
async def test_resolve_flood_wait_exhausted(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    flood_error = FloodWaitError(request=None)
    flood_error.seconds = 60
    mock_client.get_entity.side_effect = flood_error

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(0.0, 0.0),
        sleep_fn=mock_sleep,
    )

    rec = await resolver.resolve_username("too_busy_ch")

    assert rec.status == "error"
    assert "FloodWait exceeded" in (rec.error_message or "")


# ---------------------------------------------------------------------------
# 6. Batch Resolution
# ---------------------------------------------------------------------------


@async_test
async def test_resolve_all_batch(
    mock_client: MagicMock, temp_cache: ResolveCache
) -> None:
    # One already cached, one fresh, one duplicate
    temp_cache.save(
        ResolveRecord(
            username="user_cached",
            tg_id=101,
            peer_type="channel",
            title="Cached",
            status="ok",
            error_message=None,
            resolved_at="2026-11-12T00:00:00Z",
        )
    )

    fresh_channel = MagicMock(spec=types.Channel)
    fresh_channel.id = 202
    fresh_channel.title = "Fresh Channel"
    mock_client.get_entity.return_value = fresh_channel

    mock_sleep = AsyncMock()
    resolver = TelegramResolver(
        client=mock_client,
        cache=temp_cache,
        delay_range=(1.0, 2.0),
        sleep_fn=mock_sleep,
    )

    raw_list = ["user_cached", "@user_fresh", "https://t.me/user_cached"]
    results = await resolver.resolve_all(raw_list)

    # Should deduplicate to 2 items: user_cached and user_fresh
    assert len(results) == 2
    assert results[0].username == "user_cached"
    assert results[0].tg_id == 101

    assert results[1].username == "user_fresh"
    assert results[1].tg_id == 202

    # Network client should only be called once for user_fresh
    assert mock_client.get_entity.call_count == 1
    mock_client.get_entity.assert_called_once_with("user_fresh")


# ---------------------------------------------------------------------------
# 7. File Extraction
# ---------------------------------------------------------------------------


def test_extract_usernames_from_parser_json(tmp_path: Path) -> None:
    sample_json = {
        "total_parsed": 2,
        "with_telegram": 2,
        "entries": [
            {
                "telegram_refs": [
                    {"kind": "username", "value": "channel_one"},
                    {"kind": "invite_hash", "value": "hash123"},
                ]
            },
            {
                "telegram_refs": [
                    {"kind": "username", "value": "channel_two"},
                ]
            },
        ],
    }
    json_file = tmp_path / "parsed.json"
    json_file.write_text(json.dumps(sample_json), encoding="utf-8")

    extracted = extract_usernames_from_file(json_file)
    assert extracted == ["channel_one", "channel_two"]


def test_extract_usernames_from_txt(tmp_path: Path) -> None:
    txt_file = tmp_path / "usernames.txt"
    txt_file.write_text("@user_a\n\nhttps://t.me/user_b\nuser_c\n", encoding="utf-8")

    extracted = extract_usernames_from_file(txt_file)
    assert extracted == ["@user_a", "https://t.me/user_b", "user_c"]


# ---------------------------------------------------------------------------
# 8. CLI & async_main Tests
# ---------------------------------------------------------------------------


def test_build_arg_parser() -> None:
    parser = build_arg_parser()
    args = parser.parse_args(["-u", "user1,user2", "--force", "--delay-min", "2.0"])
    assert args.usernames == "user1,user2"
    assert args.force is True
    assert args.delay_min == 2.0


@async_test
async def test_async_main_no_targets() -> None:
    parser = build_arg_parser()
    args = parser.parse_args([])
    code = await async_main(args)
    assert code == 1


@async_test
async def test_async_main_missing_creds(tmp_path: Path) -> None:
    parser = build_arg_parser()
    args = parser.parse_args(["-u", "testuser", "--db", str(tmp_path / "cache.db")])
    with patch("scripts.resolve.load_dotenv"), patch.dict("os.environ", {}, clear=True):
        code = await async_main(args)
        assert code == 1


@async_test
async def test_async_main_e2e_success(tmp_path: Path) -> None:
    db_file = tmp_path / "cache.db"
    out_file = tmp_path / "output.json"

    parser = build_arg_parser()
    args = parser.parse_args([
        "-u", "my_channel",
        "--db", str(db_file),
        "-o", str(out_file),
        "--api-id", "12345",
        "--api-hash", "fakehash",
        "--delay-min", "0",
        "--delay-max", "0",
    ])

    mock_channel = MagicMock(spec=types.Channel)
    mock_channel.id = 999111
    mock_channel.title = "Main Channel"

    mock_client_instance = MagicMock()
    mock_client_instance.start = AsyncMock()
    mock_client_instance.get_entity = AsyncMock(return_value=mock_channel)
    mock_client_instance.disconnect = AsyncMock()

    with patch("scripts.resolve.load_dotenv"), patch("scripts.resolve.TelegramClient", return_value=mock_client_instance):
        code = await async_main(args)
        assert code == 0

    assert out_file.exists()
    out_data = json.loads(out_file.read_text(encoding="utf-8"))
    assert out_data["total"] == 1
    assert out_data["ok"] == 1
    assert out_data["results"][0]["tg_id"] == 999111

