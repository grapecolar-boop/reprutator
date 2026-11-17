"""conftest.py — Pytest fixtures for parser tests."""

from pathlib import Path
from typing import Callable
import pytest

FIXTURES_DIR = Path(__file__).resolve().parent / "fixtures"


@pytest.fixture
def fixtures_dir() -> Path:
    """Return the Path to the directory containing HTML fixture files."""
    return FIXTURES_DIR


@pytest.fixture
def read_fixture(fixtures_dir: Path) -> Callable[[int], str]:
    """Return a function that loads the HTML text of page_{n}.html."""
    def _loader(page_num: int) -> str:
        file_path = fixtures_dir / f"page_{page_num}.html"
        if not file_path.exists():
            raise FileNotFoundError(f"Fixture not found: {file_path}")
        return file_path.read_text(encoding="utf-8")

    return _loader


@pytest.fixture
def page_1_html(read_fixture: Callable[[int], str]) -> str:
    """Return content of page_1.html (first page, double wrapper)."""
    return read_fixture(1)


@pytest.fixture
def page_2_html(read_fixture: Callable[[int], str]) -> str:
    """Return content of page_2.html (middle page, single wrapper)."""
    return read_fixture(2)


@pytest.fixture
def page_7_html(read_fixture: Callable[[int], str]) -> str:
    """Return content of page_7.html (contains mixed YouTube and multiple Telegram items)."""
    return read_fixture(7)


@pytest.fixture
def page_10_html(read_fixture: Callable[[int], str]) -> str:
    """Return content of page_10.html (page 10 fixture)."""
    return read_fixture(10)


@pytest.fixture
def all_pages_html(read_fixture: Callable[[int], str]) -> dict[int, str]:
    """Return a dictionary of {page_num: html_content} for all 10 fixture pages."""
    return {i: read_fixture(i) for i in range(1, 11)}
