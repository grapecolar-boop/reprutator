"""test_build.py — Unit tests for scripts/build.py."""

from __future__ import annotations

import json
from pathlib import Path
import pytest

from scripts.build import (
    ManualData,
    build_list,
    determine_next_version,
    load_manual_rules,
    main,
    normalize_date,
)
from scripts.resolve import ResolveCache, ResolveRecord


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------


@pytest.fixture
def mock_cache(tmp_path: Path) -> ResolveCache:
    db_file = tmp_path / "cache.db"
    cache = ResolveCache(db_file)
    cache.save(
        ResolveRecord(
            username="official_channel",
            tg_id=1234567890,
            peer_type="channel",
            title="Official News",
            status="ok",
            error_message=None,
            resolved_at="2026-11-12T00:00:00Z",
        )
    )
    cache.save(
        ResolveRecord(
            username="unresolved_ch",
            tg_id=None,
            peer_type=None,
            title=None,
            status="not_found",
            error_message="Not found",
            resolved_at="2026-11-12T00:00:00Z",
        )
    )
    return cache


@pytest.fixture
def sample_parsed_file(tmp_path: Path) -> Path:
    data = {
        "total_parsed": 2,
        "with_telegram": 2,
        "entries": [
            {
                "material_type": "Информационная продукция",
                "description": "Telegram-канал Official News (@official_channel)",
                "court_info": "Суд г. Минска",
                "date": "10.11.2026",
                "source_url": "https://mininform.gov.by/item1",
                "page_number": 1,
                "telegram_refs": [
                    {
                        "kind": "username",
                        "value": "official_channel",
                        "raw": "@official_channel",
                        "title": "Official News",
                    },
                    {
                        "kind": "invite_hash",
                        "value": "join_abc123",
                        "raw": "t.me/+join_abc123",
                        "title": "",
                    },
                ],
            },
            {
                "material_type": "Информационная продукция",
                "description": "Telegram-канал Unresolved (@unresolved_ch)",
                "court_info": "Суд г. Бреста",
                "date": "05.10.2026",
                "source_url": "https://mininform.gov.by/item2",
                "page_number": 2,
                "telegram_refs": [
                    {
                        "kind": "username",
                        "value": "unresolved_ch",
                        "raw": "@unresolved_ch",
                        "title": "Unresolved Ch",
                    }
                ],
            },
        ],
    }
    p = tmp_path / "parsed_entries.json"
    p.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return p


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------


def test_normalize_date() -> None:
    assert normalize_date("10.11.2026") == "2026-11-10"
    assert normalize_date("01.05.2025") == "2025-05-01"
    assert normalize_date("2026-11-10") == "2026-11-10"
    assert normalize_date("") == ""


def test_determine_next_version(tmp_path: Path) -> None:
    out_file = tmp_path / "list.json"
    # When file doesn't exist, starts at 1
    assert determine_next_version(out_file) == 1

    # When file exists with version 10
    out_file.write_text(json.dumps({"version": 10}), encoding="utf-8")
    assert determine_next_version(out_file) == 11

    # Explicit version higher is allowed
    assert determine_next_version(out_file, explicit_version=15) == 15

    # Explicit version lower raises ValueError
    with pytest.raises(ValueError, match="cannot be lower than existing version"):
        determine_next_version(out_file, explicit_version=8)


def test_load_manual_rules(tmp_path: Path) -> None:
    manual_file = tmp_path / "manual.json"

    # Dict format
    data = {
        "exclusions": [
            {"username": "false_positive", "reason": "Not extremist"},
            {"tg_id": "-100999888", "reason": "Wrong ID"},
        ],
        "additions": [
            {
                "tg_id": 55555,
                "type": "channel",
                "usernames": ["manual_channel"],
                "invite_hashes": [],
                "title": "Manual Addition",
                "source_url": "https://example.com/court",
                "added_at": "01.11.2026",
            }
        ],
    }
    manual_file.write_text(json.dumps(data), encoding="utf-8")

    manual_data = load_manual_rules(manual_file)
    assert "false_positive" in manual_data.excluded_usernames
    assert 999888 in manual_data.excluded_tg_ids
    assert len(manual_data.additions) == 1
    assert manual_data.additions[0]["title"] == "Manual Addition"


def test_build_list_structure_and_enrichment(
    sample_parsed_file: Path, mock_cache: ResolveCache
) -> None:
    result = build_list(
        parsed_path=sample_parsed_file,
        cache=mock_cache,
        manual_data=ManualData(),
        version=1,
    )

    assert result["schema"] == 1
    assert result["version"] == 1
    assert "generated_at" in result
    assert result["source_updated_at"] == "2026-11-10"

    entries = result["entries"]
    assert len(entries) == 2

    # First entry (resolved)
    e1 = entries[0]
    assert e1["entry_id"] == "e-000001"
    assert e1["origin"] == "official"
    assert e1["tg_id"] == 1234567890
    assert e1["type"] == "channel"
    assert e1["usernames"] == ["official_channel"]
    assert e1["invite_hashes"] == ["join_abc123"]
    assert e1["title"] == "Official News"
    assert e1["added_at"] == "2026-11-10"

    # Second entry (unresolved)
    e2 = entries[1]
    assert e2["entry_id"] == "e-000002"
    assert e2["origin"] == "official"
    assert e2["tg_id"] is None
    assert e2["usernames"] == ["unresolved_ch"]
    assert e2["added_at"] == "2026-10-05"


def test_build_list_with_manual_additions_and_exclusions(
    sample_parsed_file: Path, mock_cache: ResolveCache
) -> None:
    manual = ManualData(
        excluded_usernames={"unresolved_ch"},
        additions=[
            {
                "tg_id": 888888,
                "type": "channel",
                "usernames": ["added_by_hand"],
                "invite_hashes": [],
                "title": "Hand Picked",
                "source_url": "https://court.by/decision",
                "added_at": "12.11.2026",
            }
        ],
    )

    result = build_list(
        parsed_path=sample_parsed_file,
        cache=mock_cache,
        manual_data=manual,
        version=2,
    )

    entries = result["entries"]
    assert len(entries) == 2

    # unresolved_ch was excluded
    official_usernames = [e["usernames"] for e in entries if e["origin"] == "official"]
    assert ["official_channel"] in official_usernames
    assert ["unresolved_ch"] not in official_usernames

    # Hand picked addition is present
    manual_entries = [e for e in entries if e["origin"] == "manual"]
    assert len(manual_entries) == 1
    m1 = manual_entries[0]
    assert m1["entry_id"] == "m-000001"
    assert m1["origin"] == "manual"
    assert m1["tg_id"] == 888888
    assert m1["usernames"] == ["added_by_hand"]
    assert m1["title"] == "Hand Picked"
    assert m1["added_at"] == "2026-11-12"


def test_build_cli_main(
    sample_parsed_file: Path, mock_cache: ResolveCache, tmp_path: Path
) -> None:
    output_file = tmp_path / "list.json"
    manual_file = tmp_path / "manual.json"
    manual_file.write_text("[]", encoding="utf-8")

    argv = [
        "-p", str(sample_parsed_file),
        "--db", str(mock_cache.db_path),
        "-m", str(manual_file),
        "-o", str(output_file),
        "--version", "10",
    ]

    ret = main(argv)
    assert ret == 0
    assert output_file.exists()

    saved = json.loads(output_file.read_text(encoding="utf-8"))
    assert saved["version"] == 10
    assert len(saved["entries"]) == 2
